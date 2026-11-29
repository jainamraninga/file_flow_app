
import 'qpdf_flutter_poc_platform_interface.dart';
import 'package:flutter/services.dart';

class QpdfRepairResult {
  const QpdfRepairResult({
    required this.status,
    required this.diagnostic,
    required this.pageCount,
    required this.outputValid,
    required this.outputPath,
    required this.pageMetrics,
    required this.annotationsPreserved,
    required this.formsPreserved,
    required this.signaturePresent,
    required this.elapsedMs,
    required this.pssBeforeKb,
    required this.peakPssKb,
    required this.cleanupComplete,
  });

  final String status;
  final String diagnostic;
  final int? pageCount;
  final bool outputValid;
  final String? outputPath;
  final String pageMetrics;
  final bool annotationsPreserved;
  final bool formsPreserved;
  final bool signaturePresent;
  final int elapsedMs;
  final int pssBeforeKb;
  final int peakPssKb;
  final bool cleanupComplete;

  factory QpdfRepairResult.fromMap(Map<Object?, Object?> value) =>
      QpdfRepairResult(
        status: value['status'] as String? ?? 'error',
        diagnostic: value['diagnostic'] as String? ?? '',
        pageCount: value['pageCount'] as int?,
        outputValid: value['outputValid'] as bool? ?? false,
        outputPath: value['outputPath'] as String?,
        pageMetrics: value['pageMetrics'] as String? ?? '',
        annotationsPreserved: value['annotationsPreserved'] as bool? ?? false,
        formsPreserved: value['formsPreserved'] as bool? ?? false,
        signaturePresent: value['signaturePresent'] as bool? ?? false,
        elapsedMs: value['elapsedMs'] as int? ?? 0,
        pssBeforeKb: value['pssBeforeKb'] as int? ?? 0,
        peakPssKb: value['peakPssKb'] as int? ?? 0,
        cleanupComplete: value['cleanupComplete'] as bool? ?? true,
      );
}

class QpdfFlutterPoc {
  static const _channel = MethodChannel('fileflow/qpdf_poc');

  Future<String?> getPlatformVersion() {
    return QpdfFlutterPocPlatform.instance.getPlatformVersion();
  }

  Future<QpdfRepairResult> inspectAndRecover({
    required String inputPath,
    required String outputPath,
    String password = '',
    required String jobId,
    int testDelayMs = 0,
  }) async {
    final result = await _channel.invokeMapMethod<Object?, Object?>(
      'inspectAndRecover',
      {
        'inputPath': inputPath,
        'outputPath': outputPath,
        'password': password,
        'jobId': jobId,
        'testDelayMs': testDelayMs,
      },
    );
    if (result == null) throw PlatformException(code: 'empty_result');
    return QpdfRepairResult.fromMap(result);
  }

  Future<bool> cancel(String jobId) async =>
      await _channel.invokeMethod<bool>('cancel', {'jobId': jobId}) ?? false;
}
