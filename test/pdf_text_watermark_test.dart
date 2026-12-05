import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:fileflow/features/processing/models/pdf_annotation_session.dart';
import 'package:fileflow/features/processing/models/pdf_text_watermark.dart';
import 'package:fileflow/features/processing/models/processing_models.dart';
import 'package:fileflow/features/processing/services/output_file_service.dart';
import 'package:fileflow/features/processing/services/pdf_annotation_service.dart';
import 'package:fileflow/features/processing/services/pdf_watermark_geometry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart' as pdfrx;
import 'package:pdf_manipulator/io.dart';
import 'package:pdf_manipulator/pdf_manipulator.dart' hide PdfPoint;

class _WatermarkOutputs extends OutputFileService {
  _WatermarkOutputs(this.root);
  final Directory root;

  @override
  Future<File> createOutput(String name, String extension) async =>
      File('${root.path}/$name.$extension');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late File source;
  late PdfAnnotationService service;
  late Pdf pdfEngine;

  setUpAll(() {
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            channel, (_) async => Directory.systemTemp.path);
  });

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fileflow-watermark-test-');
    pdfEngine = Pdf();
    service = PdfAnnotationService(
        outputFiles: _WatermarkOutputs(root), engine: pdfEngine);
    final document = pw.Document();
    document.addPage(pw.Page(
      pageFormat: pdf.PdfPageFormat.a4,
      build: (_) => pw.Center(child: pw.Text('WATERMARK_ORIGINAL_TEXT')),
    ));
    document.addPage(pw.Page(
      pageFormat: const pdf.PdfPageFormat(400, 600),
      build: (_) => pw.Center(child: pw.Text('UNAFFECTED_SECOND_PAGE')),
    ));
    document.addPage(pw.Page(
      pageFormat: pdf.PdfPageFormat.letter,
      build: (_) => pw.Center(child: pw.Text('WATERMARK_THIRD_PAGE')),
    ));
    source = File('${root.path}/source.pdf');
    await source.writeAsBytes(await document.save());
  });

  tearDown(() async {
    await service.dispose();
    await root.delete(recursive: true);
  });

  test('page ranges validate and coalesce duplicate page numbers', () {
    expect(PdfWatermarkPageRange.parse('1-3,7,9-12', 12),
        [1, 2, 3, 7, 9, 10, 11, 12]);
    expect(PdfWatermarkPageRange.parse('3,1-3,2', 3), [1, 2, 3]);
    expect(() => PdfWatermarkPageRange.parse('', 3), throwsFormatException);
    expect(() => PdfWatermarkPageRange.parse('1-4', 3), throwsFormatException);
    expect(() => PdfWatermarkPageRange.parse('3-1', 3), throwsFormatException);
    expect(() => PdfWatermarkPageRange.parse('1,x', 3), throwsFormatException);
    expect(() => PdfWatermarkPageRange.parse('0', 3), throwsFormatException);
  });

  test('watermark validation bounds text, style and page selection', () {
    final base = PdfTextWatermark(
      id: 'wm',
      text: 'CONFIDENTIAL',
      pageNumbers: const [1, 3],
    );
    expect(validatePdfTextWatermark(base, 3), isNull);
    expect(
        validatePdfTextWatermark(
            base.copyWith(text: List.filled(81, 'x').join()), 3),
        isNotNull);
    expect(validatePdfTextWatermark(base.copyWith(text: 'line\nbreak'), 3),
        isNotNull);
    expect(validatePdfTextWatermark(base.copyWith(pageNumbers: const [4]), 3),
        isNotNull);
    expect(validatePdfTextWatermark(base.copyWith(opacity: .05), 3), isNotNull);
    expect(validatePdfTextWatermark(base.copyWith(fontSize: 97), 3), isNotNull);
    expect(
        validatePdfTextWatermark(
            base.copyWith(color: const ui.Color(0x80123456)), 3),
        isNotNull);
  });

  test('all placement presets produce bounded rectangles and fit checks', () {
    for (final position in PdfWatermarkPositionPreset.values) {
      final watermark = PdfTextWatermark(
        id: position.name,
        text: 'FILEFLOW',
        pageNumbers: const [1],
        fontSize: 12,
        angleDegrees:
            position == PdfWatermarkPositionPreset.diagonalCenter ? 45 : 0,
        position: position,
      );
      for (final size in [(595.0, 842.0), (842.0, 595.0)]) {
        final rect = PdfWatermarkGeometry.rectFor(watermark, size.$1, size.$2);
        expect(rect.x, greaterThanOrEqualTo(0), reason: position.name);
        expect(rect.y, greaterThanOrEqualTo(0), reason: position.name);
        expect(rect.right, lessThanOrEqualTo(size.$1), reason: position.name);
        expect(rect.top, lessThanOrEqualTo(size.$2), reason: position.name);
        expect(
            PdfWatermarkGeometry.textFits(watermark, size.$1, size.$2), isTrue,
            reason: '${position.name} on ${size.$1}x${size.$2}');
      }
    }
  });

  test('one multi-page watermark operation is one undoable session change', () {
    final session = PdfAnnotationSession();
    final watermark = PdfTextWatermark(
      id: 'multi',
      text: 'DRAFT',
      pageNumbers: const [1, 3],
    );
    expect(session.addWatermark(watermark), isTrue);
    expect(session.watermarks, [watermark]);
    expect(session.undo(), isTrue);
    expect(session.watermarks, isEmpty);
    expect(session.canUndo, isFalse);
    expect(session.redo(), isTrue);
    expect(session.watermarks.single.pageNumbers, [1, 3]);
    expect(session.updateWatermark(watermark.copyWith(text: 'FINAL')), isTrue);
    expect(session.undo(), isTrue);
    expect(session.watermarks.single.text, 'DRAFT');
    expect(session.removeWatermark(watermark.id), isTrue);
    expect(session.undo(), isTrue);
    expect(session.watermarks.single.id, watermark.id);
  });

  test('native watermark annotations affect only selected mixed-size pages',
      () async {
    final originalBytes = await source.readAsBytes();
    final input = DocumentInput(
        path: source.path, name: 'source.pdf', size: originalBytes.length);
    final sourceDoc = await pdfEngine.open(PdfFile(source));
    final sourcePages = await sourceDoc.pageInfo();
    await sourceDoc.dispose();
    final session = PdfAnnotationSession();
    expect(
      session.addWatermark(PdfTextWatermark(
        id: 'native-watermark',
        text: 'DRAFT',
        pageNumbers: const [1, 3],
        fontSize: 36,
        color: const ui.Color(0xffcc0000),
        opacity: .35,
        position: PdfWatermarkPositionPreset.diagonalCenter,
      )),
      isTrue,
    );
    final result = await service.export(
        input: input, session: session, operationId: 'watermark-output');
    expect(await source.readAsBytes(), originalBytes);

    final output = File(result.outputPath);
    expect(await output.exists(), isTrue);
    final engineDoc = await pdfEngine.open(PdfFile(output));
    try {
      final pages = await engineDoc.pageInfo();
      expect(pages, hasLength(3));
      for (var i = 0; i < 3; i++) {
        expect(pages[i].width, sourcePages[i].width);
        expect(pages[i].height, sourcePages[i].height);
        expect(pages[i].rotation, sourcePages[i].rotation);
        final annotations = await engineDoc.annotations(i);
        final watermarks = annotations
            .where((item) => item.subtype == PdfAnnotationSubtype.watermark)
            .toList();
        expect(watermarks.length, i == 1 ? 0 : 1);
        final text = await engineDoc.text(pages: PdfPages.single(i));
        expect(
            text,
            contains([
              'WATERMARK_ORIGINAL_TEXT',
              'UNAFFECTED_SECOND_PAGE',
              'WATERMARK_THIRD_PAGE'
            ][i]));
        expect(text, isNot(contains('DRAFT')),
            reason: 'Watermark appearance text is not page text content.');
      }
    } finally {
      await engineDoc.dispose();
    }

    await pdfrx.pdfrxFlutterInitialize();
    final beforePdfium = await pdfrx.PdfDocument.openFile(source.path);
    final afterPdfium = await pdfrx.PdfDocument.openFile(output.path);
    try {
      final before = await beforePdfium.pages.first.render(fullWidth: 300);
      final after = await afterPdfium.pages.first.render(fullWidth: 300);
      expect(before, isNotNull);
      expect(after, isNotNull);
      final beforePixels = before!.pixels.buffer.asUint8List();
      final afterPixels = after!.pixels.buffer.asUint8List();
      var changed = 0;
      for (var i = 0; i < beforePixels.length; i += 4) {
        if (beforePixels[i] != afterPixels[i] ||
            beforePixels[i + 1] != afterPixels[i + 1] ||
            beforePixels[i + 2] != afterPixels[i + 2]) {
          changed++;
        }
      }
      expect(changed, greaterThan(50));
      before.dispose();
      after.dispose();
    } finally {
      await beforePdfium.dispose();
      await afterPdfium.dispose();
    }
  });

  test('single current-page selection leaves other pages unwatermarked',
      () async {
    final input = DocumentInput(
        path: source.path, name: 'source.pdf', size: await source.length());
    final session = PdfAnnotationSession()
      ..addWatermark(PdfTextWatermark(
        id: 'current-page-only',
        text: 'CURRENT PAGE',
        pageNumbers: const [2],
        fontSize: 12,
        position: PdfWatermarkPositionPreset.bottomCenter,
      ));
    await service.export(
        input: input, session: session, operationId: 'current-page-watermark');
    final output = File('${root.path}/source annotated.pdf');
    final document = await pdfEngine.open(PdfFile(output));
    try {
      for (var page = 0; page < document.pageCount; page++) {
        final marks = (await document.annotations(page))
            .where((item) => item.subtype == PdfAnnotationSubtype.watermark);
        expect(marks.length, page == 1 ? 1 : 0);
        expect(
            await document.text(pages: PdfPages.single(page)),
            contains([
              'WATERMARK_ORIGINAL_TEXT',
              'UNAFFECTED_SECOND_PAGE',
              'WATERMARK_THIRD_PAGE'
            ][page]));
      }
    } finally {
      await document.dispose();
    }
  });

  test('watermark preview is rendered from a temporary PDF copy', () async {
    final originalBytes = await source.readAsBytes();
    final input = DocumentInput(
        path: source.path, name: 'source.pdf', size: originalBytes.length);
    final preview = await service.createWatermarkPreview(
      input: input,
      watermark: PdfTextWatermark(
        id: 'preview',
        text: 'PREVIEW',
        pageNumbers: const [1],
        fontSize: 34,
        opacity: .55,
        position: PdfWatermarkPositionPreset.topCenter,
      ),
      pageNumber: 1,
    );
    expect(await preview.exists(), isTrue);
    await pdfrx.pdfrxFlutterInitialize();
    final viewer = await pdfrx.PdfDocument.openFile(preview.path);
    try {
      expect(viewer.pages, hasLength(3));
      final rendered = await viewer.pages.first.render(fullWidth: 240);
      expect(rendered, isNotNull);
      rendered?.dispose();
    } finally {
      await viewer.dispose();
      await preview.parent.delete(recursive: true);
    }
    expect(await source.readAsBytes(), originalBytes);
  });

  test('cancelling a multi-page watermark removes its partial output',
      () async {
    final input = DocumentInput(
        path: source.path, name: 'source.pdf', size: await source.length());
    final session = PdfAnnotationSession()
      ..addWatermark(PdfTextWatermark(
        id: 'cancel-me',
        text: 'DRAFT',
        pageNumbers: const [1, 2, 3],
      ));
    final token = CancellationToken();
    await expectLater(
      service.export(
        input: input,
        session: session,
        operationId: 'cancel-watermark',
        cancellation: token,
        onProgress: (progress) {
          if (progress.completed == 1) token.cancel();
        },
      ),
      throwsA(anything),
    );
    expect(await File('${root.path}/source annotated.pdf').exists(), isFalse);
    expect(await source.exists(), isTrue);
  });
}
