import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:fileflow/features/processing/data/conversion_history_repository.dart';
import 'package:fileflow/features/processing/models/pdf_annotation_session.dart';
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
  late Directory fixtureRoot;
  late Phase6D42FixtureCorpus corpus;

  setUpAll(() async {
    await pdfrx.pdfrxFlutterInitialize();
  });

  setUp(() async {
    fixtureRoot =
        await Directory.systemTemp.createTemp('fileflow-6d42-device-');
    corpus = await Phase6D42FixtureCorpus.create(fixtureRoot);
  });

  tearDown(() async {
    await fixtureRoot.delete(recursive: true);
  });

  testWidgets(
    'offline editor validates image edits, watermark, export and source safety',
    (tester) async {
      final source = corpus['numbered-20-pages.pdf'];
      final sourceHash = sha256.convert(await source.readAsBytes());
      final editor = PdfAnnotationEditorTestController();
      final router = GoRouter(
        initialLocation: '/pdf/annotate',
        routes: [
          GoRoute(
            path: '/pdf/annotate',
            builder: (_, __) => PdfAnnotationEditorScreen(
              testController: editor,
            ),
          ),
          GoRoute(
            path: '/pdf-result',
            builder: (_, state) =>
                PdfResultScreen(result: state.extra! as ProcessingResult),
          ),
        ],
      );
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      await editor.openPdf(source.path);
      await _pumpUntil(
          tester, find.byKey(const Key('pdf-editor-page-overlay-1')));

      final pageRect =
          tester.getRect(find.byKey(const Key('pdf-editor-page-overlay-1')));
      expect(pageRect.width, greaterThan(150));
      expect(pageRect.height, greaterThan(200));

      // Import and place one transparent PNG and one JPEG through the same
      // production asset importer and annotation session used by the editor.
      await editor.stageImage(corpus['semi-transparent.png'].path);
      await editor.placeImage(pageNumber: 1, centerX: .25, centerY: .3);
      var png = editor.snapshot.images.single;
      expect(png.pixelWidth, 48);
      expect(png.pixelHeight, 32);
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      final imageFinder = find.byKey(const Key('pdf-editor-image-object'));
      expect(imageFinder, findsOneWidget);
      final beforeResize = tester.getRect(imageFinder);

      await editor.updateImageGeometry(png.id, x: .35, y: .4, width: .4);
      png = editor.snapshot.images.single;
      expect(png.x, closeTo(.35, .0001));
      expect(png.y, closeTo(.4, .0001));
      expect(png.width, closeTo(.4, .0001));
      expect(png.height, closeTo(.4 * 595 / (842 * 1.5), .0002));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      final afterResize = tester.getRect(imageFinder);
      expect(afterResize.width, greaterThan(beforeResize.width));
      expect(afterResize.height, greaterThan(beforeResize.height));
      expect(afterResize.width / afterResize.height,
          closeTo(beforeResize.width / beforeResize.height, .03));

      final originalWidth = png.width;
      editor.undo();
      expect(editor.snapshot.images.single.width, lessThan(originalWidth));
      editor.redo();
      expect(
          editor.snapshot.images.single.width, closeTo(originalWidth, .0001));

      // Boundary requests are clamped by the production editor model.
      await editor.updateImageGeometry(png.id, x: .99, y: .99, width: .4);
      png = editor.snapshot.images.single;
      expect(png.x + png.width, lessThanOrEqualTo(1.000001));
      expect(png.y + png.height, lessThanOrEqualTo(1.000001));
      editor.setImageOpacity(png.id, .55);
      expect(editor.snapshot.images.single.opacity, closeTo(.55, .0001));
      await editor.updateImageGeometry(png.id, x: .05, y: .75, width: .4);
      png = editor.snapshot.images.single;

      await editor.stageImage(corpus['normal.jpeg'].path);
      await editor.placeImage(pageNumber: 2, centerX: .68, centerY: .55);
      expect(editor.snapshot.images, hasLength(2));
      expect(editor.snapshot.images.last.pixelWidth, greaterThan(0));
      expect(editor.snapshot.images.last.pixelHeight, greaterThan(0));
      final jpegId = editor.snapshot.images.last.id;
      editor.deleteImage(jpegId);
      expect(editor.snapshot.images, hasLength(1));
      editor.undo();
      expect(editor.snapshot.images, hasLength(2));
      editor.redo();
      expect(editor.snapshot.images, hasLength(1));

      await editor.stageImage(corpus['transparent.png'].path);
      await editor.placeImage(pageNumber: 2, centerX: .15, centerY: .82);
      expect(editor.snapshot.images, hasLength(2));

      editor.addStroke(1, const [
        PdfNormalizedPoint(.15, .18),
        PdfNormalizedPoint(.24, .22),
        PdfNormalizedPoint(.33, .2),
      ]);
      expect(editor.snapshot.strokes, hasLength(1));
      editor.undo();
      expect(editor.snapshot.strokes, isEmpty);
      editor.redo();
      expect(editor.snapshot.strokes, hasLength(1));

      await _tapKey(tester, 'pdf-editor-add-text-watermark');
      await tester.enterText(
          find.byKey(const Key('pdf-watermark-text')), 'ACCEPTANCE 6D4.2');
      await tester.ensureVisible(find.byKey(const Key('pdf-watermark-scope')));
      await tester.tap(find.text('All pages'));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(find.text('Will affect 20 page(s).'), findsOneWidget);
      await tester
          .ensureVisible(find.byKey(const Key('pdf-watermark-preview')));
      await tester.tap(find.byKey(const Key('pdf-watermark-preview')));
      await _pumpUntil(
          tester, find.byKey(const Key('pdf-watermark-preview-title')));
      await tester.tap(find.byIcon(Icons.close).last);
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      await tester.ensureVisible(find.byKey(const Key('pdf-watermark-apply')));
      await tester.tap(find.byKey(const Key('pdf-watermark-apply')));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(editor.snapshot.textWatermarks, hasLength(1));
      expect(editor.snapshot.textWatermarks.single.pageNumbers,
          List<int>.generate(20, (index) => index + 1));

      final exportClock = Stopwatch()..start();
      expect(editor.snapshot.images, hasLength(2));
      await _tapKey(tester, 'pdf-editor-save-copy');
      await _pumpUntil(tester, find.text('PDF created'), maxFrames: 240);
      exportClock.stop();
      await tester.pump(const Duration(seconds: 1));

      expect(await source.exists(), isTrue);
      expect(sha256.convert(await source.readAsBytes()), sourceHash);
      final repository = ConversionHistoryRepository();
      try {
        final records =
            await repository.list(query: source.uri.pathSegments.last);
        expect(records, hasLength(1),
            reason: 'A successful export writes one history record.');
        final record = records.single;
        // ignore: avoid_print
        print('ACCEPTANCE_20_PAGE inputBytes=${await source.length()} '
            'outputBytes=${record.outputBytes} '
            'independentElapsedMs=${exportClock.elapsedMilliseconds} '
            'appReportedElapsedMs=${record.durationMs}');
        expect(record.status, 'completed');
        expect(record.pageCount, 20);
        final output = File(record.outputPath);
        expect(await output.exists(), isTrue);

        final pdf = Pdf();
        final document = await pdf.open(PdfFile(output));
        try {
          expect(document.pageCount, 20);
          final texts = await document.text(pages: const PdfPages.range(0, 20));
          expect(texts, contains('NUMBERED_PAGE_01'));
          expect(texts, contains('NUMBERED_PAGE_20'));
          for (var page = 0; page < 20; page++) {
            expect(
              (await document.annotations(page))
                  .where((annotation) =>
                      annotation.subtype == PdfAnnotationSubtype.watermark)
                  .length,
              1,
              reason: 'Watermark missing from page ${page + 1}.',
            );
          }
          final pageInfo = await document.pageInfo();
          expect(pageInfo, hasLength(20));
          final firstPageStamps = (await document.annotations(0))
              .where((annotation) =>
                  annotation.subtype == PdfAnnotationSubtype.stamp)
              .toList();
          expect(firstPageStamps, hasLength(2),
              reason: 'Page 1 contains one semi-alpha image and one stroke.');
          expect(firstPageStamps.map((stamp) => stamp.bounds),
              everyElement(isNotNull));
          expect(
              firstPageStamps
                  .map((stamp) => stamp.bounds!.width)
                  .reduce((left, right) => left > right ? left : right),
              greaterThan(100));
          final secondPageStamps = (await document.annotations(1))
              .where((annotation) =>
                  annotation.subtype == PdfAnnotationSubtype.stamp)
              .toList();
          expect(secondPageStamps, hasLength(1),
              reason: 'Page 2 contains one fully transparent PNG stamp.');
          expect(pageInfo[4].width, greaterThan(pageInfo[4].height),
              reason: 'Mixed landscape page dimensions survive export.');
        } finally {
          await document.dispose();
        }

        final viewer = await pdfrx.PdfDocument.openFile(output.path);
        final sourcePdfium = await pdfrx.PdfDocument.openFile(source.path);
        try {
          final rendered = await viewer.pages.first.render(fullWidth: 360);
          expect(rendered, isNotNull);
          final beforeSemiAlpha =
              await sourcePdfium.pages.first.render(fullWidth: 360);
          expect(beforeSemiAlpha, isNotNull);
          final beforeSemiPixels = beforeSemiAlpha!.pixels;
          final afterSemiPixels = rendered!.pixels;
          var changedInImageRegion = 0;
          for (var y = 30; y < 130; y++) {
            for (var x = 18; x < 162; x++) {
              final offset = (y * rendered.width + x) * 4;
              if (beforeSemiPixels[offset] != afterSemiPixels[offset] ||
                  beforeSemiPixels[offset + 1] != afterSemiPixels[offset + 1] ||
                  beforeSemiPixels[offset + 2] != afterSemiPixels[offset + 2]) {
                changedInImageRegion++;
              }
            }
          }
          expect(changedInImageRegion, greaterThan(200),
              reason:
                  'The semi-transparent PNG stamp is visible in its region.');
          beforeSemiAlpha.dispose();
          rendered.dispose();
          final beforeTransparent =
              await sourcePdfium.pages[1].render(fullWidth: 360);
          final afterTransparent = await viewer.pages[1].render(fullWidth: 360);
          expect(beforeTransparent, isNotNull);
          expect(afterTransparent, isNotNull);
          final beforePixels = beforeTransparent!.pixels;
          final afterPixels = afterTransparent!.pixels;
          var unchanged = 0;
          var compared = 0;
          // The transparent PNG on page 2 is near the upper-left corner; the
          // center watermark does not overlap this sampled region.
          for (var y = 20; y < 75; y++) {
            for (var x = 35; x < 110; x++) {
              final offset = (y * beforeTransparent.width + x) * 4;
              compared++;
              if (beforePixels[offset] == afterPixels[offset] &&
                  beforePixels[offset + 1] == afterPixels[offset + 1] &&
                  beforePixels[offset + 2] == afterPixels[offset + 2]) {
                unchanged++;
              }
            }
          }
          expect(unchanged / compared, greaterThan(.98),
              reason: 'A fully transparent stamp keeps page content visible.');
          beforeTransparent.dispose();
          afterTransparent.dispose();
        } finally {
          await sourcePdfium.dispose();
          await viewer.dispose();
        }
      } finally {
        await repository.close();
      }
      router.dispose();
    },
    timeout: const Timeout(Duration(minutes: 6)),
  );

  testWidgets(
    'asymmetric image on a 90-degree page exports at the transformed location',
    (tester) async {
      final source = corpus['rotated-0-90-180-270.pdf'];
      final sourceHash = sha256.convert(await source.readAsBytes());
      final editor = PdfAnnotationEditorTestController();
      final router = _editorRouter(editor);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      await editor.openPdf(source.path);
      await _pumpUntil(
          tester, find.byKey(const Key('pdf-editor-page-overlay-1')));
      await editor.stageImage(corpus['asymmetric-top-left-right.png'].path);
      await editor.placeImage(pageNumber: 2, centerX: .65, centerY: .3);
      final placed = editor.snapshot.images.single;
      expect(placed.pageNumber, 2);
      expect(placed.x, greaterThan(.4));
      expect(placed.x + placed.width, lessThan(1));

      await editor.save();
      await _pumpUntil(tester, find.text('PDF created'), maxFrames: 300);
      final repository = ConversionHistoryRepository();
      try {
        final records =
            await repository.list(query: source.uri.pathSegments.last);
        expect(records, hasLength(1));
        final output = File(records.single.outputPath);
        expect(await source.exists(), isTrue);
        expect(sha256.convert(await source.readAsBytes()), sourceHash);

        final pdf = Pdf();
        final document = await pdf.open(PdfFile(output));
        late final PdfPageInfo rotatedPage;
        late final PdfRect imageBounds;
        try {
          final pages = await document.pageInfo();
          expect(pages.map((page) => page.rotation), [
            PdfRotation.r0,
            PdfRotation.r90,
            PdfRotation.r180,
            PdfRotation.r270,
          ]);
          rotatedPage = pages[1];
          final stamps = (await document.annotations(1))
              .where((annotation) =>
                  annotation.subtype == PdfAnnotationSubtype.stamp)
              .toList();
          expect(stamps, hasLength(1));
          imageBounds = stamps.single.bounds!;
        } finally {
          await document.dispose();
        }

        final before = await pdfrx.PdfDocument.openFile(source.path);
        final after = await pdfrx.PdfDocument.openFile(output.path);
        try {
          final beforePage = before.pages[1];
          final afterPage = after.pages[1];
          expect(afterPage.width, greaterThan(afterPage.height));
          final renderHeight = 420 * afterPage.height / afterPage.width;
          final beforeRender =
              await beforePage.render(fullWidth: 420, fullHeight: renderHeight);
          final afterRender =
              await afterPage.render(fullWidth: 420, fullHeight: renderHeight);
          expect(beforeRender, isNotNull);
          expect(afterRender, isNotNull);
          final scale = afterRender!.width / rotatedPage.effectiveWidth;
          final sampleX = ((imageBounds.y + imageBounds.height * .94) * scale)
              .round()
              .clamp(0, afterRender.width - 1);
          final sampleY = ((imageBounds.x + imageBounds.width * .5) * scale)
              .round()
              .clamp(0, afterRender.height - 1);
          final rgba = afterRender.pixels;
          var changed = 0;
          var minX = afterRender.width;
          var maxX = 0;
          var minY = afterRender.height;
          var maxY = 0;
          for (var y = 0; y < afterRender.height; y++) {
            for (var x = 0; x < afterRender.width; x++) {
              final offset = (y * afterRender.width + x) * 4;
              if (beforeRender!.pixels[offset] != rgba[offset] ||
                  beforeRender.pixels[offset + 1] != rgba[offset + 1] ||
                  beforeRender.pixels[offset + 2] != rgba[offset + 2]) {
                changed++;
                minX = math.min(minX, x);
                maxX = math.max(maxX, x);
                minY = math.min(minY, y);
                maxY = math.max(maxY, y);
              }
            }
          }
          expect(changed, greaterThan(200));
          expect(minX, closeTo(imageBounds.y * scale, 2));
          expect(
              maxX, closeTo((imageBounds.y + imageBounds.height) * scale, 2));
          expect(minY, closeTo(imageBounds.x * scale, 2));
          expect(maxY, closeTo((imageBounds.x + imageBounds.width) * scale, 2));
          expect(sampleX, inInclusiveRange(minX, maxX));
          expect(sampleY, inInclusiveRange(minY, maxY));
          beforeRender!.dispose();
          afterRender.dispose();
        } finally {
          await before.dispose();
          await after.dispose();
        }
      } finally {
        await repository.close();
      }
      router.dispose();
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}

GoRouter _editorRouter(PdfAnnotationEditorTestController editor) => GoRouter(
      initialLocation: '/pdf/annotate',
      routes: [
        GoRoute(
          path: '/pdf/annotate',
          builder: (_, __) => PdfAnnotationEditorScreen(
            testController: editor,
          ),
        ),
        GoRoute(
          path: '/pdf-result',
          builder: (_, state) =>
              PdfResultScreen(result: state.extra! as ProcessingResult),
        ),
      ],
    );

Future<void> _tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle(const Duration(milliseconds: 100));
}

Future<void> _pumpUntil(
  WidgetTester tester,
  Finder finder, {
  int maxFrames = 120,
}) async {
  for (var frame = 0; frame < maxFrames; frame++) {
    if (finder.evaluate().isNotEmpty) return;
    await tester.pump(const Duration(milliseconds: 100));
  }
  fail('Timed out waiting for $finder.');
}
