// Creates a deterministic, legally generated benchmark corpus outside Git.
// Usage: dart run tool/generate_phase4h_benchmark_corpus.dart /tmp/fileflow-4h
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as image;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

const _mb = 1024 * 1024;

Future<void> main(List<String> arguments) async {
  final root =
      Directory(arguments.isEmpty ? '/tmp/fileflow-phase4h' : arguments.first);
  await root.create(recursive: true);
  final fixtures = <Map<String, Object>>[];

  Future<void> save(String id, String type, pw.Document document,
      {required int repeats,
      List<String> presets = const [
        'lossless',
        'highQuality',
        'recommended',
        'extreme'
      ],
      int timeout = 900}) async {
    final file = File('${root.path}/$id.pdf');
    await file.writeAsBytes(await document.save());
    fixtures.add({
      'id': id,
      'content_type': type,
      'path': file.path,
      'repeats': repeats,
      'presets': presets,
      'timeout_seconds': timeout,
    });
    stdout.writeln('${file.path}\t${await file.length()} bytes');
  }

  // Repeating recognizable text creates selectable content while unique
  // deterministic tokens prevent the fixture from collapsing to a tiny file.
  final text = pw.Document(compress: false);
  for (var page = 0; page < 8; page++) {
    text.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('FileFlow deterministic text corpus — page ${page + 1}'),
          for (var row = 0; row < 900; row++)
            pw.Text('paragraph-$page-$row ${_token(page * 900 + row)}'),
        ],
      ),
    ));
  }
  await save('text_forms_1mb', 'text-heavy', text, repeats: 3);

  // One page of editable form fields and annotations.
  final forms = pw.Document();
  forms.addPage(pw.Page(
      build: (_) => pw.Column(children: [
            pw.Text('Form and annotation preservation fixture'),
            for (var i = 0; i < 32; i++)
              pw.Row(children: [
                pw.Text('Field ${i + 1}: '),
                pw.Expanded(
                    child: pw.TextField(
                        name: 'field_${i + 1}',
                        value: 'value-${_token(i)}',
                        width: 280,
                        height: 20)),
              ]),
            pw.Text('Selectable text remains in the page content.'),
          ])));
  await save('forms_annotations', 'forms-annotations', forms,
      repeats: 1, presets: const ['lossless', 'highQuality', 'recommended']);

  // Vector-heavy pages have a fixed seed and many individually encoded paths.
  final vectors = pw.Document(compress: false);
  for (var page = 0; page < 10; page++) {
    vectors.addPage(pw.Page(
      build: (_) => pw.Stack(children: [
        pw.CustomPaint(
          size: const PdfPoint(500, 700),
          painter: (canvas, size) {
            var seed = page + 41;
            double next() {
              seed = (seed * 1103515245 + 12345) & 0x7fffffff;
              return seed / 0x7fffffff;
            }

            for (var line = 0; line < 10000; line++) {
              final x = next() * 500;
              final y = next() * 700;
              canvas
                ..setColor(PdfColor(next(), next(), next()))
                ..drawLine(x, y, x + next() * 20, y + next() * 20)
                ..strokePath();
            }
          },
        ),
        pw.Positioned(
            left: 20,
            top: 20,
            child: pw.Text('VECTOR PAGE ${page + 1} SELECTABLE MARKER')),
      ]),
    ));
  }
  await save('vector_10mb', 'vector-heavy', vectors, repeats: 3, timeout: 1800);

  // Seeded JPEG photographs are fully synthetic and legally usable. Distinct
  // pages avoid deduplication and approximate large image-bearing PDFs.
  for (final spec in [
    (
      id: 'photo_1mb',
      content: 'photo-image-heavy',
      target: 1 * _mb,
      seed: 400,
      quality: 48
    ),
    (
      id: 'mixed_10mb',
      content: 'mixed-text-vector-photo',
      target: 10 * _mb,
      seed: 500,
      quality: 86
    ),
    (
      id: 'photo_25mb',
      content: 'photo-image-heavy',
      target: 25 * _mb,
      seed: 700,
      quality: 86
    ),
    (
      id: 'scanned_50mb',
      content: 'scanned-page-images',
      target: 50 * _mb,
      seed: 1700,
      quality: 78
    ),
    (
      id: 'already_compressed_100mb',
      content: 'already-compressed-jpeg',
      target: 100 * _mb,
      seed: 2700,
      quality: 92
    ),
  ]) {
    final doc = pw.Document();
    var bytes = 0;
    var page = 0;
    while (bytes < spec.target) {
      final encoded = _jpeg(spec.seed + page, spec.quality,
          scanned: spec.content == 'scanned-page-images');
      bytes += encoded.length;
      final marker = 'UNIQUE_${spec.id.toUpperCase()}_PAGE_${page + 1}';
      doc.addPage(pw.Page(
        pageFormat: page.isEven ? PdfPageFormat.a4 : PdfPageFormat.a5,
        build: (_) => pw.Stack(children: [
          pw.Center(
              child: pw.Image(pw.MemoryImage(encoded), fit: pw.BoxFit.contain)),
          pw.Positioned(
              left: 20,
              top: 16,
              child: pw.Text(marker, style: const pw.TextStyle(fontSize: 8))),
        ]),
      ));
      page++;
      if (page % 10 == 0 || bytes >= spec.target) {
        stdout.writeln(
            '${spec.id}: generated $page pages (${bytes ~/ _mb} MiB image data)');
      }
    }
    final allPresets = spec.id == 'photo_1mb' ||
        spec.id == 'mixed_10mb' ||
        spec.id == 'photo_25mb';
    final presets = allPresets
        ? const ['lossless', 'highQuality', 'recommended', 'extreme']
        : const ['recommended', 'extreme'];
    await save(spec.id, spec.content, doc,
        repeats: spec.id == 'photo_1mb' || spec.id == 'mixed_10mb' ? 3 : 1,
        presets: presets,
        timeout: 1800);
  }

  final manifest = File('${root.path}/manifest.json');
  await manifest.writeAsString(const JsonEncoder.withIndent('  ').convert({
    'seed': 20261203,
    'fixtures': fixtures,
  }));
  stdout.writeln('Manifest: ${manifest.path}');
}

String _token(int value) {
  final random = Random(value + 20261203);
  return List.generate(34, (_) => String.fromCharCode(65 + random.nextInt(26)))
      .join();
}

Uint8List _jpeg(int seed, int quality, {required bool scanned}) {
  const width = 1000;
  const height = 1400;
  final raster = image.Image(width: width, height: height);
  final random = Random(seed);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      if (scanned) {
        final paper = 238 + random.nextInt(18);
        final ink = (y % 113 < 4 && x % 91 < 65) ? random.nextInt(48) : paper;
        raster.setPixelRgb(x, y, ink, ink, ink);
      } else {
        raster.setPixelRgb(x, y, random.nextInt(256), random.nextInt(256),
            random.nextInt(256));
      }
    }
  }
  return image.encodeJpg(raster, quality: quality);
}
