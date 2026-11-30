// This is a basic Flutter integration test.
//
// Since integration tests run in a full Flutter application, they can interact
// with the host side of a plugin implementation, unlike Dart unit tests.
//
// For more information about Flutter integration tests, please see
// https://flutter.dev/to/integration-testing

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:qpdf_flutter_poc/qpdf_flutter_poc.dart';

import 'dart:io';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('native bridge reports Android runtime', (
    WidgetTester tester,
  ) async {
    final QpdfFlutterPoc plugin = QpdfFlutterPoc();
    final String? version = await plugin.getPlatformVersion();
    // The version string depends on the host platform running the test, so
    // just assert that some non-empty string is returned.
    expect(version?.isNotEmpty, true);
  });

  testWidgets('qpdf revalidates image and form-bearing damaged PDFs', (
    tester,
  ) async {
    final root = Directory(
      '/data/user/0/com.jaranis.qpdf_flutter_poc_example/files/qpdf-test-fixtures',
    );
    expect(
      await root.exists(),
      isTrue,
      reason: 'Run run_emulator_tests.sh to stage local fixtures.',
    );
    final plugin = QpdfFlutterPoc();
    for (final name in [
      'damaged_xref_vector_font.pdf',
      'damaged_xref_image.pdf',
      'damaged_xref_forms_annotations.pdf',
    ]) {
      final source = File('${root.path}/$name');
      final original = await source.readAsBytes();
      final output = '${root.path}/$name.recovered.pdf';
      final result = await plugin.inspectAndRecover(
        inputPath: source.path,
        outputPath: output,
        jobId: 'repair-${DateTime.now().microsecondsSinceEpoch}',
      );
      expect(result.outputValid, isTrue, reason: '$name: ${result.diagnostic}');
      expect(result.status, 'recovered_with_warnings');
      // ignore: avoid_print
      print(
        'QPDF_CASE $name status=${result.status} diagnostic=${result.diagnostic}',
      );
      expect(
        await source.readAsBytes(),
        original,
        reason: 'Original must remain unchanged.',
      );
      final document = await PdfDocument.openFile(output);
      expect(document.pages, isNotEmpty);
      if (name.contains('vector_font')) {
        final text = await document.pages.first.loadText();
        expect(text?.fullText, contains('FILEFLOW SELECTABLE TEXT PAGE 001'));
      }
      await document.dispose();
      if (name.contains('forms')) {
        expect(result.annotationsPreserved, isTrue);
        expect(result.formsPreserved, isTrue);
      }
      await File(output).delete();
    }
  });

  testWidgets(
    'password errors are explicit and encrypted recovery stays encrypted',
    (tester) async {
      final root = Directory(
        '/data/user/0/com.jaranis.qpdf_flutter_poc_example/files/qpdf-test-fixtures',
      );
      final input = File('${root.path}/password_protected_upstream_qpdf.pdf');
      final plugin = QpdfFlutterPoc();
      for (final (password, expected) in [
        ('', 'password_required'),
        ('wrong', 'incorrect_password'),
      ]) {
        final output =
            '${root.path}/bad-password-${DateTime.now().microsecondsSinceEpoch}.pdf';
        final result = await plugin.inspectAndRecover(
          inputPath: input.path,
          outputPath: output,
          password: password,
          jobId: 'bad-pass-${DateTime.now().microsecondsSinceEpoch}',
        );
        expect(result.status, expected, reason: result.diagnostic);
        // ignore: avoid_print
        print(
          'QPDF_PASSWORD password=${password.isEmpty ? 'missing' : 'incorrect'} status=${result.status} diagnostic=${result.diagnostic}',
        );
        expect(result.outputValid, isFalse);
        expect(await File(output).exists(), isFalse);
      }
      final output = '${root.path}/encrypted-recovered.pdf';
      final result = await plugin.inspectAndRecover(
        inputPath: input.path,
        outputPath: output,
        password: '623',
        jobId: 'correct-password',
      );
      expect(result.outputValid, isTrue, reason: result.diagnostic);
      final reopened = await PdfDocument.openFile(
        output,
        passwordProvider: () async => '623',
        firstAttemptByEmptyPassword: false,
      );
      expect(reopened.pages, isNotEmpty);
      await reopened.dispose();
      await File(output).delete();
    },
  );

  testWidgets('malformed and large input fail without leaving temporary output', (
    tester,
  ) async {
    final root = Directory(
      '/data/user/0/com.jaranis.qpdf_flutter_poc_example/files/qpdf-test-fixtures',
    );
    final plugin = QpdfFlutterPoc();
    for (final name in ['invalid_random_bytes.pdf', 'malformed_large.pdf']) {
      final input = File('${root.path}/$name');
      final output = '${root.path}/$name.recovered.pdf';
      final result = await plugin.inspectAndRecover(
        inputPath: input.path,
        outputPath: output,
        jobId: 'malformed-${DateTime.now().microsecondsSinceEpoch}',
      );
      expect(result.outputValid, isFalse);
      expect(await File(output).exists(), isFalse);
      expect(
        root.listSync().whereType<File>().any(
          (file) => file.path.startsWith('$output.qpdf-part-'),
        ),
        isFalse,
      );
      // ignore: avoid_print
      print(
        'QPDF_MALFORMED $name status=${result.status} elapsedMs=${result.elapsedMs} diagnostic=${result.diagnostic}',
      );
    }
  });

  testWidgets(
    'cancellation cleans temporary output and repeated runs report memory',
    (tester) async {
      final root = Directory(
        '/data/user/0/com.jaranis.qpdf_flutter_poc_example/files/qpdf-test-fixtures',
      );
      final input = File('${root.path}/valid_medium_images_4_pages.pdf');
      final plugin = QpdfFlutterPoc();
      final cancelOutput = '${root.path}/cancelled.pdf';
      final cancelId = 'cancel-${DateTime.now().microsecondsSinceEpoch}';
      final pending = plugin.inspectAndRecover(
        inputPath: input.path,
        outputPath: cancelOutput,
        jobId: cancelId,
        testDelayMs: 250,
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(await plugin.cancel(cancelId), isTrue);
      final cancelled = await pending;
      expect(cancelled.status, 'cancelled');
      expect(cancelled.cleanupComplete, isTrue);
      expect(await File(cancelOutput).exists(), isFalse);
      expect(
        root.listSync().whereType<File>().any(
          (file) => file.path.startsWith('$cancelOutput.qpdf-part-'),
        ),
        isFalse,
      );

      final memory = <int>[];
      for (var i = 0; i < 5; i++) {
        final output = '${root.path}/repeat-$i.pdf';
        final result = await plugin.inspectAndRecover(
          inputPath: input.path,
          outputPath: output,
          jobId: 'repeat-$i-${DateTime.now().microsecondsSinceEpoch}',
        );
        expect(result.outputValid, isTrue, reason: result.diagnostic);
        expect(result.pssBeforeKb, greaterThan(0));
        expect(result.peakPssKb, greaterThanOrEqualTo(result.pssBeforeKb));
        memory.add(result.peakPssKb - result.pssBeforeKb);
        await File(output).delete();
      }
      // Values are deliberately reported rather than thresholded: emulator-wide PSS
      // includes Flutter, PDFium, allocator caches, and runtime noise.
      // ignore: avoid_print
      print('QPDF_REPEATED_PSS_DELTA_KB=${memory.join(',')}');
    },
  );

  testWidgets('existing output is never overwritten', (tester) async {
    final root = Directory(
      '/data/user/0/com.jaranis.qpdf_flutter_poc_example/files/qpdf-test-fixtures',
    );
    final input = File('${root.path}/valid_text.pdf');
    final output = File('${root.path}/preserve-existing.pdf');
    const sentinel = 'existing-output-must-survive';
    await output.writeAsString(sentinel);
    final result = await QpdfFlutterPoc().inspectAndRecover(
      inputPath: input.path,
      outputPath: output.path,
      jobId: 'no-overwrite',
    );
    expect(result.outputValid, isFalse);
    expect(await output.readAsString(), sentinel);
    await output.delete();
  });
}
