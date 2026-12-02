import 'processing_models.dart';
import 'pdf_optimization_config.dart';

enum BatchCompressionStatus { queued, processing, completed, failed, cancelled }

class BatchCompressionEntry {
  const BatchCompressionEntry({
    required this.input,
    this.status = BatchCompressionStatus.queued,
    this.result,
    this.error,
  });

  final DocumentInput input;
  final BatchCompressionStatus status;
  final ProcessingResult? result;
  final String? error;

  BatchCompressionEntry copyWith({
    BatchCompressionStatus? status,
    ProcessingResult? result,
    String? error,
    bool clearError = false,
  }) =>
      BatchCompressionEntry(
        input: input,
        status: status ?? this.status,
        result: result ?? this.result,
        error: clearError ? null : (error ?? this.error),
      );
}

typedef BatchCompressionProcessor = Future<ProcessingResult> Function(
    DocumentInput input, PdfCompressionPreset preset,
    {required CancellationToken cancellation});

typedef BatchCompressionUpdate = void Function(
    List<BatchCompressionEntry> entries, int finished, int total);
typedef BatchCompressionTiming = void Function(
    int documentIndex, String stage, Duration elapsed);

/// Runs one document at a time and retains successful entries when another
/// document fails or the user cancels.
class BatchCompressionRunner {
  BatchCompressionRunner(this._compress);

  final BatchCompressionProcessor _compress;

  Future<List<BatchCompressionEntry>> run({
    required List<BatchCompressionEntry> entries,
    required PdfCompressionPreset preset,
    required CancellationToken cancellation,
    BatchCompressionUpdate? onUpdate,
    BatchCompressionTiming? onTiming,
  }) async {
    final states = List<BatchCompressionEntry>.of(entries);
    final candidates = <int>[
      for (var i = 0; i < states.length; i++)
        if (states[i].status == BatchCompressionStatus.queued ||
            states[i].status == BatchCompressionStatus.failed ||
            states[i].status == BatchCompressionStatus.cancelled)
          i,
    ];
    var finished = 0;
    final batchClock = Stopwatch()..start();
    for (final index in candidates) {
      if (cancellation.isCancelled) {
        states[index] = states[index].copyWith(
            status: BatchCompressionStatus.cancelled, clearError: true);
        finished++;
        onUpdate?.call(List.unmodifiable(states), finished, candidates.length);
        continue;
      }
      states[index] = states[index].copyWith(
          status: BatchCompressionStatus.processing, clearError: true);
      onUpdate?.call(List.unmodifiable(states), finished, candidates.length);
      onTiming?.call(index, 'queue_wait', batchClock.elapsed);
      final documentClock = Stopwatch()..start();
      try {
        final result = await _compress(states[index].input, preset,
            cancellation: cancellation);
        states[index] = states[index]
            .copyWith(status: BatchCompressionStatus.completed, result: result);
      } catch (error) {
        states[index] = states[index].copyWith(
            status: cancellation.isCancelled
                ? BatchCompressionStatus.cancelled
                : BatchCompressionStatus.failed,
            error: '$error');
      }
      onTiming?.call(index, 'document_total', documentClock.elapsed);
      finished++;
      onUpdate?.call(List.unmodifiable(states), finished, candidates.length);
    }
    return List.unmodifiable(states);
  }
}
