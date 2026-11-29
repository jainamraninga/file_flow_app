import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart' as pdfrx;
import '../models/image_to_pdf_config.dart';
import '../models/processing_models.dart';
import 'output_file_service.dart';

typedef ProgressCallback = ProcessingProgressCallback;

class ImageToPdfService implements DocumentProcessor<ImageToPdfConfig> {
  ImageToPdfService({OutputFileService? outputFiles})
      : _outputFiles = outputFiles ?? OutputFileService();
  final OutputFileService _outputFiles;

  @override
  String get toolName => 'Image to PDF';

  @override
  Future<ProcessingResult> process({
    required List<DocumentInput> inputs,
    required ImageToPdfConfig configuration,
    CancellationToken? cancellation,
    ProcessingProgressCallback? onProgress,
  }) =>
      convert(
        inputs: inputs,
        config: configuration,
        cancellation: cancellation,
        onProgress: onProgress,
      );

  Future<ProcessingResult> convert(
      {required List<DocumentInput> inputs,
      required ImageToPdfConfig config,
      CancellationToken? cancellation,
      ProgressCallback? onProgress,
      List<int>? rotations}) async {
    if (inputs.isEmpty) {
      throw const ProcessingFailure('Select at least one image.');
    }
    final token = cancellation ?? CancellationToken();
    token.throwIfCancelled();
    final id =
        '${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 32).toRadixString(16)}';
    final output = await _outputFiles.createOutput(config.outputName, 'pdf');
    final started = DateTime.now();
    final receive = ReceivePort();
    final done = Completer<int>();
    Isolate? isolate;
    var finished = false;
    receive.listen((message) {
      if (message is List && message.isNotEmpty) {
        switch (message.first) {
          case 'progress':
            onProgress?.call(ProcessingProgress(
                message[1] as int, message[2] as int, message[3] as String));
            break;
          case 'result':
            finished = true;
            done.complete(message[1] as int);
            break;
          case 'error':
            finished = true;
            done.completeError(ProcessingFailure(message[1] as String));
            break;
        }
      }
    });
    token.onCancel(() {
      if (!finished) {
        isolate?.kill(priority: Isolate.immediate);
        if (!done.isCompleted) {
          done.completeError(const ProcessingFailure('Processing cancelled.'));
        }
      }
    });
    try {
      isolate = await Isolate.spawn(_imagePdfWorker, [
        receive.sendPort,
        inputs.map((e) => e.path).toList(),
        output.path,
        config.pagePreset.name,
        config.orientation.name,
        config.margins.name,
        config.placement.name,
        config.quality,
        config.customWidth,
        config.customHeight,
        config.customMargin,
        rotations ?? List.filled(inputs.length, 0)
      ]);
      if (token.isCancelled) isolate.kill(priority: Isolate.immediate);
      final pages = await done.future;
      final file = File(output.path);
      if (!await file.exists() || await file.length() < 100) {
        throw const ProcessingFailure(
            'PDF generation did not produce a valid output file.');
      }
      final handle = await file.open(mode: FileMode.read);
      final header = await handle.read(5);
      await handle.close();
      if (String.fromCharCodes(header) != '%PDF-') {
        throw const ProcessingFailure('Generated PDF failed validation.');
      }
      final document = await pdfrx.PdfDocument.openFile(file.path);
      final validPageCount = document.pages.length;
      await document.dispose();
      if (validPageCount != pages) {
        throw const ProcessingFailure(
            'The generated PDF has an unexpected page count.');
      }
      return ProcessingResult(
          operationId: id,
          toolName: 'Image to PDF',
          inputNames: inputs.map((e) => e.name).toList(),
          outputPath: output.path,
          outputName: p.basename(output.path),
          inputBytes: inputs.fold(0, (sum, input) => sum + input.size),
          outputBytes: await file.length(),
          duration: DateTime.now().difference(started),
          pageCount: pages,
          createdAt: DateTime.now());
    } catch (error) {
      if (await output.exists()) {
        await output.delete();
      }
      if (error is ProcessingFailure) {
        rethrow;
      }
      throw ProcessingFailure(
          'Could not create the PDF. Check that each image is readable and storage is available.',
          error);
    } finally {
      finished = true;
      isolate?.kill(priority: Isolate.immediate);
      receive.close();
    }
  }
}

void _imagePdfWorker(List<dynamic> args) async {
  final send = args[0] as SendPort;
  final paths = (args[1] as List).cast<String>();
  try {
    final document = pw.Document();
    final preset = args[3] as String;
    for (var index = 0; index < paths.length; index++) {
      final path = paths[index];
      final file = File(path);
      if (!await file.exists()) {
        throw 'Input image is missing: ${p.basename(path)}';
      }
      final source = img.decodeImage(await file.readAsBytes());
      if (source == null) {
        throw 'Unable to decode ${p.basename(path)}';
      }
      var normalized = img.bakeOrientation(source);
      final rotations = (args[11] as List).cast<int>();
      final rotation = rotations[index] % 360;
      if (rotation != 0) {
        normalized = img.copyRotate(normalized, angle: rotation);
      }
      if (normalized.width > 3000 || normalized.height > 3000) {
        normalized = img.copyResize(normalized,
            width: normalized.width >= normalized.height ? 3000 : null,
            height: normalized.height > normalized.width ? 3000 : null,
            interpolation: img.Interpolation.average);
      }
      final lower = path.toLowerCase();
      final bytes = lower.endsWith('.png')
          ? img.encodePng(normalized)
          : img.encodeJpg(normalized, quality: (args[7] as int).clamp(40, 100));
      var width = 595.28, height = 841.89;
      switch (preset) {
        case 'a3':
          width = 841.89;
          height = 1190.55;
          break;
        case 'a5':
          width = 419.53;
          height = 595.28;
          break;
        case 'letter':
          width = 612;
          height = 792;
          break;
        case 'legal':
          width = 612;
          height = 1008;
          break;
        case 'original':
          width = normalized.width * .75;
          height = normalized.height * .75;
          break;
        case 'custom':
          width = args[8] as double;
          height = args[9] as double;
          break;
      }
      final mode = args[4] as String;
      final landscape = mode == 'landscape' ||
          (mode == 'automatic' && normalized.width > normalized.height);
      if ((width > height) != landscape) {
        final swap = width;
        width = height;
        height = swap;
      }
      final margin = switch (args[5] as String) {
        'none' => 0.0,
        'small' => 18.0,
        'large' => 42.0,
        'custom' => args[10] as double,
        _ => 18.0
      };
      final format = PdfPageFormat(width, height, marginAll: 0);
      document.addPage(pw.Page(
          pageFormat: format,
          margin: pw.EdgeInsets.all(margin),
          build: (_) => pw.Center(
              child: pw.Image(pw.MemoryImage(bytes),
                  fit: args[6] == 'fill'
                      ? pw.BoxFit.cover
                      : pw.BoxFit.contain))));
      send.send([
        'progress',
        index + 1,
        paths.length,
        'Prepared ${p.basename(path)}'
      ]);
    }
    final bytes = await document.save();
    await File(args[2] as String).writeAsBytes(bytes, flush: true);
    send.send(['result', paths.length]);
  } catch (error) {
    send.send(['error', error.toString()]);
  }
}
