import 'dart:io';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../models/processing_models.dart';
import '../services/file_sharing_service.dart';
import '../services/output_file_service.dart';
import 'pdf_reader.dart';

class PdfResultScreen extends StatefulWidget {
  const PdfResultScreen({required this.result, super.key});
  final ProcessingResult result;
  @override
  State<PdfResultScreen> createState() => _PdfResultScreenState();
}

class _PdfResultScreenState extends State<PdfResultScreen> {
  late ProcessingResult result = widget.result;
  bool saving = false;
  String size(int bytes) => bytes < 1024
      ? '$bytes B'
      : bytes < 1024 * 1024
          ? '${(bytes / 1024).toStringAsFixed(1)} KB'
          : '${(bytes / 1048576).toStringAsFixed(1)} MB';

  Future<void> _share() async {
    try {
      await FileSharingService().share(File(result.outputPath));
    } catch (error) {
      if (mounted) _message(error.toString());
    }
  }

  Future<void> _save() async {
    setState(() => saving = true);
    try {
      final uri = await OutputFileService()
          .export(File(result.outputPath), mimeType: 'application/pdf');
      if (mounted && uri != null) _message('Saved to the selected location.');
    } catch (error) {
      if (mounted) _message('Could not save this PDF: $error');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _rename() async {
    final controller = TextEditingController(
        text: p.basenameWithoutExtension(result.outputName));
    final name = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Rename PDF'),
                content: TextField(
                    controller: controller,
                    autofocus: true,
                    decoration: const InputDecoration(suffixText: '.pdf')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () =>
                          Navigator.pop(context, controller.text.trim()),
                      child: const Text('Rename'))
                ]));
    if (name == null || name.trim().isEmpty) return;
    try {
      final file =
          await OutputFileService().rename(File(result.outputPath), name);
      setState(() => result = ProcessingResult(
          operationId: result.operationId,
          toolName: result.toolName,
          inputNames: result.inputNames,
          outputPath: file.path,
          outputName: p.basename(file.path),
          inputBytes: result.inputBytes,
          outputBytes: result.outputBytes,
          duration: result.duration,
          pageCount: result.pageCount,
          createdAt: result.createdAt,
          details: result.details));
      if (mounted) _message('PDF renamed.');
    } catch (error) {
      if (mounted) _message('Could not rename the PDF: $error');
    }
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: Text(result.toolName == 'Compress PDF'
                ? 'Compression result'
                : 'PDF created'),
            actions: [
              IconButton(
                  onPressed: _rename,
                  tooltip: 'Rename',
                  icon: const Icon(Icons.edit_outlined))
            ]),
        body: Column(children: [
          Padding(
              padding: const EdgeInsets.all(16),
              child: Card(
                  child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Icon(Icons.check_circle,
                                  color: Theme.of(context).colorScheme.primary),
                              const SizedBox(width: 10),
                              Text(
                                  result.toolName == 'Compress PDF'
                                      ? 'Optimization complete'
                                      : 'Conversion complete',
                                  style:
                                      Theme.of(context).textTheme.titleMedium)
                            ]),
                            const SizedBox(height: 12),
                            Text(result.outputName,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                            const SizedBox(height: 6),
                            if (result.toolName == 'Compress PDF') ...[
                              Text('Original: ${result.inputNames.first}'),
                              Text('Original size: ${size(result.inputBytes)}'),
                              if (result.details != null)
                                Text('Preset: ${result.details}'),
                              Text(
                                  'Optimized size: ${size(result.outputBytes)}'),
                              if (result.outputBytes < result.inputBytes)
                                Text(
                                    'Saved ${result.inputBytes - result.outputBytes} B '
                                    '(${((result.inputBytes - result.outputBytes) * 100 / result.inputBytes).toStringAsFixed(1)}%)'),
                              if (result.outputBytes >= result.inputBytes)
                                const Text(
                                    'No size reduction was achieved; the original data was retained.'),
                            ],
                            Text(
                                '${result.pageCount} pages  •  ${size(result.outputBytes)}  •  ${(result.duration.inMilliseconds / 1000).toStringAsFixed(1)} sec'),
                          ])))),
          Expanded(
              child: PdfReader(
                  path: result.outputPath, pageCount: result.pageCount ?? 1)),
          SafeArea(
              top: false,
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: Row(children: [
                    Expanded(
                        child: OutlinedButton.icon(
                            onPressed: _share,
                            icon: const Icon(Icons.share_outlined),
                            label: const Text('Share'))),
                    const SizedBox(width: 12),
                    Expanded(
                        child: FilledButton.icon(
                            onPressed: saving ? null : _save,
                            icon: saving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2))
                                : const Icon(Icons.save_alt),
                            label: Text(saving ? 'Saving' : 'Save'))),
                  ]))),
        ]),
      );
}
