// Development-only app entry point for deterministic Android batch retry
// acceptance. Run with `flutter run --target=tool/phase4h_retry_app.dart`.
// The one-time injected failure is not reachable from the production app.
import 'package:fileflow/features/processing/models/pdf_optimization_config.dart';
import 'package:fileflow/features/processing/models/processing_models.dart';
import 'package:fileflow/features/processing/services/pdf_optimization_service.dart';
import 'package:fileflow/features/processing/ui/batch_pdf_compression_screen.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final service = PdfOptimizationService();
  var transientFailureIssued = false;
  Future<ProcessingResult> processor(
      DocumentInput input, PdfCompressionPreset preset,
      {required CancellationToken cancellation}) async {
    if (input.name == 'recoverable_retry.pdf' && !transientFailureIssued) {
      transientFailureIssued = true;
      throw const ProcessingFailure('Temporary test failure; retry is safe.');
    }
    return service.compress(input, preset: preset, cancellation: cancellation);
  }

  runApp(MaterialApp(
    theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
    home: BatchPdfCompressionScreen(processor: processor),
  ));
}
