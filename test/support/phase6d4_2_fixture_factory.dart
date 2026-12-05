import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_manipulator/io.dart';
import 'package:pdf_manipulator/pdf_manipulator.dart';

/// Generates small, local-only fixtures for editor integration acceptance.
/// All visible content is synthetic and non-sensitive.
final class Phase6D42FixtureCorpus {
  Phase6D42FixtureCorpus._(this.root, this.files, this.manifest);

  final Directory root;
  final Map<String, File> files;
  final Map<String, Object?> manifest;

  File operator [](String name) => files[name]!;

  static Future<Phase6D42FixtureCorpus> create(
    Directory root, {
    bool includeOversizedImage = false,
  }) async {
    await root.create(recursive: true);
    final files = <String, File>{};

    Future<File> writeBytes(String name, List<int> bytes) async {
      final file = File('${root.path}/$name');
      await file.writeAsBytes(bytes, flush: true);
      files[name] = file;
      return file;
    }

    Future<File> writePdf(String name, pw.Document document) async =>
        writeBytes('$name.pdf', await document.save());

    final single = pw.Document(compress: true)
      ..addPage(_referencePage(
        pageNumber: 1,
        format: pdf.PdfPageFormat.a4,
        labels: const ['A4_SINGLE_PAGE', 'TOP_LEFT', 'TOP_RIGHT'],
      ));
    final singleFile = await writePdf('single-a4', single);

    final mixed = pw.Document(compress: true)
      ..addPage(_referencePage(
        pageNumber: 1,
        format: pdf.PdfPageFormat.a4,
        labels: const ['MIXED_PORTRAIT_PAGE_1'],
      ))
      ..addPage(_referencePage(
        pageNumber: 2,
        format: pdf.PdfPageFormat.a4.landscape,
        labels: const ['MIXED_LANDSCAPE_PAGE_2'],
      ));
    await writePdf('mixed-portrait-landscape', mixed);

    final numbered = pw.Document(compress: true);
    for (var page = 1; page <= 20; page++) {
      numbered.addPage(_referencePage(
        pageNumber: page,
        format: page % 5 == 0
            ? pdf.PdfPageFormat.a4.landscape
            : pdf.PdfPageFormat.a4,
        labels: ['NUMBERED_PAGE_${page.toString().padLeft(2, '0')}'],
      ));
    }
    await writePdf('numbered-20-pages', numbered);

    final hundred = pw.Document(compress: true);
    for (var page = 1; page <= 100; page++) {
      hundred.addPage(_referencePage(
        pageNumber: page,
        format: pdf.PdfPageFormat.a4,
        labels: ['IMAGE_WATERMARK_100_PAGE_${page.toString().padLeft(3, '0')}'],
      ));
    }
    await writePdf('image-watermark-100-pages', hundred);

    final rotatedBase = pw.Document(compress: true);
    for (var page = 1; page <= 4; page++) {
      rotatedBase.addPage(_referencePage(
        pageNumber: page,
        format: pdf.PdfPageFormat.a4,
        labels: [
          'ROTATION_${(page - 1) * 90}',
          'REFERENCE_TOP',
          'REFERENCE_LEFT',
          'REFERENCE_RIGHT',
          'REFERENCE_BOTTOM',
        ],
      ));
    }
    final rotatedSource = await writePdf('rotated-source', rotatedBase);
    final rotatedFile = File('${root.path}/rotated-0-90-180-270.pdf');
    await _writeRotatedCopy(rotatedSource, rotatedFile);
    rotatedSource.deleteSync();
    files.remove('rotated-source.pdf');
    files['rotated-0-90-180-270.pdf'] = rotatedFile;

    final marked = pw.Document(compress: true)
      ..addPage(pw.Page(
        pageFormat: pdf.PdfPageFormat.a4,
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('ANNOTATION_FORM_FIXTURE'),
            pw.UrlLink(
              destination: 'https://fileflow.invalid/fixture',
              child: pw.Text('SYNTHETIC_LINK_ANNOTATION'),
            ),
            pw.SizedBox(height: 12),
            pw.Annotation(
              builder: pw.AnnotationTextField(
                name: 'fileflow_fixture_field',
                value: 'FORM_VALUE',
                alternateName: 'Synthetic acceptance form field',
              ),
              child: pw.Container(
                width: 220,
                height: 36,
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: pdf.PdfColors.black),
                ),
                alignment: pw.Alignment.centerLeft,
                padding: const pw.EdgeInsets.all(4),
                child: pw.Text('FORM_VALUE'),
              ),
            ),
          ],
        ),
      ));
    await writePdf('annotations-and-form', marked);

    final opaquePng = _makePng(alpha: 255);
    final transparentPng = _makePng(alpha: 0);
    final semiTransparentPng = _makePng(alpha: 128);
    await writeBytes('opaque.png', opaquePng);
    await writeBytes('transparent.png', transparentPng);
    await writeBytes('semi-transparent.png', semiTransparentPng);
    await writeBytes('asymmetric-top-left-right.png',
        img.encodePng(_makeAsymmetricReferenceImage()));

    final jpegNormal = _makeJpeg(1);
    await writeBytes('normal.jpeg', jpegNormal);
    for (var orientation = 1; orientation <= 8; orientation++) {
      await writeBytes(
          'exif-orientation-$orientation.jpeg', _makeJpeg(orientation));
    }
    await writeBytes('malformed-image.png', const [
      0x89,
      0x50,
      0x4e,
      0x47,
      0x0d,
      0x0a,
      0x1a,
      0x0a,
      0x00,
    ]);
    if (includeOversizedImage) {
      final oversized = <int>[...opaquePng];
      oversized.addAll(List<int>.filled(12 * 1024 * 1024 + 1, 0));
      await writeBytes('oversized.png', oversized);
    }

    await writeBytes('malformed.pdf', const [
      0x25,
      0x50,
      0x44,
      0x46,
      0x2d,
      0x31,
      0x2e,
      0x37,
      0x0a,
      0x6e,
      0x6f,
      0x74,
      0x2d,
      0x61,
      0x2d,
      0x70,
      0x64,
      0x66,
    ]);
    final protected = File('${root.path}/password-protected.pdf');
    final protectedSink = await FileSink.open(protected);
    try {
      await Pdf().resave(
        PdfFile(singleFile),
        protectedSink,
        save: const PdfSave.full(
          encryption: PdfEncryption.password(
            ownerPassword: 'fileflow-fixture-owner',
            userPassword: 'fileflow-fixture-user',
          ),
        ),
      );
    } finally {
      await protectedSink.close();
    }
    files['password-protected.pdf'] = protected;

    final manifestFiles = <String, Object?>{};
    for (final entry in files.entries) {
      final bytes = await entry.value.readAsBytes();
      final imageInfo = _imageDimensions(entry.key, bytes);
      manifestFiles[entry.key] = {
        'bytes': bytes.length,
        'sha256': sha256.convert(bytes).toString(),
        if (imageInfo != null) ...imageInfo,
        if (entry.key.endsWith('.pdf'))
          'pages': switch (entry.key) {
            'numbered-20-pages.pdf' => 20,
            'image-watermark-100-pages.pdf' => 100,
            'rotated-0-90-180-270.pdf' => 4,
            'mixed-portrait-landscape.pdf' => 2,
            'single-a4.pdf' => 1,
            'annotations-and-form.pdf' => 1,
            'password-protected.pdf' => 1,
            _ => 0,
          },
        if (entry.key == 'rotated-0-90-180-270.pdf')
          'rotationsDegrees': [0, 90, 180, 270],
        if (entry.key.startsWith('exif-orientation-'))
          'exifOrientation':
              int.parse(entry.key.split('-').last.split('.').first),
      };
    }
    final manifest = <String, Object?>{
      'schemaVersion': 1,
      'generator': 'Phase6D42FixtureCorpus',
      'sensitiveContent': false,
      'fixtures': manifestFiles,
    };
    await File('${root.path}/manifest.json').writeAsString(
      const JsonEncoder.withIndent('  ').convert(manifest),
      flush: true,
    );
    return Phase6D42FixtureCorpus._(root, files, manifest);
  }

  static pw.Page _referencePage({
    required int pageNumber,
    required pdf.PdfPageFormat format,
    required List<String> labels,
  }) =>
      pw.Page(
        pageFormat: format,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => pw.Stack(
          children: [
            pw.Positioned(
              left: 0,
              top: 0,
              child: pw.Text('TOP_LEFT - ${labels.first}',
                  style: const pw.TextStyle(fontSize: 14)),
            ),
            pw.Center(
              child: pw.Column(
                mainAxisSize: pw.MainAxisSize.min,
                children: [
                  pw.Text('FILEFLOW FIXTURE PAGE $pageNumber'),
                  for (final label in labels) pw.Text(label),
                  pw.Text(
                      'SELECTABLE_TEXT_PAGE_${pageNumber.toString().padLeft(2, '0')}'),
                ],
              ),
            ),
            pw.Positioned(
              left: 0,
              bottom: 0,
              child: pw.Text('BOTTOM_LEFT - REFERENCE'),
            ),
            pw.Positioned(
              right: 0,
              bottom: 0,
              child: pw.Text('BOTTOM_RIGHT - REFERENCE'),
            ),
          ],
        ),
      );

  static Uint8List _makePng({required int alpha}) {
    final image = img.Image(width: 48, height: 32, numChannels: 4);
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        final isBorder =
            x < 3 || y < 3 || x >= image.width - 3 || y >= image.height - 3;
        image.setPixelRgba(
          x,
          y,
          isBorder ? 20 : 220,
          isBorder ? 30 : 40,
          isBorder ? 220 : 60,
          alpha,
        );
      }
    }
    return Uint8List.fromList(img.encodePng(image));
  }

  static img.Image _makeAsymmetricReferenceImage() {
    final image = img.Image(width: 180, height: 120, numChannels: 4);
    img.fill(image, color: img.ColorRgba8(245, 245, 245, 255));
    img.fillRect(image,
        x1: 0, y1: 0, x2: 179, y2: 19, color: img.ColorRgba8(220, 40, 40, 255));
    img.fillRect(image,
        x1: 0,
        y1: 20,
        x2: 29,
        y2: 119,
        color: img.ColorRgba8(30, 80, 220, 255));
    img.fillRect(image,
        x1: 150,
        y1: 20,
        x2: 179,
        y2: 119,
        color: img.ColorRgba8(30, 180, 70, 255));
    img.drawString(image, 'TOP', font: img.arial14, x: 70, y: 2);
    img.drawString(image, 'LEFT',
        font: img.arial14, x: 0, y: 55, color: img.ColorRgb8(255, 255, 255));
    img.drawString(image, 'RIGHT',
        font: img.arial14, x: 145, y: 55, color: img.ColorRgb8(255, 255, 255));
    return image;
  }

  static Uint8List _makeJpeg(int orientation) {
    final image = _makeAsymmetricReferenceImage();
    image.exif.imageIfd.orientation = orientation;
    return Uint8List.fromList(img.encodeJpg(image, quality: 90));
  }

  static Map<String, Object?>? _imageDimensions(String name, List<int> bytes) {
    if (!name.endsWith('.png') && !name.endsWith('.jpeg')) return null;
    if (name == 'malformed-image.png') return null;
    final decoded = img.decodeImage(Uint8List.fromList(bytes));
    if (decoded == null) return null;
    return {
      'width': decoded.width,
      'height': decoded.height,
      if (name.endsWith('.jpeg'))
        'orientation': decoded.exif.imageIfd.orientation ?? 1,
    };
  }

  static Future<void> _writeRotatedCopy(File source, File target) async {
    final rotations = [
      PdfRotation.r0,
      PdfRotation.r90,
      PdfRotation.r180,
      PdfRotation.r270,
    ];
    var current = source;
    for (var index = 0; index < rotations.length; index++) {
      final isLast = index == rotations.length - 1;
      final output = isLast ? target : File('${target.path}.stage-$index');
      final sink = await FileSink.open(output);
      try {
        await Pdf().editOnce(PdfFile(current), sink).setRotation(
              rotations[index],
              pages: PdfPages.single(index),
            );
      } finally {
        await sink.close();
      }
      if (current.path != source.path) await current.delete();
      current = output;
    }
  }
}
