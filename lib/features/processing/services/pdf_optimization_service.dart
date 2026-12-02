import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:pdf_manipulator/io.dart';
import 'package:pdf_manipulator/pdf_manipulator.dart';

import '../models/pdf_optimization_config.dart';
import '../models/processing_models.dart';
import 'output_file_service.dart';

/// Offline optimization operations backed by the app's existing Rust engine.
/// Originals are only read; every mutation is written to a unique new file.
class PdfOptimizationService {
  PdfOptimizationService({OutputFileService? outputFiles, Pdf? engine})
      : _outputs = outputFiles ?? OutputFileService(),
        _pdf = engine ?? Pdf();

  final OutputFileService _outputs;
  final Pdf _pdf;

  Future<void> dispose() => _pdf.dispose();

  Future<PdfAnalysis> analyze(DocumentInput input,
      {CancellationToken? cancellation}) async {
    _validate(input);
    final token = cancellation ?? CancellationToken();
    token.throwIfCancelled();
    final source = PdfFile(File(input.path));
    final task = _pdf.read(source, (doc) async {
      final info = await doc.pageInfo();
      var images = 0;
      var annotations = 0;
      final pageText = <String>[];
      for (var page = 0; page < doc.pageCount; page++) {
        token.throwIfCancelled();
        annotations += (await doc.annotations(page)).length;
        pageText.add(await doc.text(pages: PdfPages.single(page)));
      }
      final embeddedImages = await doc.extractImages((_) async => MemorySink());
      images = embeddedImages.length;
      final signatures = await doc.signatures();
      final fields = await doc.formFields();
      final documentInfo = await _pdf.info(source);
      return PdfAnalysis(
          info: documentInfo,
          pages: info,
          signatures: signatures,
          imageCount: images,
          annotations: annotations,
          formFields: fields.length,
          pageText: pageText);
    });
    token.onCancel(task.cancel);
    try {
      return await task;
    } catch (error) {
      if (token.isCancelled) {
        throw ProcessingFailure('PDF analysis was cancelled.', error);
      }
      rethrow;
    }
  }

  Future<ProcessingResult> compress(DocumentInput input,
      {PdfCompressionPreset preset = PdfCompressionPreset.recommended,
      CancellationToken? cancellation,
      ProcessingProgressCallback? onProgress,
      ProcessingTimingCallback? onTiming}) async {
    _validate(input);
    final token = cancellation ?? CancellationToken();
    token.throwIfCancelled();
    final elapsed = Stopwatch()..start();
    var stage = Stopwatch()..start();
    final before = await analyze(input, cancellation: token);
    onTiming?.call('input_preparation', stage.elapsed);
    stage = Stopwatch()..start();
    final output = await _outputs.createOutput(
        '${p.basenameWithoutExtension(input.name)} - compressed', 'pdf');
    final sink = await FileSink.open(output);
    final task =
        _pdf.compress(PdfFile(File(input.path)), sink, images: preset.policy);
    token.onCancel(task.cancel);
    onProgress?.call(const ProcessingProgress(0, 1, 'Optimizing PDF'));
    try {
      try {
        await task;
      } finally {
        onTiming?.call('native_compression', stage.elapsed);
      }
      token.throwIfCancelled();
      stage = Stopwatch()..start();
      final afterInput = DocumentInput(
          path: output.path,
          name: p.basename(output.path),
          size: await output.length());
      final after = await analyze(afterInput, cancellation: token);
      onTiming?.call('output_validation', stage.elapsed);
      token.throwIfCancelled();
      if (after.info.pageCount != before.info.pageCount ||
          after.pages.length != before.pages.length ||
          !_sameDimensions(before.pages, after.pages) ||
          !_sameText(before.pageText, after.pageText)) {
        throw const ProcessingFailure(
            'The optimized PDF did not retain the original page structure.');
      }
      onProgress?.call(const ProcessingProgress(1, 1, 'PDF validated'));
      return ProcessingResult(
          operationId: _id(),
          toolName: 'Compress PDF',
          inputNames: [input.name],
          outputPath: output.path,
          outputName: p.basename(output.path),
          inputBytes: input.size,
          outputBytes: await output.length(),
          duration: elapsed.elapsed,
          pageCount: after.info.pageCount,
          createdAt: DateTime.now(),
          details: preset.label);
    } catch (_) {
      if (await output.exists()) await output.delete();
      if (token.isCancelled) {
        throw const ProcessingFailure('PDF compression was cancelled.');
      }
      rethrow;
    } finally {
      await sink.close();
    }
  }

  Future<ProcessingResult> sanitize(DocumentInput input,
          {CancellationToken? cancellation}) =>
      _edit(
          input,
          'Remove metadata',
          (editor) => editor.sanitize(
              stripMetadata: true,
              stripJavaScript: false,
              stripAttachments: false),
          cancellation);

  Future<ProcessingResult> flatten(DocumentInput input,
          {required bool forms,
          required bool annotations,
          CancellationToken? cancellation}) =>
      _edit(input, 'Flatten PDF', (editor) async {
        if (forms) await editor.flattenForms();
        if (annotations) await editor.flattenAnnotations();
      }, cancellation);

  Future<ProcessingResult> _edit(
      DocumentInput input,
      String name,
      Future<void> Function(PdfEditor editor) edit,
      CancellationToken? cancellation) async {
    _validate(input);
    final token = cancellation ?? CancellationToken();
    token.throwIfCancelled();
    final before = await analyze(input, cancellation: token);
    final started = DateTime.now();
    final output = await _outputs.createOutput(
        '${p.basenameWithoutExtension(input.name)} - ${name.toLowerCase()}',
        'pdf');
    final sink = await FileSink.open(output);
    final task = _pdf.rewrite(PdfFile(File(input.path)), sink, edit);
    token.onCancel(task.cancel);
    try {
      await task;
      token.throwIfCancelled();
      final resultInput = DocumentInput(
          path: output.path,
          name: p.basename(output.path),
          size: await output.length());
      final after = await analyze(resultInput, cancellation: token);
      if (after.info.pageCount != before.info.pageCount ||
          !_sameDimensions(before.pages, after.pages)) {
        throw const ProcessingFailure(
            'The output failed structural validation.');
      }
      return ProcessingResult(
          operationId: _id(),
          toolName: name,
          inputNames: [input.name],
          outputPath: output.path,
          outputName: p.basename(output.path),
          inputBytes: input.size,
          outputBytes: await output.length(),
          duration: DateTime.now().difference(started),
          pageCount: after.info.pageCount,
          createdAt: DateTime.now());
    } catch (_) {
      if (await output.exists()) await output.delete();
      if (token.isCancelled) {
        throw const ProcessingFailure('PDF processing was cancelled.');
      }
      rethrow;
    } finally {
      await sink.close();
    }
  }

  void _validate(DocumentInput input) {
    if (!input.name.toLowerCase().endsWith('.pdf') ||
        !File(input.path).existsSync()) {
      throw const ProcessingFailure('Choose an available PDF document.');
    }
  }

  bool _sameDimensions(List<PdfPageInfo> a, List<PdfPageInfo> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if ((a[i].width - b[i].width).abs() > .1 ||
          (a[i].height - b[i].height).abs() > .1) {
        return false;
      }
    }
    return true;
  }

  bool _sameText(List<String> a, List<String> b) =>
      a.length == b.length &&
      List.generate(a.length, (i) => a[i] == b[i]).every((value) => value);

  String _id() => '${DateTime.now().microsecondsSinceEpoch}-${_counter++}';
  static int _counter = 0;
}
