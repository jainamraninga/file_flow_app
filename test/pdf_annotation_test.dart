import 'dart:io';
import 'dart:ui' as ui;

import 'package:fileflow/features/processing/models/pdf_annotation_session.dart';
import 'package:fileflow/features/processing/models/pdf_editor_error.dart';
import 'package:fileflow/features/processing/models/processing_models.dart';
import 'package:fileflow/features/processing/services/output_file_service.dart';
import 'package:fileflow/features/processing/services/pdf_annotation_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_manipulator/io.dart';
import 'package:pdf_manipulator/pdf_manipulator.dart' hide PdfPoint;
import 'package:fileflow/features/processing/services/pdf_editor_image_assets.dart';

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
  late PdfAnnotationService service;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fileflow-annotation-test-');
    service = PdfAnnotationService(outputFiles: _Outputs(root));
    final document = pw.Document();
    document.addPage(pw.Page(
        pageFormat: pdf.PdfPageFormat.a4,
        build: (_) => pw.Center(child: pw.Text('SELECTABLE_ANNOTATION_TEXT'))));
    source = File('${root.path}/source.pdf');
    await source.writeAsBytes(await document.save());
  });

  tearDown(() async {
    await service.dispose();
    await root.delete(recursive: true);
  });

  test('stroke undo and redo restore the exact stroke sequence', () {
    final session = PdfAnnotationSession();
    const first = PdfFreehandStroke(pageNumber: 1, points: [
      PdfNormalizedPoint(0.05, 0.07),
      PdfNormalizedPoint(0.12, 0.14)
    ]);
    const second = PdfFreehandStroke(pageNumber: 2, points: [
      PdfNormalizedPoint(0.06, 0.08),
      PdfNormalizedPoint(0.15, 0.2)
    ]);
    session.add(first);
    session.add(second);
    expect(session.undo(), isTrue);
    expect(session.strokes, [first]);
    expect(session.undo(), isTrue);
    expect(session.strokes, isEmpty);
    expect(session.redo(), isTrue);
    expect(session.strokes, [first]);
    expect(session.redo(), isTrue);
    expect(session.strokes, [first, second]);
  });

  test('mixed stroke and text actions share undo and redo history', () {
    final session = PdfAnnotationSession();
    const stroke = PdfFreehandStroke(
        pageNumber: 1, points: [PdfNormalizedPoint(0.1, 0.2)]);
    const text = PdfTextObject(
      id: 'stable-text-id',
      pageNumber: 2,
      text: 'hello',
      x: 0.2,
      y: 0.3,
      width: 0.4,
      height: 0.1,
    );
    session.add(stroke);
    session.addText(text);
    expect(session.undo(), isTrue);
    expect(session.textObjects, isEmpty);
    expect(session.strokes, [stroke]);
    expect(session.redo(), isTrue);
    expect(session.textObjects, [text]);
    expect(session.removeText(text.id), isTrue);
    expect(session.textObjects, isEmpty);
    expect(session.undo(), isTrue);
    expect(session.textObjects, [text]);
  });

  test('text styling, edits and stable identities survive undo and redo', () {
    final session = PdfAnnotationSession();
    const original = PdfTextObject(
      id: 'stable-id',
      pageNumber: 1,
      text: 'Line one\nLine two',
      x: .1,
      y: .2,
      width: .5,
      height: .2,
    );
    session.addText(original);
    final styled = original.copyWith(
      text: 'Edited 123 !?',
      fontSize: 36,
      color: const ui.Color(0xff123456),
      opacity: .5,
      bold: true,
      italic: true,
      alignment: PdfTextAlignment.right,
    );
    expect(session.updateText(styled), isTrue);
    expect(session.textObjects.single.id, 'stable-id');
    expect(session.textObjects.single.fontSize, 36);
    expect(session.textObjects.single.color, const ui.Color(0xff123456));
    expect(session.textObjects.single.opacity, .5);
    expect(session.textObjects.single.bold, isTrue);
    expect(session.textObjects.single.italic, isTrue);
    expect(session.textObjects.single.alignment, PdfTextAlignment.right);
    expect(session.undo(), isTrue);
    expect(session.textObjects.single, original);
    expect(session.redo(), isTrue);
    expect(session.textObjects.single, styled);
  });

  test('text hit testing is stable-id, page scoped and topmost first', () {
    final session = PdfAnnotationSession()
      ..addText(const PdfTextObject(
        id: 'bottom',
        pageNumber: 1,
        text: 'bottom',
        x: .1,
        y: .1,
        width: .5,
        height: .2,
      ))
      ..addText(const PdfTextObject(
        id: 'top',
        pageNumber: 1,
        text: 'top',
        x: .2,
        y: .15,
        width: .5,
        height: .2,
      ));
    expect(
        session.hitTestText(
            pageNumber: 1, point: const PdfNormalizedPoint(.3, .2)),
        'top');
    expect(
        session.hitTestText(
            pageNumber: 2, point: const PdfNormalizedPoint(.3, .2)),
        isNull);
  });

  test('text move and resize stay within page and undo as single actions', () {
    final session = PdfAnnotationSession()
      ..addText(const PdfTextObject(
        id: 'bounds',
        pageNumber: 1,
        text: 'bounds',
        x: .2,
        y: .25,
        width: .3,
        height: .15,
      ));
    expect(session.moveText('bounds', 10, -10), isTrue);
    expect(session.textById('bounds')!.x, .7);
    expect(session.textById('bounds')!.y, 0);
    expect(session.undo(), isTrue);
    expect(session.textById('bounds')!.x, .2);
    expect(session.resizeText('bounds', 2, 2), isTrue);
    expect(
        session.textById('bounds')!.x + session.textById('bounds')!.width, 1);
    expect(
        session.textById('bounds')!.y + session.textById('bounds')!.height, 1);
    expect(session.undo(), isTrue);
    expect(session.textById('bounds')!.width, .3);
  });

  test('text edit rejects invalid bounds and styles without mutating identity',
      () {
    final session = PdfAnnotationSession()
      ..addText(const PdfTextObject(
        id: 'guarded',
        pageNumber: 1,
        text: 'valid',
        x: .1,
        y: .1,
        width: .3,
        height: .1,
      ));
    expect(session.updateText(session.textObjects.single.copyWith(x: .9)),
        isFalse);
    expect(
        session.updateText(session.textObjects.single.copyWith(fontSize: 73)),
        isFalse);
    expect(
        session.updateText(session.textObjects.single.copyWith(opacity: .05)),
        isFalse);
    expect(session.textById('guarded')!.text, 'valid');
    expect(session.textById('missing'), isNull);
  });

  test(
      'image objects keep stable identity, aspect ratio and mixed undo history',
      () {
    final session = PdfAnnotationSession();
    const image = PdfImageObject(
        id: 'image-1',
        pageNumber: 1,
        assetPath: '/tmp/session/image.png',
        pixelWidth: 400,
        pixelHeight: 200,
        x: .1,
        y: .2,
        width: .4,
        height: .2);
    expect(session.addImage(image), isTrue);
    expect(session.imageById('image-1')!.aspectRatio, 2);
    session.beginImageEdit();
    expect(
        session.updateImage(
            image.copyWith(x: .2, width: .5, height: .25, opacity: .4),
            recordUndo: false),
        isTrue);
    expect(session.imageById('image-1')!.opacity, .4);
    expect(session.undo(), isTrue);
    expect(session.imageById('image-1'), image);
    expect(session.redo(), isTrue);
    expect(session.imageById('image-1')!.x, .2);
    expect(session.removeImage('image-1'), isTrue);
    expect(session.undo(), isTrue);
    expect(session.imageById('image-1'), isNotNull);
    expect(session.addImage(image.copyWith(x: .9)), isFalse);
  });

  test('image resize is one bounded aspect-locked undoable action', () {
    final session = PdfAnnotationSession();
    const image = PdfImageObject(
      id: 'resize-image',
      pageNumber: 1,
      assetPath: '/session/image.png',
      pixelWidth: 400,
      pixelHeight: 200,
      x: .2,
      y: .2,
      width: .4,
      height: .2,
    );
    expect(session.addImage(image), isTrue);

    // A completed handle gesture records its starting snapshot once. Live
    // pointer updates then replace geometry without adding history entries.
    session.beginImageEdit();
    expect(
      session.updateImage(
        image.copyWith(width: .6, height: .3),
        recordUndo: false,
      ),
      isTrue,
    );
    expect(session.undo(), isTrue);
    expect(session.imageById(image.id), image);
    expect(session.canUndo, isTrue); // The original insertion remains undoable.

    expect(session.redo(), isTrue);
    final resized = session.imageById(image.id)!;
    expect(resized.width, .6);
    expect(resized.height, .3);
    expect(resized.width / resized.height, image.aspectRatio);

    // Page-edge constraints are enforced by rejecting invalid geometry.
    expect(
      session.updateImage(
        resized.copyWith(x: .5, width: .6),
        recordUndo: false,
      ),
      isFalse,
    );
    expect(session.imageById(image.id), resized);
  });

  test('stroke, text, and image objects undo and redo in one shared order', () {
    final session = PdfAnnotationSession();
    const stroke = PdfFreehandStroke(
      pageNumber: 1,
      points: [PdfNormalizedPoint(.1, .1), PdfNormalizedPoint(.2, .2)],
    );
    const text = PdfTextObject(
      id: 'mixed-text',
      pageNumber: 1,
      text: 'mixed',
      x: .1,
      y: .1,
      width: .2,
      height: .1,
    );
    const image = PdfImageObject(
      id: 'mixed-image',
      pageNumber: 1,
      assetPath: '/session/image.png',
      pixelWidth: 100,
      pixelHeight: 50,
      x: .2,
      y: .2,
      width: .2,
      height: .1,
    );
    session
      ..add(stroke)
      ..addText(text)
      ..addImage(image);
    expect(session.undo(), isTrue);
    expect(session.imageObjects, isEmpty);
    expect(session.undo(), isTrue);
    expect(session.textObjects, isEmpty);
    expect(session.undo(), isTrue);
    expect(session.strokes, isEmpty);
    expect(session.redo(), isTrue);
    expect(session.strokes, [stroke]);
    expect(session.redo(), isTrue);
    expect(session.textObjects, [text]);
    expect(session.redo(), isTrue);
    expect(session.imageObjects, [image]);
  });

  test('image hit testing chooses the most recently added overlap', () {
    final session = PdfAnnotationSession()
      ..addImage(const PdfImageObject(
        id: 'under',
        pageNumber: 1,
        assetPath: '/under.png',
        pixelWidth: 10,
        pixelHeight: 10,
        x: .1,
        y: .1,
        width: .5,
        height: .5,
      ))
      ..addImage(const PdfImageObject(
        id: 'top',
        pageNumber: 1,
        assetPath: '/top.png',
        pixelWidth: 10,
        pixelHeight: 10,
        x: .2,
        y: .2,
        width: .5,
        height: .5,
      ));
    expect(
        session.hitTestImage(
            pageNumber: 1, point: const PdfNormalizedPoint(.3, .3)),
        'top');
  });

  test('image validation accepts PNG and JPEG and rejects malformed bytes',
      () async {
    final assets = PdfEditorImageAssets();
    final png = img.encodePng(img.Image(width: 24, height: 12, numChannels: 4)
      ..setPixelRgba(2, 2, 255, 0, 0, 100));
    final jpg = img.encodeJpg(img.Image(width: 18, height: 10));
    final pngFile = File('${root.path}/source.png')..writeAsBytesSync(png);
    final jpgFile = File('${root.path}/source.jpg')..writeAsBytesSync(jpg);
    final validPng = await assets.importFile(pngFile.path);
    final validJpg = await assets.importFile(jpgFile.path);
    expect((validPng.format, validPng.width, validPng.height), ('PNG', 24, 12));
    expect(
        (validJpg.format, validJpg.width, validJpg.height), ('JPEG', 18, 10));
    final decodedPng = img.decodePng(await File(validPng.path).readAsBytes())!;
    expect(decodedPng.getPixel(2, 2).a, 100);
    final bad = File('${root.path}/not-an-image.bin')
      ..writeAsBytesSync([1, 2, 3, 4]);
    await expectLater(assets.importFile(bad.path), throwsFormatException);
    await assets.dispose();
    expect(await File(validPng.path).exists(), isFalse);
  });

  test('image Stamp export preserves text and source and counts the annotation',
      () async {
    final assets = PdfEditorImageAssets();
    final pngBytes = img.encodePng(
        img.Image(width: 16, height: 12, numChannels: 4)
          ..setPixelRgba(3, 3, 20, 90, 220, 96));
    final imageFile = File('${root.path}/transparent.png')
      ..writeAsBytesSync(pngBytes);
    final imported = await assets.importFile(imageFile.path);
    final originalBytes = await source.readAsBytes();
    final session = PdfAnnotationSession()
      ..addImage(PdfImageObject(
          id: 'export-image',
          pageNumber: 1,
          assetPath: imported.path,
          pixelWidth: imported.width,
          pixelHeight: imported.height,
          x: .2,
          y: .2,
          width: .2,
          height: .15,
          opacity: .5));
    final result = await service.export(
        input: DocumentInput(
            path: source.path, name: 'source.pdf', size: originalBytes.length),
        session: session,
        operationId: 'image-stamp-test');
    final output = File(result.outputPath);
    expect(await output.exists(), isTrue);
    expect(await source.readAsBytes(), originalBytes);
    final check = await Pdf().open(PdfFile(output));
    try {
      expect((await check.pageInfo()).length, 1);
      expect(await check.text(pages: const PdfPages.single(0)),
          contains('SELECTABLE_ANNOTATION_TEXT'));
      expect(
          (await check.annotations(0))
              .where((a) => a.subtype == PdfAnnotationSubtype.stamp)
              .length,
          1);
    } finally {
      await check.dispose();
    }
    await assets.dispose();
  });

  test('oversized image file is rejected before decoding', () async {
    final assets = PdfEditorImageAssets();
    final oversized = File('${root.path}/oversized.png');
    await oversized.writeAsBytes(
        List<int>.filled(PdfEditorImageAssets.maxFileBytes + 1, 0));
    await expectLater(assets.importFile(oversized.path), throwsFormatException);
    await assets.dispose();
  });

  test('unavailable image during export removes partial output', () async {
    final missing = File('${root.path}/deleted.png');
    final session = PdfAnnotationSession()
      ..addImage(const PdfImageObject(
        id: 'missing-image',
        pageNumber: 1,
        assetPath: '/missing.png',
        pixelWidth: 10,
        pixelHeight: 10,
        x: .1,
        y: .1,
        width: .2,
        height: .2,
      ));
    await expectLater(
      service.export(
        input: DocumentInput(
            path: source.path, name: 'source.pdf', size: await source.length()),
        session: session,
        operationId: 'missing-image-test',
      ),
      throwsA(isA<ProcessingFailure>()),
    );
    expect(await File('${root.path}/source annotated.pdf').exists(), isFalse);
    expect(await source.exists(), isTrue);
    expect(await missing.exists(), isFalse);
  });

  test('mixed stroke and text edit undo redo remains ordered', () {
    final session = PdfAnnotationSession()
      ..add(const PdfFreehandStroke(
          pageNumber: 1, points: [PdfNormalizedPoint(.1, .1)]))
      ..addText(const PdfTextObject(
        id: 'mixed',
        pageNumber: 1,
        text: 'before',
        x: .1,
        y: .1,
        width: .3,
        height: .1,
      ));
    session.updateText(session.textObjects.single.copyWith(text: 'after'));
    expect(session.undo(), isTrue);
    expect(session.textObjects.single.text, 'before');
    expect(session.undo(), isTrue);
    expect(session.textObjects, isEmpty);
    expect(session.strokes, hasLength(1));
    expect(session.redo(), isTrue);
    expect(session.textObjects.single.text, 'before');
    expect(session.redo(), isTrue);
    expect(session.textObjects.single.text, 'after');
  });

  test('preflight rejects empty and malformed inputs with friendly errors',
      () async {
    final empty = File('${root.path}/empty.pdf')..createSync();
    final malformed = File('${root.path}/malformed.pdf')
      ..writeAsStringSync('not a PDF');

    await expectLater(
      service.validateForEditing(DocumentInput(
          path: empty.path, name: empty.uri.pathSegments.last, size: 0)),
      throwsA(isA<PdfEditorError>()
          .having((error) => error.kind, 'kind', PdfEditorErrorKind.malformed)),
    );
    await expectLater(
      service.validateForEditing(DocumentInput(
          path: malformed.path,
          name: malformed.uri.pathSegments.last,
          size: await malformed.length())),
      throwsA(isA<PdfEditorError>()
          .having((error) => error.kind, 'kind', PdfEditorErrorKind.malformed)),
    );
  });

  test('preflight rejects encrypted PDFs before viewer or export', () async {
    final encrypted = File('${root.path}/encrypted.pdf');
    final writer = Pdf();
    final sink = await FileSink.open(encrypted);
    try {
      await writer.rewrite(
        PdfFile(source),
        sink,
        (_) async {},
        save: const PdfSave.full(
          encryption: PdfEncryption.password(
              ownerPassword: 'owner-secret', userPassword: 'user-secret'),
        ),
      );
      await sink.close();
    } finally {
      await writer.dispose();
    }
    await expectLater(
      service.validateForEditing(DocumentInput(
          path: encrypted.path,
          name: encrypted.uri.pathSegments.last,
          size: await encrypted.length())),
      throwsA(isA<PdfEditorError>()
          .having((error) => error.kind, 'kind', PdfEditorErrorKind.password)),
    );
  });

  test('stroke style is immutable per stroke and survives session actions', () {
    final session = PdfAnnotationSession();
    const stroke = PdfFreehandStroke(
      pageNumber: 1,
      points: [PdfNormalizedPoint(0.1, 0.2)],
      color: ui.Color(0xff123456),
      width: 6,
      opacity: 0.3,
    );
    session.add(stroke);
    expect(session.strokes.single.color, const ui.Color(0xff123456));
    expect(session.strokes.single.width, 6);
    expect(session.strokes.single.opacity, 0.3);
    expect(session.hasPendingChanges, isTrue);
  });

  test('hit testing is page-scoped and identifies the most recent stroke', () {
    final session = PdfAnnotationSession()
      ..add(const PdfFreehandStroke(pageNumber: 1, points: [
        PdfNormalizedPoint(0.1, 0.5),
        PdfNormalizedPoint(0.9, 0.5),
      ]))
      ..add(const PdfFreehandStroke(pageNumber: 2, points: [
        PdfNormalizedPoint(0.1, 0.5),
        PdfNormalizedPoint(0.9, 0.5),
      ]));
    expect(
        session.hitTest(
            pageNumber: 1,
            point: const PdfNormalizedPoint(0.5, 0.5),
            pageWidth: 600,
            pageHeight: 800),
        0);
    expect(
        session.hitTest(
            pageNumber: 3,
            point: const PdfNormalizedPoint(0.5, 0.5),
            pageWidth: 600,
            pageHeight: 800),
        -1);
  });

  test('erase and clear are undoable and redoable', () {
    const pageOne = PdfFreehandStroke(
        pageNumber: 1, points: [PdfNormalizedPoint(0.2, 0.2)]);
    const pageTwo = PdfFreehandStroke(
        pageNumber: 2, points: [PdfNormalizedPoint(0.4, 0.4)]);
    final session = PdfAnnotationSession()
      ..add(pageOne)
      ..add(pageTwo);
    expect(session.removeAt(0), isTrue);
    expect(session.strokes, [pageTwo]);
    expect(session.undo(), isTrue);
    expect(session.strokes, [pageOne, pageTwo]);
    expect(session.redo(), isTrue);
    expect(session.strokes, [pageTwo]);
    expect(session.clearPage(2), 1);
    expect(session.hasPendingChanges, isFalse);
    expect(session.undo(), isTrue);
    expect(session.strokes, [pageTwo]);
    expect(session.redo(), isTrue);
    expect(session.strokes, isEmpty);
  });

  test('exports real Stamp annotations and preserves source text and bytes',
      () async {
    final original = await source.readAsBytes();
    final session = PdfAnnotationSession()
      ..add(const PdfFreehandStroke(pageNumber: 1, points: [
        PdfNormalizedPoint(0.14, 0.17),
        PdfNormalizedPoint(0.22, 0.24)
      ]))
      ..add(const PdfFreehandStroke(pageNumber: 1, points: [
        PdfNormalizedPoint(0.3, 0.34),
        PdfNormalizedPoint(0.37, 0.41)
      ]));
    final result = await service.export(
        input: DocumentInput(
            path: source.path, name: 'source.pdf', size: source.lengthSync()),
        session: session,
        operationId: 'annotation-test');

    expect(await source.readAsBytes(), original);
    final check = Pdf();
    final output = await check.open(PdfFile(File(result.outputPath)));
    try {
      expect(await output.text(), contains('SELECTABLE_ANNOTATION_TEXT'));
      final annotations = await output.annotations(0);
      expect(
          annotations
              .where((item) => item.subtype == PdfAnnotationSubtype.stamp),
          hasLength(2));
      expect((await output.pageInfo()).single.width, closeTo(595, 1));
    } finally {
      await output.dispose();
      await check.dispose();
    }
  });

  test('exports a visual text stamp while preserving source text and bytes',
      () async {
    final original = await source.readAsBytes();
    final session = PdfAnnotationSession()
      ..addText(const PdfTextObject(
        id: 'export-text',
        pageNumber: 1,
        text: 'Visual note',
        x: .1,
        y: .2,
        width: .5,
        height: .12,
        fontSize: 18,
        color: ui.Color(0xff1256aa),
        opacity: .65,
        bold: true,
        italic: true,
        alignment: PdfTextAlignment.center,
      ));
    final result = await service.export(
      input: DocumentInput(
          path: source.path, name: 'source.pdf', size: source.lengthSync()),
      session: session,
      operationId: 'text-stamp-test',
    );

    expect(await source.readAsBytes(), original);
    final check = Pdf();
    final output = await check.open(PdfFile(File(result.outputPath)));
    try {
      expect(await output.text(), contains('SELECTABLE_ANNOTATION_TEXT'));
      expect(
          (await output.annotations(0))
              .where((item) => item.subtype == PdfAnnotationSubtype.stamp),
          hasLength(1));
      expect((await output.pageInfo()).single.width, closeTo(595, 1));
    } finally {
      await output.dispose();
      await check.dispose();
    }
  });

  test('stamps keep structural geometry on pages with each rotation', () async {
    for (final rotation in PdfRotation.values) {
      final rotatedPath = File('${root.path}/rotation-${rotation.wire}.pdf');
      final writer = Pdf();
      final sink = await FileSink.open(rotatedPath);
      try {
        await writer.rewrite(PdfFile(source), sink, (editor) async {
          if (rotation != PdfRotation.r0) {
            await editor.setRotation(rotation, pages: const PdfPages.single(0));
          }
        });
        await sink.close();
      } finally {
        await writer.dispose();
      }
      final original = await rotatedPath.readAsBytes();
      final session = PdfAnnotationSession()
        ..addText(PdfTextObject(
          id: 'rotation-${rotation.wire}',
          pageNumber: 1,
          text: 'rotated page',
          x: .12,
          y: .18,
          width: .45,
          height: .12,
        ));
      final result = await service.export(
        input: DocumentInput(
            path: rotatedPath.path,
            name: rotatedPath.uri.pathSegments.last,
            size: rotatedPath.lengthSync()),
        session: session,
        operationId: 'stamp-${rotation.wire}',
      );
      expect(await rotatedPath.readAsBytes(), original);
      final engine = Pdf();
      final output = await engine.open(PdfFile(File(result.outputPath)));
      try {
        final page = (await output.pageInfo()).single;
        expect(page.rotation, rotation);
        expect(
            (await output.annotations(0))
                .where((item) => item.subtype == PdfAnnotationSubtype.stamp),
            hasLength(1));
      } finally {
        await output.dispose();
        await engine.dispose();
      }
    }
  });

  test('exports styled strokes on multiple pages with geometry preserved',
      () async {
    final document = pw.Document();
    document
      ..addPage(pw.Page(
          pageFormat: pdf.PdfPageFormat.a4,
          build: (_) => pw.Center(child: pw.Text('PAGE_ONE_TEXT'))))
      ..addPage(pw.Page(
          pageFormat: pdf.PdfPageFormat.a5,
          build: (_) => pw.Center(child: pw.Text('PAGE_TWO_TEXT'))));
    await source.writeAsBytes(await document.save());
    final session = PdfAnnotationSession()
      ..add(const PdfFreehandStroke(
          pageNumber: 1,
          points: [PdfNormalizedPoint(.1, .2), PdfNormalizedPoint(.2, .3)],
          color: ui.Color(0xff0000ff),
          width: 4,
          opacity: .4))
      ..add(const PdfFreehandStroke(
          pageNumber: 2,
          points: [PdfNormalizedPoint(.7, .8), PdfNormalizedPoint(.8, .9)],
          color: ui.Color(0xff00ff00),
          width: 10,
          opacity: .75));
    final result = await service.export(
        input: DocumentInput(
            path: source.path, name: 'source.pdf', size: source.lengthSync()),
        session: session,
        operationId: 'annotation-multipage-test');
    final check = Pdf();
    final output = await check.open(PdfFile(File(result.outputPath)));
    try {
      final pages = await output.pageInfo();
      expect(pages, hasLength(2));
      expect(pages[0].width, closeTo(595, 1));
      expect(pages[1].width, closeTo(420, 1));
      expect(await output.text(pages: const PdfPages.single(0)),
          contains('PAGE_ONE_TEXT'));
      expect(await output.text(pages: const PdfPages.single(1)),
          contains('PAGE_TWO_TEXT'));
      expect(
          (await output.annotations(0))
              .where((item) => item.subtype == PdfAnnotationSubtype.stamp),
          hasLength(1));
      expect(
          (await output.annotations(1))
              .where((item) => item.subtype == PdfAnnotationSubtype.stamp),
          hasLength(1));
    } finally {
      await output.dispose();
      await check.dispose();
    }
  });

  test('preserves existing markup, links, form fields, stamps and rotation',
      () async {
    final fixturePdf = Pdf();
    final builderSink = await FileSink.open(source);
    await fixturePdf.buildTo(builderSink, (builder) async {
      final page = await builder.addPage(const PdfPageSize.a4());
      await page.text('HIGHLIGHTED_FIXTURE_TEXT',
          markup: const PdfMarkup(PdfMarkupKind.highlight));
      await page.text('LINK_FIXTURE_TEXT',
          link: const PdfLink.url('https://example.org'));
      await page.textField(
          'fixture.name', const PdfRect(x: 72, y: 72, width: 180, height: 24),
          value: 'FileFlow');
      await page.stamp(PdfStamp.approved);
    });
    await builderSink.close();

    final rotateSink = await FileSink.open(File('${root.path}/rotated.pdf'));
    await fixturePdf.rewrite(PdfFile(source), rotateSink, (editor) async {
      await editor.setRotation(PdfRotation.r90,
          pages: const PdfPages.single(0));
    });
    await rotateSink.close();
    await fixturePdf.dispose();
    final rotated = File('${root.path}/rotated.pdf');
    final originalSession = PdfAnnotationSession()
      ..add(const PdfFreehandStroke(
          pageNumber: 1,
          points: [PdfNormalizedPoint(.3, .4), PdfNormalizedPoint(.4, .5)]));
    final result = await service.export(
        input: DocumentInput(
            path: rotated.path,
            name: 'fixture.pdf',
            size: rotated.lengthSync()),
        session: originalSession,
        operationId: 'annotation-compatibility-test');

    final checkEngine = Pdf();
    final output = await checkEngine.open(PdfFile(File(result.outputPath)));
    try {
      final info = await output.pageInfo();
      expect(info.single.rotation, PdfRotation.r90);
      expect(await output.text(), contains('HIGHLIGHTED_FIXTURE_TEXT'));
      expect(await output.text(), contains('LINK_FIXTURE_TEXT'));
      final annotations = await output.annotations(0);
      expect(
          annotations.where((a) => a.subtype == PdfAnnotationSubtype.highlight),
          hasLength(1));
      expect(annotations.where((a) => a.subtype == PdfAnnotationSubtype.link),
          hasLength(1));
      expect(annotations.where((a) => a.subtype == PdfAnnotationSubtype.stamp),
          hasLength(2));
      expect(await output.formFields(), hasLength(1));
    } finally {
      await output.dispose();
      await checkEngine.dispose();
    }
  });
}
