import 'dart:io';

enum ProcessingStatus {
  idle,
  selecting,
  validating,
  processing,
  completed,
  failed,
  cancelled
}

class ProcessingOperation {
  const ProcessingOperation(
      {required this.id,
      required this.toolName,
      required this.inputs,
      required this.status,
      required this.startedAt,
      this.progress});
  final String id;
  final String toolName;
  final List<DocumentInput> inputs;
  final ProcessingStatus status;
  final DateTime startedAt;
  final ProcessingProgress? progress;
}

class DocumentInput {
  const DocumentInput(
      {required this.path, required this.name, required this.size});
  final String path;
  final String name;
  final int size;
  File get file => File(path);
}

class ProcessingProgress {
  const ProcessingProgress(this.completed, this.total, this.message);
  final int completed;
  final int total;
  final String message;
  double get fraction => total == 0 ? 0 : completed / total;
}

typedef ProcessingTimingCallback = void Function(
    String stage, Duration elapsed);

class ProcessingFailure implements Exception {
  const ProcessingFailure(this.message, [this.cause]);
  final String message;
  final Object? cause;
  @override
  String toString() => message;
}

class ProcessingResult {
  const ProcessingResult(
      {required this.operationId,
      required this.toolName,
      required this.inputNames,
      required this.outputPath,
      required this.outputName,
      required this.inputBytes,
      required this.outputBytes,
      required this.duration,
      required this.pageCount,
      required this.createdAt,
      this.details});
  final String operationId;
  final String toolName;
  final List<String> inputNames;
  final String outputPath;
  final String outputName;
  final int inputBytes;
  final int outputBytes;
  final Duration duration;
  final int? pageCount;
  final DateTime createdAt;
  final String? details;
}

class CancellationToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = [];
  bool get isCancelled => _cancelled;
  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final listener in List.of(_listeners)) {
      listener();
    }
    _listeners.clear();
  }

  void onCancel(void Function() listener) {
    if (_cancelled) {
      listener();
    } else {
      _listeners.add(listener);
    }
  }

  void throwIfCancelled() {
    if (_cancelled) throw const ProcessingFailure('Processing cancelled.');
  }
}

typedef ProcessingProgressCallback = void Function(ProcessingProgress progress);

abstract interface class DocumentProcessor<C> {
  String get toolName;
  Future<ProcessingResult> process({
    required List<DocumentInput> inputs,
    required C configuration,
    CancellationToken? cancellation,
    ProcessingProgressCallback? onProgress,
  });
}
