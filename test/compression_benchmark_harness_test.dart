// Development-only benchmark runner. Supply FILEFLOW_BENCHMARK_MANIFEST and
// FILEFLOW_BENCHMARK_RESULTS when invoking this test. Fixtures/results should
// live outside the repository; no benchmark corpus is checked in.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fileflow/features/processing/models/pdf_optimization_config.dart';
import 'package:fileflow/features/processing/models/processing_models.dart';
import 'package:fileflow/features/processing/services/output_file_service.dart';
import 'package:fileflow/features/processing/services/pdf_optimization_service.dart';
import 'package:flutter_test/flutter_test.dart';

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
        'records': rows,
      }));
      expect(rows, isNotEmpty);
    } finally {
      await service.dispose();
      await outputRoot.delete(recursive: true);
    }
  });
}
