// ignore_for_file: deprecated_member_use

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';

void main() => runApp(const Phase5aApp());

class Phase5aApp extends StatelessWidget {
  const Phase5aApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Phase 5A DOCX POC',
        theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
        home: const DocxPdfPocScreen(),
      );
}

class DocxPdfPocScreen extends StatefulWidget {
  const DocxPdfPocScreen({super.key});

  @override
  State<DocxPdfPocScreen> createState() => _DocxPdfPocScreenState();
}

class _DocxPdfPocScreenState extends State<DocxPdfPocScreen> {
  static const _channel =
      MethodChannel('com.jaranis.fileflow/phase5a_docx_pdf');
  String? _inputPath;
  Map<Object?, Object?>? _metrics;
  int? _pdfPages;
  String? _error;
  bool _busy = false;

  Future<void> _pickDocx() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['docx'],
    );
    if (picked.isEmpty || picked.first.path == null) return;
    setState(() {
      _inputPath = picked.first.path;
      _metrics = null;
      _pdfPages = null;
      _error = null;
    });
  }

  Future<void> _convert() async {
    final path = _inputPath;
    if (path == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final metrics = await _channel.invokeMapMethod<Object?, Object?>(
        'convert',
        {'inputPath': path},
      );
      if (metrics == null || metrics['outputPath'] is! String) {
        throw const FormatException('The native converter returned no output.');
      }
      final output = File(metrics['outputPath']! as String);
      final bytes = await output.openRead(0, 5).fold<List<int>>(
        <int>[],
        (all, chunk) => all..addAll(chunk),
      );
      if (!await output.exists() ||
          bytes.length != 5 ||
          String.fromCharCodes(bytes) != '%PDF-') {
        throw const FormatException('Output validation failed: no PDF header.');
      }
      if (mounted) setState(() => _metrics = metrics);
    } on PlatformException catch (error) {
      if (mounted) setState(() => _error = error.message ?? error.code);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clearOutput() async {
    final path = _metrics?['outputPath'];
    if (path is String) {
      await _channel.invokeMethod<bool>('deleteOutput', {'outputPath': path});
    }
    if (mounted) setState(() => _metrics = null);
  }

  @override
  Widget build(BuildContext context) {
    final input = _inputPath;
    final metrics = _metrics;
    final outputPath = metrics?['outputPath'];
    return Scaffold(
      appBar: AppBar(title: const Text('Phase 5A · DOCX → PDF')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Experimental Aspose.Words Android trial. Output may contain a trial watermark.',
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _pickDocx,
                    icon: const Icon(Icons.description_outlined),
                    label: Text(
                        input == null ? 'Select DOCX' : input.split('/').last),
                  ),
                  FilledButton.icon(
                    onPressed: input == null || _busy ? null : _convert,
                    icon: _busy
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.picture_as_pdf_outlined),
                    label: Text(_busy ? 'Converting…' : 'Convert offline'),
                  ),
                  if (_error != null)
                    Text(_error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                  if (metrics != null) ...[
                    Text('Time: ${metrics['elapsedMs']} ms'),
                    Text('Input SHA-256: ${metrics['inputSha256']}'),
                    Text('Output: ${metrics['outputBytes']} bytes'),
                    if (_pdfPages != null) Text('PDFium pages: $_pdfPages'),
                    Text('Output: $outputPath'),
                    TextButton.icon(
                      onPressed: _clearOutput,
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Delete temporary PDF'),
                    ),
                  ],
                ],
              ),
            ),
            if (outputPath is String)
              Expanded(
                child: PdfViewer.file(
                  outputPath,
                  params: PdfViewerParams(
                    onDocumentChanged: (document) {
                      if (mounted) {
                        setState(() => _pdfPages = document?.pages.length);
                      }
                    },
                  ),
                ),
              )
            else
              const Expanded(
                child: Center(
                    child: Text(
                        'Converted PDF will be checked with PDFium here.')),
              ),
          ],
        ),
      ),
    );
  }
}
