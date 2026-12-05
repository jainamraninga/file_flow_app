import 'dart:io';

import 'package:fileflow/features/processing/models/pdf_annotation_session.dart';
import 'package:fileflow/features/processing/models/pdf_image_watermark.dart';
import 'package:fileflow/features/processing/models/processing_models.dart';
import 'package:fileflow/features/processing/services/output_file_service.dart';
import 'package:fileflow/features/processing/services/pdf_annotation_service.dart';
import 'package:fileflow/features/processing/services/pdf_image_watermark_geometry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_manipulator/io.dart';
import 'package:pdf_manipulator/pdf_manipulator.dart' hide PdfPoint;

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
  late File watermarkImage;
  late PdfAnnotationService service;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fileflow-image-watermark-');
    service = PdfAnnotationService(outputFiles: _Outputs(root));
    final document = pw.Document(compress: true)
      ..addPage(pw.Page(
          pageFormat: pdf.PdfPageFormat.a4,
          build: (_) => pw.Center(child: pw.Text('IMAGE_WATERMARK_PAGE_ONE'))))
      ..addPage(pw.Page(
          pageFormat: pdf.PdfPageFormat.a4.landscape,
          build: (_) => pw.Center(child: pw.Text('IMAGE_WATERMARK_PAGE_TWO'))))
      ..addPage(pw.Page(
          pageFormat: const pdf.PdfPageFormat(300, 500),
          build: (_) =>
              pw.Center(child: pw.Text('IMAGE_WATERMARK_PAGE_THREE'))));
    source = File('${root.path}/source.pdf');
    await source.writeAsBytes(await document.save());
    final pixels = img.Image(width: 40, height: 20, numChannels: 4);
    pixels.setPixelRgba(2, 2, 255, 0, 0, 255);
    pixels.setPixelRgba(37, 2, 0, 255, 0, 128);
    pixels.setPixelRgba(2, 17, 0, 0, 255, 0);
    pixels.setPixelRgba(37, 17, 255, 255, 0, 255);
    watermarkImage = File('${root.path}/asymmetric-alpha.png')
      ..writeAsBytesSync(img.encodePng(pixels));
  });

  tearDown(() async {
    await service.dispose();
    await root.delete(recursive: true);
  });

  PdfImageWatermark config({
    List<int> pages = const [1, 3],
    String? path,
    PdfImageWatermarkPosition position = PdfImageWatermarkPosition.bottomRight,
    double opacity = .42,
  }) =>
      PdfImageWatermark(
        id: 'stable-image-watermark',
        assetPath: path ?? watermarkImage.path,
        pixelWidth: 40,
        pixelHeight: 20,
        pageNumbers: pages,
        relativeSize: .22,
        opacity: opacity,
        position: position,
        marginX: 18,
        marginY: 22,
      );

  test('image watermark config is immutable, stable and validates limits', () {
    final mutablePages = [1, 3];
    final watermark = config(pages: mutablePages);
    mutablePages.add(2);
    expect(watermark.id, 'stable-image-watermark');
    expect(watermark.pageNumbers, [1, 3]);
    expect(watermark.aspectRatio, 2);
    expect(validatePdfImageWatermark(watermark, 3), isNull);
    expect(validatePdfImageWatermark(watermark.copyWith(pageNumbers: []), 3),
        isNotNull);
    expect(validatePdfImageWatermark(watermark.copyWith(opacity: .09), 3),
        isNotNull);
    expect(validatePdfImageWatermark(watermark.copyWith(relativeSize: .81), 3),
        isNotNull);
    expect(
        validatePdfImageWatermark(watermark.copyWith(pageNumbers: [1, 1]), 3),
        isNotNull);
  });

  test('all nine positions remain inside safe bounds on mixed page sizes', () {
    for (final placement in PdfImageWatermarkPosition.values) {
      final watermark = config(position: placement);
      for (final dimensions in [
        (595.0, 842.0),
        (842.0, 595.0),
        (300.0, 500.0)
      ]) {
        final rect = PdfImageWatermarkGeometry.rectFor(
            watermark, dimensions.$1, dimensions.$2);
        expect(rect.x, greaterThanOrEqualTo(watermark.marginX),
            reason: placement.name);
        expect(rect.y, greaterThanOrEqualTo(watermark.marginY),
            reason: placement.name);
        expect(rect.right, lessThanOrEqualTo(dimensions.$1 - watermark.marginX),
            reason: placement.name);
        expect(rect.top, lessThanOrEqualTo(dimensions.$2 - watermark.marginY),
            reason: placement.name);
        expect(rect.width / rect.height, closeTo(watermark.aspectRatio, 1e-9));
      }
    }
  });

  test('one multi-page image watermark is one undoable operation', () {
    final session = PdfAnnotationSession();
    final watermark = config();
    expect(session.addImageWatermark(watermark), isTrue);
    expect(session.imageWatermarks.single.assetPath, watermark.assetPath);
    expect(session.undo(), isTrue);
    expect(session.imageWatermarks, isEmpty);
    expect(session.redo(), isTrue);
    expect(session.imageWatermarkById(watermark.id)?.pageNumbers, [1, 3]);
    final edited = watermark.copyWith(opacity: .7, pageNumbers: [2]);
    expect(session.updateImageWatermark(edited), isTrue);
    expect(session.undo(), isTrue);
    expect(session.imageWatermarkById(watermark.id)?.opacity, .42);
    expect(session.removeImageWatermark(watermark.id), isTrue);
    expect(session.undo(), isTrue);
    expect(session.imageWatermarkById(watermark.id)?.assetPath,
        watermark.assetPath);
  });

  test('export writes selected-page stamps and preserves source text and pages',
      () async {
    final original = await source.readAsBytes();
    final input = DocumentInput(
        path: source.path, name: 'source.pdf', size: original.length);
    final session = PdfAnnotationSession()..addImageWatermark(config());
    final result = await service.export(
        input: input, session: session, operationId: 'image-watermark-export');
    expect(await source.readAsBytes(), original);
    expect(result.details, contains('removable PDF Stamp'));
    final output = File(result.outputPath);
    final document = await Pdf().open(PdfFile(output));
    try {
      final pages = await document.pageInfo();
      expect(pages, hasLength(3));
      for (var index = 0; index < pages.length; index++) {
        final stamps = (await document.annotations(index))
            .where((annotation) =>
                annotation.subtype == PdfAnnotationSubtype.stamp)
            .toList();
        expect(stamps, hasLength(index == 1 ? 0 : 1));
        expect(
            await document.text(pages: PdfPages.single(index)),
            contains([
              'IMAGE_WATERMARK_PAGE_ONE',
              'IMAGE_WATERMARK_PAGE_TWO',
              'IMAGE_WATERMARK_PAGE_THREE',
            ][index]));
      }
      expect(pages[0].width, closeTo(595.28, .1));
      expect(pages[1].width, greaterThan(pages[1].height));
    } finally {
      await document.dispose();
    }
  });

  test('missing watermark asset fails safely without retaining an output',
      () async {
    final input = DocumentInput(
        path: source.path, name: 'source.pdf', size: await source.length());
    final session = PdfAnnotationSession()
      ..addImageWatermark(config(path: '${root.path}/missing.png'));
    await expectLater(
      service.export(input: input, session: session, operationId: 'failed'),
      throwsA(isA<ProcessingFailure>()),
    );
    expect(File('${root.path}/source annotated.pdf').existsSync(), isFalse);
  });

  test('bounded preview uses the export page geometry and removes its temp PDF',
      () async {
    final watermark = config(pages: const [1, 2]);
    final preview = await service.createImageWatermarkPreview(
        input: DocumentInput(
            path: source.path, name: 'source.pdf', size: await source.length()),
        watermark: watermark,
        pageNumber: 2);
    final doc = await Pdf().open(PdfFile(preview));
    try {
      final annotation = (await doc.annotations(1))
          .singleWhere((item) => item.subtype == PdfAnnotationSubtype.stamp);
      final expected = PdfImageWatermarkGeometry.rectFor(watermark,
          (await doc.pageInfo())[1].width, (await doc.pageInfo())[1].height);
      expect(annotation.bounds!.x, closeTo(expected.x, .1));
      expect(annotation.bounds!.y, closeTo(expected.y, .1));
      expect(annotation.bounds!.width, closeTo(expected.width, .1));
      expect(annotation.bounds!.height, closeTo(expected.height, .1));
    } finally {
      await doc.dispose();
    }
    final directory = preview.parent;
    await directory.delete(recursive: true);
    expect(await directory.exists(), isFalse);
  });
}
