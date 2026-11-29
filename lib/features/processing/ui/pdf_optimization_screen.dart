import 'package:file_picker/file_picker.dart';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../data/conversion_history_repository.dart';
import '../models/pdf_optimization_config.dart';
import '../models/processing_models.dart';
import '../services/pdf_optimization_service.dart';

class PdfOptimizationScreen extends StatefulWidget {
  const PdfOptimizationScreen({super.key});
  @override
  State<PdfOptimizationScreen> createState() => _PdfOptimizationScreenState();
}

class _PdfOptimizationScreenState extends State<PdfOptimizationScreen> {
  final _service = PdfOptimizationService();
  final _history = ConversionHistoryRepository();
  DocumentInput? _input;
  PdfAnalysis? _analysis;
  PdfCompressionPreset _preset = PdfCompressionPreset.recommended;
  bool _busy = false;
  String? _error;
  CancellationToken? _cancelToken;

  Future<void> _pick() async {
    final picked = await FilePicker.pickFiles(
        type: FileType.custom, allowedExtensions: const ['pdf']);
    if (picked.isEmpty || picked.first.path == null) return;
    final file = picked.first;
    final path = file.path!;
    final size = await File(path).length();
    setState(() {
      _input = DocumentInput(path: path, name: file.name, size: size);
      _analysis = null;
      _error = null;
    });
  }

  Future<void> _run(String operation) async {
    final input = _input;
    if (input == null) return;
    final cancellation = CancellationToken();
    setState(() {
      _busy = true;
      _error = null;
      _cancelToken = cancellation;
    });
    try {
      if (operation == 'Analyze PDF') {
        final result =
            await _service.analyze(input, cancellation: cancellation);
        if (mounted) setState(() => _analysis = result);
        return;
      }
      final ProcessingResult result = switch (operation) {
        'Compress PDF' => await _service.compress(input,
            preset: _preset, cancellation: cancellation),
        'Remove metadata' =>
          await _service.sanitize(input, cancellation: cancellation),
        'Flatten PDF' => await _service.flatten(input,
            forms: true, annotations: true, cancellation: cancellation),
        _ => throw StateError('Unsupported operation'),
      };
      await _history.add(result);
      if (mounted) context.push('/pdf-result', extra: result);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _cancelToken = null;
        });
      }
    }
  }

  @override
  void dispose() {
    _history.close();
    _service.dispose();
    super.dispose();
  }

  String _size(int bytes) => bytes < 1024 * 1024
      ? '${(bytes / 1024).toStringAsFixed(1)} KB'
      : '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('PDF Optimization')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          Card(
              child: ListTile(
                  leading: const Icon(Icons.picture_as_pdf_outlined),
                  title: Text(_input?.name ?? 'Choose a PDF'),
                  subtitle: Text(_input == null
                      ? 'Stored and processed on this device'
                      : _size(_input!.size)),
                  trailing: TextButton(
                      onPressed: _busy ? null : _pick,
                      child: const Text('Choose')))),
          const SizedBox(height: 16),
          Text('Compress PDF', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          DropdownButtonFormField<PdfCompressionPreset>(
              initialValue: _preset,
              decoration:
                  const InputDecoration(labelText: 'Compression preset'),
              items: [
                for (final preset in PdfCompressionPreset.values)
                  DropdownMenuItem(value: preset, child: Text(preset.label))
              ],
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _preset = value ?? _preset)),
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(_preset.description)),
          if (_preset == PdfCompressionPreset.extreme)
            const Card(
                child: ListTile(
                    leading: Icon(Icons.warning_amber),
                    title: Text(
                        'Image quality may be reduced. Text and vector content are not rasterized.'))),
          FilledButton.icon(
              onPressed:
                  _busy || _input == null ? null : () => _run('Compress PDF'),
              icon: const Icon(Icons.compress),
              label: const Text('Compress')),
          const SizedBox(height: 20),
          Text('Document tools',
              style: Theme.of(context).textTheme.titleMedium),
          OutlinedButton.icon(
              onPressed:
                  _busy || _input == null ? null : () => _run('Analyze PDF'),
              icon: const Icon(Icons.analytics_outlined),
              label: const Text('Analyze PDF')),
          OutlinedButton.icon(
              onPressed:
                  _busy || _input == null ? null : () => _run('Flatten PDF'),
              icon: const Icon(Icons.layers_outlined),
              label: const Text('Flatten forms and annotations')),
          OutlinedButton.icon(
              onPressed: _busy || _input == null
                  ? null
                  : () => _run('Remove metadata'),
              icon: const Icon(Icons.cleaning_services_outlined),
              label: const Text('Remove metadata')),
          const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                  'Flattening makes forms and annotations non-editable and rewriting can invalidate digital signatures. Metadata removal is not secure redaction and does not remove attachments or prior revisions.')),
          if (_busy)
            Padding(
                padding: const EdgeInsets.all(20),
                child: Column(children: [
                  const CircularProgressIndicator(),
                  TextButton.icon(
                      onPressed: () => _cancelToken?.cancel(),
                      icon: const Icon(Icons.cancel_outlined),
                      label: const Text('Cancel processing')),
                ])),
          if (_error != null)
            Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                    padding: const EdgeInsets.all(12), child: Text(_error!))),
          if (_analysis case final analysis?) ...[
            const SizedBox(height: 12),
            Text('Analysis', style: Theme.of(context).textTheme.titleMedium),
            _fact('PDF version', analysis.info.version),
            _fact('Pages', '${analysis.info.pageCount}'),
            _fact('Encrypted', analysis.info.encryption == null ? 'No' : 'Yes'),
            _fact('Images', '${analysis.imageCount}'),
            _fact('Annotations', '${analysis.annotations}'),
            _fact('Form fields', '${analysis.formFields}'),
            _fact('Digital signature indicators',
                '${analysis.signatures.length}'),
            for (var i = 0; i < analysis.pages.length; i++)
              _fact('Page ${i + 1}',
                  '${analysis.pages[i].width.toStringAsFixed(1)} × ${analysis.pages[i].height.toStringAsFixed(1)} pt'),
            if (analysis.info.metadata.title != null)
              _fact('Title', analysis.info.metadata.title!),
            if (analysis.info.metadata.author != null)
              _fact('Author', analysis.info.metadata.author!),
            if (analysis.info.metadata.subject != null)
              _fact('Subject', analysis.info.metadata.subject!),
            if (analysis.info.metadata.keywords != null)
              _fact('Keywords', analysis.info.metadata.keywords!),
            if (analysis.info.metadata.creator != null)
              _fact('Creator', analysis.info.metadata.creator!),
            if (analysis.info.metadata.producer != null)
              _fact('Producer', analysis.info.metadata.producer!),
            if (analysis.info.metadata.creationDate != null)
              _fact('Created', '${analysis.info.metadata.creationDate}'),
            if (analysis.info.metadata.modificationDate != null)
              _fact('Modified', '${analysis.info.metadata.modificationDate}'),
          ],
          const SizedBox(height: 30),
        ]),
      );

  Widget _fact(String label, String value) => ListTile(
      dense: true,
      title: Text(label),
      trailing: Text(value, textAlign: TextAlign.end));
}
