import 'dart:io';

import 'package:fileflow/features/processing/models/pdf_optimization_config.dart';
import 'package:fileflow/features/processing/models/processing_models.dart';
import 'package:fileflow/features/processing/services/output_file_service.dart';
import 'package:fileflow/features/processing/services/pdf_optimization_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_manipulator/io.dart';
import 'package:pdf_manipulator/pdf_manipulator.dart';

class _Outputs extends OutputFileService {
  _Outputs(this.root);
  final Directory root;
  @override
  Future<File> createOutput(String name, String extension) async =>
      File('${root.path}/$name.$extension');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late File source;
  late PdfOptimizationService service;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fileflow-opt-test-');
    service = PdfOptimizationService(outputFiles: _Outputs(root));
    final doc = pw.Document();
    doc.addPage(pw.Page(
        pageFormat: pdf.PdfPageFormat.a4,
        build: (_) => pw.Stack(
              children: [
                pw.Positioned(
                    left: 30,
                    top: 40,
                    child: pw.Container(
                        width: 150, height: 90, color: pdf.PdfColors.blue)),
                pw.Positioned(
                    left: 30,
                    top: 160,
                    child: pw.Text('SELECTABLE_OPTIMIZATION_TEXT')),
              ],
            )));
    source = File('${root.path}/source.pdf');
    await source.writeAsBytes(await doc.save());
    final engine = Pdf();
    final tagged = File('${root.path}/tagged.pdf');
    final sink = await FileSink.open(tagged);
    try {
      await engine.rewrite(
          PdfFile(source),
          sink,
          (editor) => editor.setMetadata(const PdfMetadata(
              title: 'Private title', author: 'Private author')));
    } finally {
      await sink.close();
      await engine.dispose();
    }
    await source.delete();
    source = await tagged.rename(source.path);
  });

  tearDown(() async {
    await service.dispose();
    await root.delete(recursive: true);
  });

  DocumentInput input() => DocumentInput(
      path: source.path, name: 'source.pdf', size: source.lengthSync());

  test('analysis reads page, metadata, text and signature indicators',
      () async {
    final result = await service.analyze(input());
    expect(result.info.pageCount, 1);
    expect(result.pages.single.width, closeTo(595, 1));
    expect(result.pageText.single, contains('SELECTABLE_OPTIMIZATION_TEXT'));
    expect(result.signatures, isEmpty);
  });

  test('lossless compression creates valid output and preserves original/text',
      () async {
    final original = await source.readAsBytes();
    final result =
        await service.compress(input(), preset: PdfCompressionPreset.lossless);
    expect(File(result.outputPath).existsSync(), isTrue);
    expect(await source.readAsBytes(), original);
    expect(result.pageCount, 1);
    final output = await service.analyze(DocumentInput(
        path: result.outputPath,
        name: result.outputName,
        size: File(result.outputPath).lengthSync()));
    expect(output.pageText, ['SELECTABLE_OPTIMIZATION_TEXT']);
    expect(output.pages.single.width, closeTo(595, 1));
  });

  test('overlapping compression jobs use isolated outputs and preserve input',
      () async {
    final original = await source.readAsBytes();
    final concurrent = PdfOptimizationService(
      outputFiles: OutputFileService(documentsDirectory: () async => root),
    );
    try {
      final results = await Future.wait([
        concurrent.compress(input(), preset: PdfCompressionPreset.lossless),
        concurrent.compress(input(), preset: PdfCompressionPreset.lossless),
      ]);
      expect(results.map((result) => result.outputPath).toSet(), hasLength(2));
      for (final result in results) {
        final output = File(result.outputPath);
        expect(await output.exists(), isTrue);
        final analysis = await concurrent.analyze(DocumentInput(
          path: output.path,
          name: output.uri.pathSegments.last,
          size: await output.length(),
        ));
        expect(analysis.info.pageCount, 1);
        expect(
            analysis.pageText.single, contains('SELECTABLE_OPTIMIZATION_TEXT'));
      }
      expect(await source.readAsBytes(), original);
    } finally {
      await concurrent.dispose();
    }
  });

  test('all presets expose the expected target choices', () {
    expect(PdfCompressionPreset.values, hasLength(4));
    expect(PdfCompressionPreset.lossless.policy.allowLossy, isFalse);
    expect(PdfCompressionPreset.extreme.policy.colorPpi, 96);
    expect(PdfCompressionPreset.recommended.policy.colorPpi, 150);
    expect(PdfCompressionPreset.highQuality.policy.colorPpi, 300);
  });

  test('metadata removal clears standard info metadata in new output',
      () async {
    final before = await service.analyze(input());
    expect(before.info.metadata.title, 'Private title');
    expect(before.info.metadata.author, 'Private author');
    final result = await service.sanitize(input());
    final after = await service.analyze(DocumentInput(
        path: result.outputPath,
        name: result.outputName,
        size: File(result.outputPath).lengthSync()));
    expect(after.info.metadata.title, isNull);
    expect(after.info.metadata.author, isNull);
    expect(await source.exists(), isTrue);
  });

  test('flatten workflow saves a structurally valid new PDF', () async {
    final result =
        await service.flatten(input(), forms: true, annotations: true);
    final after = await service.analyze(DocumentInput(
        path: result.outputPath,
        name: result.outputName,
        size: File(result.outputPath).lengthSync()));
    expect(after.info.pageCount, 1);
    expect(after.pages.single.width, closeTo(595, 1));
    expect(after.pageText.single, contains('SELECTABLE_OPTIMIZATION_TEXT'));
    expect(await source.exists(), isTrue);
  });

  test('cancelled analysis leaves no partial optimized output', () async {
    final largeDocument = pw.Document();
    for (var index = 0; index < 200; index++) {
      largeDocument.addPage(pw.Page(
          pageFormat: pdf.PdfPageFormat.a4,
          build: (_) => pw.Column(children: [
                pw.Container(
                    width: 160, height: 70, color: pdf.PdfColors.green),
                pw.Text('CANCEL_TEST_PAGE_$index'),
              ])));
    }
    final largeFile = File('${root.path}/large.pdf');
    await largeFile.writeAsBytes(await largeDocument.save());
    final token = CancellationToken();
    final pending = service.compress(
        DocumentInput(
            path: largeFile.path,
            name: 'large.pdf',
            size: largeFile.lengthSync()),
        cancellation: token);
    token.cancel();
    await expectLater(pending, throwsA(isA<ProcessingFailure>()));
    expect(File('${root.path}/large - compressed.pdf').existsSync(), isFalse);
    expect(await largeFile.exists(), isTrue);
  });

  test('active compression cancellation removes its output and preserves input',
      () async {
    final original = await source.readAsBytes();
    final token = CancellationToken();
    var reachedNativeOperation = false;
    await expectLater(
      service.compress(
        input(),
        cancellation: token,
        onProgress: (_) {
          reachedNativeOperation = true;
          token.cancel();
        },
      ),
      throwsA(isA<ProcessingFailure>()),
    );
    expect(reachedNativeOperation, isTrue);
    expect(File('${root.path}/source - compressed.pdf').existsSync(), isFalse);
    expect(await source.readAsBytes(), original);
  });

  test('cancellation requested at validation completion removes the output',
      () async {
    final original = await source.readAsBytes();
    final token = CancellationToken();
    var validationCompleted = false;
    await expectLater(
      service.compress(
        input(),
        cancellation: token,
        onTiming: (stage, _) {
          if (stage == 'output_validation') {
            validationCompleted = true;
            token.cancel();
          }
        },
      ),
      throwsA(isA<ProcessingFailure>()),
    );
    expect(validationCompleted, isTrue);
    expect(File('${root.path}/source - compressed.pdf').existsSync(), isFalse);
    expect(await source.readAsBytes(), original);
  });
}
