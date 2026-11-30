import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:qpdf_flutter_poc/qpdf_flutter_poc.dart';

void main() => runApp(const QpdfPocApp());

class QpdfPocApp extends StatelessWidget {
  const QpdfPocApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'qpdf Android proof of concept',
    theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
    home: const QpdfPocHome(),
  );
}

class QpdfPocHome extends StatefulWidget {
  const QpdfPocHome({super.key});

  @override
  State<QpdfPocHome> createState() => _QpdfPocHomeState();
}

class _QpdfPocHomeState extends State<QpdfPocHome> {
  final _qpdf = QpdfFlutterPoc();
  final _password = TextEditingController();
  String _status = 'Choose a PDF stored locally on this device.';
  bool _busy = false;
  bool _cancelAfter10Ms = false;
  String? _jobId;

  Future<void> _run() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
    );
    final input = picked.isEmpty ? null : picked.first.path;
    if (input == null || !mounted) return;
    final output = '$input.qpdf-recovered.pdf';
    final jobId = DateTime.now().microsecondsSinceEpoch.toString();
    setState(() {
      _busy = true;
      _jobId = jobId;
      _status = 'Inspecting the source and writing a separate recovered copy…';
    });
    try {
      final cancellationTest = _cancelAfter10Ms;
      final pendingResult = _qpdf.inspectAndRecover(
        inputPath: input,
        outputPath: output,
        password: _password.text,
        jobId: jobId,
        testDelayMs: cancellationTest ? 250 : 0,
      );
      if (cancellationTest) {
        setState(() => _cancelAfter10Ms = false);
        unawaited(
          Future<void>.delayed(
            const Duration(milliseconds: 100),
            () => _qpdf.cancel(jobId),
          ),
        );
      }
      final result = await pendingResult;
      var viewerStatus = 'No output was written.';
      if (result.status == 'cancelled') {
        viewerStatus =
            'Cancelled safely; temporary output cleanup: ${result.cleanupComplete}.';
      }
      if (result.outputValid && result.outputPath != null) {
        final sourceText = <String>[];
        try {
          final sourceDocument = await PdfDocument.openFile(
            input,
            passwordProvider: () async => _password.text,
            firstAttemptByEmptyPassword: _password.text.isEmpty,
          );
          for (final page in sourceDocument.pages) {
            sourceText.add((await page.loadText())?.fullText ?? '');
          }
          await sourceDocument.dispose();
        } catch (_) {
          // Damaged or unsupported inputs may not open in PDFium before qpdf.
        }
        final document = await PdfDocument.openFile(
          result.outputPath!,
          passwordProvider: () async => _password.text,
          firstAttemptByEmptyPassword: _password.text.isEmpty,
        );
        final recoveredText = <String>[];
        for (final page in document.pages) {
          recoveredText.add((await page.loadText())?.fullText ?? '');
        }
        final hasSourceText = sourceText.any((text) => text.trim().isNotEmpty);
        final textPreserved =
            hasSourceText &&
            sourceText.every(
              (text) => text.isEmpty || recoveredText.contains(text),
            );
        viewerStatus = [
          'PDFium reopened ${document.pages.length} page(s).',
          'Selectable text preserved: ${hasSourceText ? textPreserved : 'not applicable (no source text)'}',
          'Annotations preserved: ${result.annotationsPreserved}',
          'Form fields preserved: ${result.formsPreserved}',
          if (result.signaturePresent)
            'Signature present: rewrite invalidates it',
          'First page: ${document.pages.first.width.toStringAsFixed(2)} × ${document.pages.first.height.toStringAsFixed(2)} pt',
        ].join('\n');
        await document.dispose();
      }
      if (!mounted) return;
      setState(() {
        _status = [
          'qpdf: ${result.status}',
          'Elapsed: ${result.elapsedMs} ms; app PSS before/peak: ${result.pssBeforeKb}/${result.peakPssKb} kB',
          'Input pages: ${result.pageCount ?? 'unknown'}',
          if (result.diagnostic.isNotEmpty) result.diagnostic,
          if (result.pageMetrics.isNotEmpty)
            'Page box/rotation: ${result.pageMetrics}',
          viewerStatus,
          if (result.outputValid && result.outputPath != null)
            'Copy: ${result.outputPath}',
        ].join('\n');
      });
    } catch (error) {
      if (mounted) setState(() => _status = 'Failed: $error');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _jobId = null;
        });
      }
    }
  }

  Future<void> _cancel() async {
    final id = _jobId;
    if (id != null) await _qpdf.cancel(id);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('qpdf Android POC')),
    body: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Offline structural validation and recovery trial'),
          const SizedBox(height: 16),
          TextField(
            controller: _password,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'PDF password (optional)',
            ),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _cancelAfter10Ms,
            onChanged: _busy
                ? null
                : (value) => setState(() => _cancelAfter10Ms = value ?? false),
            title: const Text('POC test: hold native 250 ms, cancel at 100 ms'),
            controlAffinity: ListTileControlAffinity.leading,
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _busy ? null : _run,
            child: const Text('Choose and inspect PDF'),
          ),
          if (_busy)
            TextButton(onPressed: _cancel, child: const Text('Cancel')),
          const SizedBox(height: 16),
          Expanded(
            child: SingleChildScrollView(child: SelectableText(_status)),
          ),
          const Text(
            'The source is opened read-only. Recovery writes to a new sibling file.',
            style: TextStyle(fontSize: 12),
          ),
        ],
      ),
    ),
  );
}
