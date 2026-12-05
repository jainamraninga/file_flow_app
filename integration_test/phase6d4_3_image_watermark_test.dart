import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:fileflow/features/processing/data/conversion_history_repository.dart';
import 'package:fileflow/features/processing/models/pdf_image_watermark.dart';
import 'package:fileflow/features/processing/models/processing_models.dart';
import 'package:fileflow/features/processing/ui/pdf_annotation_editor_screen.dart';
import 'package:fileflow/features/processing/ui/pdf_result_screen.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pdfrx/pdfrx.dart' as pdfrx;
import 'package:pdf_manipulator/io.dart';
import 'package:pdf_manipulator/pdf_manipulator.dart' hide PdfPoint;

import '../test/support/phase6d4_2_fixture_factory.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late Phase6D42FixtureCorpus corpus;

  setUpAll(() async => pdfrx.pdfrxFlutterInitialize());
  setUp(() async {
    root = await Directory.systemTemp.createTemp('fileflow-6d43-device-');
    corpus = await Phase6D42FixtureCorpus.create(root);
  });
  tearDown(() async => root.delete(recursive: true));

  testWidgets(
      'image watermark applies to selected pages, undo/redo and exports',
      (tester) async {
    final source = corpus['numbered-20-pages.pdf'];
    final original = sha256.convert(await source.readAsBytes());
    final editor = PdfAnnotationEditorTestController();
    final router = _router(editor);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await editor.openPdf(source.path);
    await _pumpUntil(
        tester, find.byKey(const Key('pdf-editor-page-overlay-1')));

    final clock = Stopwatch()..start();
    await editor.stageImageWatermark(corpus['semi-transparent.png'].path,
        pageNumbers: const [2, 4],
        opacity: .47,
        relativeSize: .22,
        position: PdfImageWatermarkPosition.bottomRight);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.textContaining('1 pending object'), findsOneWidget);
    clock.stop();
    expect(editor.snapshot.imageWatermarks, hasLength(1));
    final operation = editor.snapshot.imageWatermarks.single;
    expect(operation.pageNumbers, [2, 4]);
    expect(operation.assetPath, isNot(corpus['semi-transparent.png'].path));
    expect(await File(operation.assetPath).exists(), isTrue);
    expect(editor.snapshot.canUndo, isTrue);
    editor.undo();
    expect(editor.snapshot.imageWatermarks, isEmpty);
    editor.redo();
    expect(editor.snapshot.imageWatermarks.single.id, operation.id);
    expect(
        editor.snapshot.imageWatermarks.single.assetPath, operation.assetPath);
    await editor.stageImageWatermark(corpus['transparent.png'].path,
        pageNumbers: const [5], opacity: 1);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.textContaining('2 pending objects'), findsOneWidget);

    final independent = Stopwatch()..start();
    await editor.save();
    await _pumpUntil(tester, find.text('PDF created'), maxFrames: 360);
    independent.stop();
    final history = ConversionHistoryRepository();
    try {
      final records = await history.list(query: source.uri.pathSegments.last);
      expect(records, hasLength(1));
      final output = File(records.single.outputPath);
      expect(await source.exists(), isTrue);
      expect(sha256.convert(await source.readAsBytes()), original);
      final pdf = Pdf();
      final document = await pdf.open(PdfFile(output));
      late final PdfRect selectedBounds;
      try {
        final pages = await document.pageInfo();
        expect(pages, hasLength(20));
        for (var page = 0; page < 20; page++) {
          final stamps = (await document.annotations(page))
              .where((item) => item.subtype == PdfAnnotationSubtype.stamp)
              .toList();
          expect(stamps, hasLength(page == 1 || page == 3 || page == 4 ? 1 : 0),
              reason: 'Unexpected image stamp count on page ${page + 1}.');
          final text = await document.text(pages: PdfPages.single(page));
          expect(
              text,
              contains(
                  'NUMBERED_PAGE_${(page + 1).toString().padLeft(2, '0')}'));
        }
        selectedBounds = (await document.annotations(1))
            .singleWhere((item) => item.subtype == PdfAnnotationSubtype.stamp)
            .bounds!;
      } finally {
        await document.dispose();
      }

      final before = await pdfrx.PdfDocument.openFile(source.path);
      final after = await pdfrx.PdfDocument.openFile(output.path);
      try {
        final unchangedBefore = await before.pages[0].render(fullWidth: 400);
        final unchangedAfter = await after.pages[0].render(fullWidth: 400);
        expect(unchangedBefore, isNotNull);
        expect(unchangedAfter, isNotNull);
        expect(unchangedBefore!.pixels, orderedEquals(unchangedAfter!.pixels),
            reason: 'Unselected page 1 should render unchanged.');

        final page = after.pages[1];
        final renderHeight = 400 * page.height / page.width;
        final affectedBefore = await before.pages[1]
            .render(fullWidth: 400, fullHeight: renderHeight);
        final affectedAfter =
            await page.render(fullWidth: 400, fullHeight: renderHeight);
        expect(affectedBefore, isNotNull);
        expect(affectedAfter, isNotNull);
        final scale = affectedAfter!.width / page.width;
        final left = (selectedBounds.x * scale)
            .floor()
            .clamp(0, affectedAfter.width - 1);
        final right = ((selectedBounds.x + selectedBounds.width) * scale)
            .ceil()
            .clamp(0, affectedAfter.width);
        final top =
            ((page.height - selectedBounds.y - selectedBounds.height) * scale)
                .floor()
                .clamp(0, affectedAfter.height - 1);
        final bottom = ((page.height - selectedBounds.y) * scale)
            .ceil()
            .clamp(0, affectedAfter.height);
        var changed = 0;
        for (var y = top; y < bottom; y++) {
          for (var x = left; x < right; x++) {
            final offset = (y * affectedAfter.width + x) * 4;
            if (affectedBefore!.pixels[offset] !=
                    affectedAfter.pixels[offset] ||
                affectedBefore.pixels[offset + 1] !=
                    affectedAfter.pixels[offset + 1] ||
                affectedBefore.pixels[offset + 2] !=
                    affectedAfter.pixels[offset + 2]) {
              changed++;
            }
          }
        }
        expect(changed, greaterThan(100),
            reason:
                'PDFium should render the stamp inside its exported bounds.');
        unchangedBefore.dispose();
        unchangedAfter.dispose();
        affectedBefore!.dispose();
        affectedAfter.dispose();

        final transparentBefore = await before.pages[4].render(
            fullWidth: 400,
            fullHeight: 400 * before.pages[4].height / before.pages[4].width);
        final transparentAfter = await after.pages[4].render(
            fullWidth: 400,
            fullHeight: 400 * after.pages[4].height / after.pages[4].width);
        expect(transparentBefore, isNotNull);
        expect(transparentAfter, isNotNull);
        expect(
            transparentBefore!.pixels, orderedEquals(transparentAfter!.pixels),
            reason:
                'Fully transparent PNG pixels must reveal original content.');
        transparentBefore.dispose();
        transparentAfter.dispose();
      } finally {
        await before.dispose();
        await after.dispose();
      }
      // ignore: avoid_print
      print('IMAGE_WATERMARK_BENCH pages=20 affectedPages=3 '
          'inputBytes=${await source.length()} imageBytes=${await corpus['semi-transparent.png'].length()} '
          'outputBytes=${await output.length()} stagingMs=${clock.elapsedMilliseconds} '
          'endToEndMs=${independent.elapsedMilliseconds} appReportedMs=${records.single.durationMs}');
      expect(records.single.pageCount, 20);
      expect(records.single.status, 'completed');
    } finally {
      await history.close();
      router.dispose();
    }
  }, timeout: const Timeout(Duration(minutes: 6)));

  testWidgets('rotated PDF image watermark remains within exported placement',
      (tester) async {
    final source = corpus['rotated-0-90-180-270.pdf'];
    final sourceHash = sha256.convert(await source.readAsBytes());
    final editor = PdfAnnotationEditorTestController();
    final router = _router(editor);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await editor.openPdf(source.path);
    await _pumpUntil(
        tester, find.byKey(const Key('pdf-editor-page-overlay-1')));
    await editor.stageImageWatermark(
        corpus['asymmetric-top-left-right.png'].path,
        pageNumbers: const [2],
        opacity: .8,
        position: PdfImageWatermarkPosition.topLeft);
    await editor.save();
    await _pumpUntil(tester, find.text('PDF created'), maxFrames: 360);
    final history = ConversionHistoryRepository();
    try {
      final records = await history.list(query: source.uri.pathSegments.last);
      expect(records, hasLength(1));
      final output = File(records.single.outputPath);
      final doc = await Pdf().open(PdfFile(output));
      late final PdfPageInfo rotatedPage;
      late final PdfRect stampBounds;
      try {
        final pages = await doc.pageInfo();
        expect(pages.map((item) => item.rotation), [
          PdfRotation.r0,
          PdfRotation.r90,
          PdfRotation.r180,
          PdfRotation.r270
        ]);
        for (var page = 0; page < 4; page++) {
          final stamps = (await doc.annotations(page))
              .where((item) => item.subtype == PdfAnnotationSubtype.stamp);
          expect(stamps.length, page == 1 ? 1 : 0);
        }
        rotatedPage = pages[1];
        stampBounds = (await doc.annotations(1))
            .singleWhere((item) => item.subtype == PdfAnnotationSubtype.stamp)
            .bounds!;
      } finally {
        await doc.dispose();
      }
      expect(sha256.convert(await source.readAsBytes()), sourceHash);
      final before = await pdfrx.PdfDocument.openFile(source.path);
      final viewer = await pdfrx.PdfDocument.openFile(output.path);
      try {
        final page = viewer.pages[1];
        final renderHeight = 420 * page.height / page.width;
        final beforeRender = await before.pages[1]
            .render(fullWidth: 420, fullHeight: renderHeight);
        final afterRender =
            await page.render(fullWidth: 420, fullHeight: renderHeight);
        expect(beforeRender, isNotNull);
        expect(afterRender, isNotNull);
        final scale = afterRender!.width / rotatedPage.effectiveWidth;
        final minX =
            (stampBounds.y * scale).floor().clamp(0, afterRender.width - 1);
        final maxX = ((stampBounds.y + stampBounds.height) * scale)
            .ceil()
            .clamp(0, afterRender.width);
        final minY =
            (stampBounds.x * scale).floor().clamp(0, afterRender.height - 1);
        final maxY = ((stampBounds.x + stampBounds.width) * scale)
            .ceil()
            .clamp(0, afterRender.height);
        var changed = 0;
        var minChangedX = afterRender.width;
        var maxChangedX = 0;
        var minChangedY = afterRender.height;
        var maxChangedY = 0;
        for (var y = 0; y < afterRender.height; y++) {
          for (var x = 0; x < afterRender.width; x++) {
            final offset = (y * afterRender.width + x) * 4;
            if (beforeRender!.pixels[offset] != afterRender.pixels[offset] ||
                beforeRender.pixels[offset + 1] !=
                    afterRender.pixels[offset + 1] ||
                beforeRender.pixels[offset + 2] !=
                    afterRender.pixels[offset + 2]) {
              changed++;
              minChangedX = x < minChangedX ? x : minChangedX;
              maxChangedX = x > maxChangedX ? x : maxChangedX;
              minChangedY = y < minChangedY ? y : minChangedY;
              maxChangedY = y > maxChangedY ? y : maxChangedY;
            }
          }
        }
        expect(changed, greaterThan(100));
        expect(minChangedX, closeTo(minX, 2));
        expect(maxChangedX, closeTo(maxX, 2));
        expect(minChangedY, closeTo(minY, 2));
        expect(maxChangedY, closeTo(maxY, 2));
        beforeRender!.dispose();
        afterRender.dispose();
      } finally {
        await before.dispose();
        await viewer.dispose();
      }
    } finally {
      await history.close();
      router.dispose();
    }
  }, timeout: const Timeout(Duration(minutes: 6)));

  testWidgets('single-page and 100-page image watermark performance bounds',
      (tester) async {
    for (final spec in [
      (name: 'single-a4.pdf', pages: 1),
      (name: 'image-watermark-100-pages.pdf', pages: 100),
    ]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      final source = corpus[spec.name];
      final sourceHash = sha256.convert(await source.readAsBytes());
      final editor = PdfAnnotationEditorTestController();
      final router = _router(editor);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      await editor.openPdf(source.path);
      await _pumpUntil(
          tester, find.byKey(const Key('pdf-editor-page-overlay-1')));
      if (spec.pages == 100) {
        await Future<void>.delayed(const Duration(seconds: 3));
      }
      final selectedPages =
          List<int>.generate(spec.pages, (index) => index + 1);
      await editor.stageImageWatermark(corpus['semi-transparent.png'].path,
          pageNumbers: selectedPages,
          position: PdfImageWatermarkPosition.topCenter,
          opacity: .5);
      final elapsed = Stopwatch()..start();
      await editor.save();
      await _pumpUntil(tester, find.text('PDF created'), maxFrames: 600);
      elapsed.stop();
      if (spec.pages == 100) {
        await Future<void>.delayed(const Duration(seconds: 2));
      }
      final history = ConversionHistoryRepository();
      try {
        final records = await history.list(query: source.uri.pathSegments.last);
        expect(records, hasLength(1));
        final output = File(records.single.outputPath);
        final document = await Pdf().open(PdfFile(output));
        try {
          expect(document.pageCount, spec.pages);
          for (var page = 0; page < spec.pages; page++) {
            final stamps = (await document.annotations(page))
                .where((item) => item.subtype == PdfAnnotationSubtype.stamp);
            expect(stamps.length, 1,
                reason: 'Missing stamp on page ${page + 1}');
          }
        } finally {
          await document.dispose();
        }
        expect(sha256.convert(await source.readAsBytes()), sourceHash);
        // ignore: avoid_print
        print('IMAGE_WATERMARK_SIZE_TIER pages=${spec.pages} '
            'inputBytes=${await source.length()} '
            'imageBytes=${await corpus['semi-transparent.png'].length()} '
            'outputBytes=${await output.length()} '
            'independentElapsedMs=${elapsed.elapsedMilliseconds} '
            'appReportedMs=${records.single.durationMs}');
      } finally {
        await history.close();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle(const Duration(milliseconds: 50));
        router.dispose();
      }
    }
  }, timeout: const Timeout(Duration(minutes: 12)));
}

GoRouter _router(PdfAnnotationEditorTestController editor) => GoRouter(
      initialLocation: '/pdf/annotate',
      routes: [
        GoRoute(
            path: '/pdf/annotate',
            builder: (_, __) =>
                PdfAnnotationEditorScreen(testController: editor)),
        GoRoute(
            path: '/pdf-result',
            builder: (_, state) =>
                PdfResultScreen(result: state.extra! as ProcessingResult)),
      ],
    );

Future<void> _pumpUntil(WidgetTester tester, Finder finder,
    {int maxFrames = 160}) async {
  for (var frame = 0; frame < maxFrames; frame++) {
    if (finder.evaluate().isNotEmpty) return;
    await tester.pump(const Duration(milliseconds: 100));
  }
  fail('Timed out waiting for $finder.');
}
