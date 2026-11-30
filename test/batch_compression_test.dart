import 'package:fileflow/features/processing/models/batch_compression.dart';
import 'package:fileflow/features/processing/models/pdf_optimization_config.dart';
import 'package:fileflow/features/processing/models/processing_models.dart';
import 'package:flutter_test/flutter_test.dart';

ProcessingResult _result(DocumentInput input, int sequence) => ProcessingResult(
      operationId: 'batch-$sequence',
      toolName: 'Compress PDF',
      inputNames: [input.name],
      outputPath: '/tmp/${input.name}.compressed.pdf',
      outputName: '${input.name}.compressed.pdf',
      inputBytes: input.size,
      outputBytes: input.size - 1,
      duration: const Duration(milliseconds: 2),
      pageCount: 1,
      createdAt: DateTime(2026),
    );

void main() {
  const preset = PdfCompressionPreset.lossless;
  final files = [
    const DocumentInput(path: '/a.pdf', name: 'a.pdf', size: 10),
    const DocumentInput(path: '/b.pdf', name: 'b.pdf', size: 20),
    const DocumentInput(path: '/c.pdf', name: 'c.pdf', size: 30),
  ];

  test('processes sequentially and retains partial success for failed retry',
      () async {
    var active = 0;
    var maximumActive = 0;
    var bFails = true;
    var resultId = 0;
    final runner =
        BatchCompressionRunner((input, _, {required cancellation}) async {
      active++;
      if (active > maximumActive) maximumActive = active;
      await Future<void>.delayed(Duration.zero);
      active--;
      if (input.name == 'b.pdf' && bFails) throw StateError('fixture failure');
      return _result(input, ++resultId);
    });
    final initial =
        files.map((input) => BatchCompressionEntry(input: input)).toList();
    final first = await runner.run(
        entries: initial, preset: preset, cancellation: CancellationToken());
    expect(maximumActive, 1);
    expect(first.map((item) => item.status), [
      BatchCompressionStatus.completed,
      BatchCompressionStatus.failed,
      BatchCompressionStatus.completed,
    ]);

    bFails = false;
    final retry = await runner.run(
        entries: first, preset: preset, cancellation: CancellationToken());
    expect(retry.map((item) => item.status),
        everyElement(BatchCompressionStatus.completed));
    expect(retry.first.result!.operationId, first.first.result!.operationId);
    expect(retry.last.result!.operationId, first.last.result!.operationId);
    expect(retry[1].result!.operationId, isNot(first[1].result?.operationId));
  });

  test('cancellation stops new work and leaves pending items resumable',
      () async {
    final cancellation = CancellationToken();
    final calls = <String>[];
    final runner =
        BatchCompressionRunner((input, _, {required cancellation}) async {
      calls.add(input.name);
      cancellation.cancel();
      return _result(input, 1);
    });
    final entries =
        files.map((input) => BatchCompressionEntry(input: input)).toList();
    final stopped = await runner.run(
        entries: entries, preset: preset, cancellation: cancellation);
    expect(calls, ['a.pdf']);
    expect(stopped.map((item) => item.status), [
      BatchCompressionStatus.completed,
      BatchCompressionStatus.cancelled,
      BatchCompressionStatus.cancelled,
    ]);

    final resumedCalls = <String>[];
    final resume =
        BatchCompressionRunner((input, _, {required cancellation}) async {
      resumedCalls.add(input.name);
      return _result(input, 2);
    });
    final resumed = await resume.run(
        entries: stopped, preset: preset, cancellation: CancellationToken());
    expect(resumedCalls, ['b.pdf', 'c.pdf']);
    expect(
        resumed
            .every((item) => item.status == BatchCompressionStatus.completed),
        isTrue);
  });
}
