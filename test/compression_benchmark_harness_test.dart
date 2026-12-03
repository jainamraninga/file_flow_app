// Development-only benchmark runner. Supply FILEFLOW_BENCHMARK_MANIFEST and
// FILEFLOW_BENCHMARK_RESULTS when invoking this test. Fixtures/results should
// live outside the repository; no benchmark corpus is checked in.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:image/image.dart' as image;
import 'package:fileflow/features/processing/models/pdf_optimization_config.dart';
import 'package:fileflow/features/processing/models/processing_models.dart';
import 'package:fileflow/features/processing/services/output_file_service.dart';
import 'package:fileflow/features/processing/services/pdf_optimization_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart' as pdfrx;

class _BenchmarkOutputs extends OutputFileService {
  _BenchmarkOutputs(this.root);
  final Directory root;
  var _sequence = 0;

  @override
  Future<File> createOutput(String name, String extension) async {
    final file = File('${root.path}/${_sequence++}-$name.$extension');
    if (await file.exists()) await file.delete();
    return file;
  }
}

Future<List<Map<String, Object?>>> _renderPdfiumSamples(
  File input,
  File output,
  String fixtureId,
  Directory renderRoot,
) async {
  final before = await pdfrx.PdfDocument.openFile(input.path);
  final after = await pdfrx.PdfDocument.openFile(output.path);
  try {
    final pageCount = before.pages.length;
    final indices = <int>{0, pageCount ~/ 2, pageCount - 1}.toList()..sort();
    final comparisons = <Map<String, Object?>>[];
    for (final index in indices) {
      final left = await before.pages[index].render(fullWidth: 480);
      final right = await after.pages[index].render(fullWidth: 480);
      if (left == null || right == null) {
        left?.dispose();
        right?.dispose();
        comparisons.add({'page': index + 1, 'rendered': false});
        continue;
      }
      try {
        final leftImage = image.Image.fromBytes(
            width: left.width,
            height: left.height,
            bytes: left.pixels.buffer,
            numChannels: 4,
            order: image.ChannelOrder.bgra);
        final rightImage = image.Image.fromBytes(
            width: right.width,
            height: right.height,
            bytes: right.pixels.buffer,
            numChannels: 4,
            order: image.ChannelOrder.bgra);
        final stem = '${fixtureId}_page_${index + 1}';
        final inputPng = File('${renderRoot.path}/${stem}_input.png');
        final outputPng = File('${renderRoot.path}/${stem}_output.png');
        await inputPng.writeAsBytes(image.encodePng(leftImage));
        await outputPng.writeAsBytes(image.encodePng(rightImage));
        double? mae;
        if (left.width == right.width && left.height == right.height) {
          var total = 0;
          final leftPixels = left.pixels;
          final rightPixels = right.pixels;
          for (var offset = 0; offset < leftPixels.length; offset += 4) {
            total += (leftPixels[offset] - rightPixels[offset]).abs();
            total += (leftPixels[offset + 1] - rightPixels[offset + 1]).abs();
            total += (leftPixels[offset + 2] - rightPixels[offset + 2]).abs();
          }
          mae = total / (left.width * left.height * 3);
        }
        comparisons.add({
          'page': index + 1,
          'rendered': true,
          'width': left.width,
          'height': left.height,
          'mean_absolute_rgb_delta_0_255': mae,
          'input_png': inputPng.path,
          'output_png': outputPng.path,
        });
      } finally {
        left.dispose();
        right.dispose();
      }
    }
    return comparisons;
  } finally {
    await before.dispose();
    await after.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('runs configured compression benchmark matrix', () async {
    final manifestPath = Platform.environment['FILEFLOW_BENCHMARK_MANIFEST'];
    final resultPath = Platform.environment['FILEFLOW_BENCHMARK_RESULTS'];
    if (manifestPath == null || resultPath == null) {
      // Ordinary automated tests must not require a local benchmark corpus.
      return;
    }

    final manifest = jsonDecode(await File(manifestPath).readAsString())
        as Map<String, dynamic>;
    final fixtures = manifest['fixtures'] as List<dynamic>;
    if (fixtures.isEmpty) throw StateError('Benchmark fixture list is empty.');
    final outputRoot = await Directory.systemTemp.createTemp('fileflow-bench-');
    const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
    final binaryMessenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    binaryMessenger.setMockMethodCallHandler(
        pathProvider, (call) async => outputRoot.path);
    final renderRoot = Directory('$resultPath.renders');
    await renderRoot.create(recursive: true);
    await pdfrx.pdfrxFlutterInitialize();
    final service =
        PdfOptimizationService(outputFiles: _BenchmarkOutputs(outputRoot));
    final rows = <Map<String, Object?>>[];
    try {
      for (final rawFixture in fixtures) {
        final fixture = rawFixture as Map<String, dynamic>;
        final inputFile = File(fixture['path'] as String);
        if (!await inputFile.exists()) {
          throw StateError('Missing fixture: ${inputFile.path}');
        }
        final input = DocumentInput(
          path: inputFile.path,
          name: inputFile.uri.pathSegments.last,
          size: await inputFile.length(),
        );
        final before = await service.analyze(input);
        final repeatCount = fixture['repeats'] as int? ?? 1;
        final presetNames = fixture['presets'] as List<dynamic>? ??
            PdfCompressionPreset.values.map((preset) => preset.name).toList();
        for (final presetName in presetNames.cast<String>()) {
          final preset = PdfCompressionPreset.values
              .firstWhere((candidate) => candidate.name == presetName);
          for (var repeat = 1; repeat <= repeatCount; repeat++) {
            final initialRss = ProcessInfo.currentRss;
            var sampledRss = initialRss;
            var peakRss = initialRss;
            final sampler =
                Timer.periodic(const Duration(milliseconds: 20), (_) {
              sampledRss = ProcessInfo.currentRss;
              if (sampledRss > peakRss) peakRss = sampledRss;
            });
            final timings = <String, int>{};
            ProcessingResult? result;
            String? error;
            final clock = Stopwatch()..start();
            final cancellation = CancellationToken();
            try {
              result = await service
                  .compress(
                input,
                preset: preset,
                cancellation: cancellation,
                onTiming: (stage, elapsed) =>
                    timings[stage] = elapsed.inMicroseconds,
              )
                  .timeout(
                Duration(seconds: fixture['timeout_seconds'] as int? ?? 900),
                onTimeout: () {
                  cancellation.cancel();
                  throw TimeoutException(
                      'Compression exceeded its fixture timeout.');
                },
              );
            } catch (exception) {
              error = '$exception';
            } finally {
              clock.stop();
              sampler.cancel();
            }
            if (result == null) {
              rows.add({
                'fixture_id': fixture['id'],
                'content_type': fixture['content_type'],
                'repeat': repeat,
                'preset': preset.name,
                'input_bytes': input.size,
                'output_bytes': null,
                'reduction_percent': null,
                'duration_ms': clock.elapsedMilliseconds,
                'stage_duration_us': timings,
                'sampled_process_rss_before_bytes': initialRss,
                'sampled_process_rss_peak_bytes': peakRss,
                'page_count_before': before.info.pageCount,
                'page_count_after': null,
                'dimensions_rotation_preserved': null,
                'selectable_text_preserved': null,
                'output_valid': false,
                'error': error,
              });
              continue;
            }
            final outputFile = File(result.outputPath);
            final output = await service.analyze(DocumentInput(
              path: outputFile.path,
              name: outputFile.uri.pathSegments.last,
              size: await outputFile.length(),
            ));
            final dimensionsMatch =
                before.pages.length == output.pages.length &&
                    List.generate(before.pages.length, (index) {
                      final a = before.pages[index];
                      final b = output.pages[index];
                      return (a.width - b.width).abs() <= .1 &&
                          (a.height - b.height).abs() <= .1 &&
                          a.rotation == b.rotation;
                    }).every((matches) => matches);
            final textPreserved = before.pageText.length ==
                    output.pageText.length &&
                List.generate(
                        before.pageText.length,
                        (index) =>
                            before.pageText[index] == output.pageText[index])
                    .every((matches) => matches);
            final renderComparisons = repeat == 1
                ? await _renderPdfiumSamples(
                    inputFile,
                    outputFile,
                    fixture['id'] as String,
                    renderRoot,
                  )
                : const <Map<String, Object?>>[];
            rows.add({
              'fixture_id': fixture['id'],
              'content_type': fixture['content_type'],
              'repeat': repeat,
              'preset': preset.name,
              'input_bytes': input.size,
              'output_bytes': result.outputBytes,
              'reduction_percent': input.size == 0
                  ? null
                  : (input.size - result.outputBytes) * 100 / input.size,
              'duration_ms': result.duration.inMilliseconds,
              'stage_duration_us': timings,
              'sampled_process_rss_before_bytes': initialRss,
              'sampled_process_rss_peak_bytes': peakRss,
              'page_count_before': before.info.pageCount,
              'page_count_after': output.info.pageCount,
              'dimensions_rotation_preserved': dimensionsMatch,
              'selectable_text_preserved': textPreserved,
              'annotations_before': before.annotations,
              'annotations_after': output.annotations,
              'form_fields_before': before.formFields,
              'form_fields_after': output.formFields,
              'pdfium_render_comparisons': renderComparisons,
              'output_valid': error == null,
              'error': null,
            });
            expect(output.info.pageCount, before.info.pageCount,
                reason: 'page count changed for ${fixture['id']}');
            expect(dimensionsMatch, isTrue,
                reason: 'page geometry changed for ${fixture['id']}');
            expect(textPreserved, isTrue,
                reason: 'text changed for ${fixture['id']}');
          }
        }
      }
      final output = File(resultPath);
      await output.parent.create(recursive: true);
      await output.writeAsString(const JsonEncoder.withIndent('  ').convert({
        'generated_at_utc': DateTime.now().toUtc().toIso8601String(),
        'host': Platform.operatingSystem,
        'manifest': manifestPath,
        'sampling_interval_ms': 20,
        'memory_note':
            'Process RSS samples are periodic and may miss short-lived peaks.',
        'visual_note':
            'PDFium first/middle/last page samples are saved under ${renderRoot.path}. Pixel MAE is descriptive because lossy presets legitimately alter raster pixels.',
        'records': rows,
      }));
      expect(rows, isNotEmpty);
    } finally {
      await service.dispose();
      binaryMessenger.setMockMethodCallHandler(pathProvider, null);
      await outputRoot.delete(recursive: true);
    }
  }, timeout: const Timeout(Duration(hours: 2)));
}
