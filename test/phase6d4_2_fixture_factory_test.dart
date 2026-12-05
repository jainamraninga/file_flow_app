import 'dart:io';

import 'package:fileflow/features/processing/services/pdf_editor_image_assets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf_manipulator/io.dart';
import 'package:pdf_manipulator/pdf_manipulator.dart';

import 'support/phase6d4_2_fixture_factory.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late Phase6D42FixtureCorpus corpus;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fileflow-6d42-fixtures-');
    corpus = await Phase6D42FixtureCorpus.create(root);
  });

  tearDown(() async {
    await root.delete(recursive: true);
  });

  test('fixture corpus records local file sizes and SHA-256 hashes', () async {
    final fixtureMap = corpus.manifest['fixtures']! as Map<String, Object?>;
    expect(
        fixtureMap.keys,
        containsAll([
          'single-a4.pdf',
          'mixed-portrait-landscape.pdf',
          'rotated-0-90-180-270.pdf',
          'numbered-20-pages.pdf',
          'password-protected.pdf',
          'malformed.pdf',
          'annotations-and-form.pdf',
          'opaque.png',
          'transparent.png',
          'semi-transparent.png',
          'normal.jpeg',
          for (var orientation = 1; orientation <= 8; orientation++)
            'exif-orientation-$orientation.jpeg',
          'asymmetric-top-left-right.png',
          'malformed-image.png',
        ]));

    for (final entry in corpus.files.entries) {
      final metadata = fixtureMap[entry.key]! as Map<String, Object?>;
      expect(metadata['bytes'], await entry.value.length());
      expect(metadata['sha256'], isA<String>());
      expect((metadata['sha256']! as String).length, 64);
    }
    expect(await File('${root.path}/manifest.json').exists(), isTrue);
  });

  test('PDF fixtures expose page dimensions, rotations, fields and annotations',
      () async {
    final pdf = Pdf();
    final mixed =
        await pdf.open(PdfFile(corpus['mixed-portrait-landscape.pdf']));
    try {
      final pages = await mixed.pageInfo();
      expect(pages, hasLength(2));
      expect(pages[0].height, greaterThan(pages[0].width));
      expect(pages[1].width, greaterThan(pages[1].height));
    } finally {
      await mixed.dispose();
    }

    final rotated = await pdf.open(PdfFile(corpus['rotated-0-90-180-270.pdf']));
    try {
      expect((await rotated.pageInfo()).map((page) => page.rotation), [
        PdfRotation.r0,
        PdfRotation.r90,
        PdfRotation.r180,
        PdfRotation.r270,
      ]);
    } finally {
      await rotated.dispose();
    }

    final form = await pdf.open(PdfFile(corpus['annotations-and-form.pdf']));
    try {
      expect(await form.formFields(), isNotEmpty);
      expect(await form.annotations(0), isNotEmpty);
      expect(await form.text(), contains('ANNOTATION_FORM_FIXTURE'));
    } finally {
      await form.dispose();
    }

    final protectedFile = corpus['password-protected.pdf'];
    await expectLater(
        pdf.open(PdfFile(protectedFile)), throwsA(isA<PdfPasswordRequired>()));
    final protected = await pdf.open(PdfFile(
      protectedFile,
      password: 'fileflow-fixture-user',
    ));
    try {
      expect(protected.pageCount, 1);
    } finally {
      await protected.dispose();
    }
  });

  test('PNG alpha and all JPEG EXIF orientations normalize with correct bounds',
      () async {
    final assets = PdfEditorImageAssets();
    try {
      final transparent =
          await assets.importFile(corpus['transparent.png'].path);
      final semi = await assets.importFile(corpus['semi-transparent.png'].path);
      final originalAlpha =
          img.decodePng(await corpus['semi-transparent.png'].readAsBytes())!;
      final normalizedSemi =
          img.decodePng(await File(semi.path).readAsBytes())!;
      expect(
          normalizedSemi.getPixel(12, 12).a, originalAlpha.getPixel(12, 12).a);
      expect(
          img
              .decodePng(await File(transparent.path).readAsBytes())!
              .getPixel(12, 12)
              .a,
          0);

      for (var orientation = 1; orientation <= 8; orientation++) {
        final result = await assets
            .importFile(corpus['exif-orientation-$orientation.jpeg'].path);
        final decoded = img.decodeJpg(await File(result.path).readAsBytes())!;
        final swapsDimensions = orientation >= 5;
        expect(result.width, swapsDimensions ? 120 : 180,
            reason: 'EXIF orientation $orientation');
        expect(result.height, swapsDimensions ? 180 : 120,
            reason: 'EXIF orientation $orientation');
        expect(decoded.exif.imageIfd.orientation ?? 1, 1,
            reason: 'Orientation is baked before PDF stamp export.');
      }
    } finally {
      await assets.dispose();
    }
  });

  test('malformed images are rejected before placement', () async {
    final assets = PdfEditorImageAssets();
    try {
      await expectLater(
        assets.importFile(corpus['malformed-image.png'].path),
        throwsA(isA<FormatException>()),
      );
    } finally {
      await assets.dispose();
    }
  });

  test('on-demand oversized image fixture is rejected before decode', () async {
    final largeRoot = Directory('${root.path}/oversized-corpus');
    final largeCorpus = await Phase6D42FixtureCorpus.create(
      largeRoot,
      includeOversizedImage: true,
    );
    final oversized = largeCorpus['oversized.png'];
    expect(await oversized.length(), greaterThan(12 * 1024 * 1024));
    final assets = PdfEditorImageAssets();
    try {
      await expectLater(
        assets.importFile(oversized.path),
        throwsA(isA<FormatException>()),
      );
    } finally {
      await assets.dispose();
    }
  });
}
