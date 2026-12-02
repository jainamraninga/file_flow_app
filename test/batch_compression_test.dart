import 'dart:async';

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

  test('cancellation before the first document starts no work', () async {
    final cancellation = CancellationToken()..cancel();
    var calls = 0;
    final runner =
        BatchCompressionRunner((input, _, {required cancellation}) async {
      calls++;
      return _result(input, calls);
    });

    final result = await runner.run(
      entries:
          files.map((input) => BatchCompressionEntry(input: input)).toList(),
      preset: preset,
      cancellation: cancellation,
    );

    expect(calls, 0);
    expect(result.map((entry) => entry.status),
        everyElement(BatchCompressionStatus.cancelled));
  });

  test('active processor barrier records cancellation after native return',
      () async {
    final started = Completer<void>();
    final release = Completer<void>();
    final cancellation = CancellationToken();
    final calls = <String>[];
    final runner =
        BatchCompressionRunner((input, _, {required cancellation}) async {
      calls.add(input.name);
      started.complete();
      await release.future;
      // This models a native call that returns after cancellation was
      // requested. The runner must not publish its result as completed.
      cancellation.throwIfCancelled();
      return _result(input, 1);
    });

    final run = runner.run(
      entries:
          files.map((input) => BatchCompressionEntry(input: input)).toList(),
      preset: preset,
      cancellation: cancellation,
    );
    await started.future;
    cancellation.cancel();
    release.complete();
    final result = await run;

    expect(calls, ['a.pdf']);
    expect(result.map((entry) => entry.status), [
      BatchCompressionStatus.cancelled,
      BatchCompressionStatus.cancelled,
      BatchCompressionStatus.cancelled,
    ]);
  });

  test('cancellation between documents preserves completed result', () async {
    final cancellation = CancellationToken();
    final calls = <String>[];
    final runner =
        BatchCompressionRunner((input, _, {required cancellation}) async {
      calls.add(input.name);
      if (input.name == 'b.pdf') cancellation.cancel();
      return _result(input, calls.length);
    });

    final result = await runner.run(
      entries:
          files.map((input) => BatchCompressionEntry(input: input)).toList(),
      preset: preset,
      cancellation: cancellation,
    );

    expect(calls, ['a.pdf', 'b.pdf']);
    expect(result[0].status, BatchCompressionStatus.completed);
    expect(result[0].result!.operationId, 'batch-1');
    expect(result[1].status, BatchCompressionStatus.completed);
    expect(result[1].result!.operationId, 'batch-2');
    expect(result[2].status, BatchCompressionStatus.cancelled);
  });

  test('retry processes only failed entries and leaves successful outputs',
      () async {
    final calls = <String>[];
    final original = [
      BatchCompressionEntry(
        input: files[0],
        status: BatchCompressionStatus.completed,
        result: _result(files[0], 1),
      ),
      BatchCompressionEntry(
        input: files[1],
        status: BatchCompressionStatus.failed,
        error: 'temporary unavailable input',
      ),
      BatchCompressionEntry(
        input: files[2],
        status: BatchCompressionStatus.completed,
        result: _result(files[2], 3),
      ),
    ];
    final runner =
        BatchCompressionRunner((input, _, {required cancellation}) async {
      calls.add(input.name);
      return _result(input, 4);
    });

    final retried = await runner.run(
      entries: original,
      preset: preset,
      cancellation: CancellationToken(),
    );

    expect(calls, ['b.pdf']);
    expect(retried[0].result!.operationId, 'batch-1');
    expect(retried[2].result!.operationId, 'batch-3');
    expect(retried[1].status, BatchCompressionStatus.completed);
    expect(retried[1].result!.operationId, 'batch-4');
    expect(original[1].status, BatchCompressionStatus.failed);
  });

  test('repeated failed retries do not mutate prior successful state',
      () async {
    final completed = BatchCompressionEntry(
      input: files.first,
      status: BatchCompressionStatus.completed,
      result: _result(files.first, 1),
    );
    final failed = BatchCompressionEntry(
      input: files[1],
      status: BatchCompressionStatus.failed,
      error: 'still unavailable',
    );
    final runner = BatchCompressionRunner((input, _,
            {required cancellation}) async =>
        throw StateError('still unavailable'));

    var state = [completed, failed];
    for (var attempt = 0; attempt < 3; attempt++) {
      state = await runner.run(
        entries: state,
        preset: preset,
        cancellation: CancellationToken(),
      );
      expect(state.first.result!.operationId, 'batch-1');
      expect(state.first.status, BatchCompressionStatus.completed);
      expect(state.last.status, BatchCompressionStatus.failed);
    }
  });
}
