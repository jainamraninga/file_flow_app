import 'dart:io';

import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../data/conversion_history_repository.dart';
import '../models/batch_compression.dart';
import '../models/pdf_optimization_config.dart';
import '../models/processing_models.dart';
import '../services/output_file_service.dart';
import '../services/pdf_optimization_service.dart';

class BatchPdfCompressionScreen extends StatefulWidget {
  const BatchPdfCompressionScreen({super.key, this.processor});

  /// Optional processing seam for deterministic acceptance runs. The normal
  /// application always uses the existing offline optimization service.
  final BatchCompressionProcessor? processor;

  @override
  State<BatchPdfCompressionScreen> createState() =>
      _BatchPdfCompressionScreenState();
}

class _BatchPdfCompressionScreenState extends State<BatchPdfCompressionScreen> {
  final _service = PdfOptimizationService();
  final _history = ConversionHistoryRepository();
  final _outputs = OutputFileService();
  final _items = <BatchCompressionEntry>[];
  int _activeDocument = 0;
  late final _runner = BatchCompressionRunner(widget.processor ??
      (input, preset, {required cancellation}) => _service.compress(input,
          preset: preset,
          cancellation: cancellation,
          onTiming: (stage, elapsed) => debugPrint(
              'FileFlow batch timing document=$_activeDocument stage=$stage elapsed_ms=${elapsed.inMilliseconds}')));
  PdfCompressionPreset _preset = PdfCompressionPreset.recommended;
  CancellationToken? _cancellation;
  int _finished = 0;
  int _total = 0;
  bool _busy = false;
  String? _error;

  Future<void> _pick() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        dialogTitle: 'Choose PDFs to compress',
      );
      if (files.isEmpty) return;
      final known = _items.map((entry) => entry.input.path).toSet();
      final added = <BatchCompressionEntry>[];
      for (final picked in files) {
        final path = picked.path;
        if (path == null || known.contains(path)) continue;
        final file = File(path);
        if (!await file.exists()) continue;
        known.add(path);
        added.add(BatchCompressionEntry(
            input: DocumentInput(
                path: path, name: picked.name, size: await file.length())));
      }
      if (!mounted) return;
      setState(() {
        _items.addAll(added);
        _error =
            added.isEmpty ? 'No new available PDF files were selected.' : null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  Future<void> _run() async {
    if (_busy ||
        !_items.any((entry) =>
            entry.status == BatchCompressionStatus.queued ||
            entry.status == BatchCompressionStatus.failed ||
            entry.status == BatchCompressionStatus.cancelled)) {
      return;
    }
    final cancellation = CancellationToken();
    final batchClock = Stopwatch()..start();
    setState(() {
      _busy = true;
      _error = null;
      _cancellation = cancellation;
      _finished = 0;
      _total = _items
          .where((entry) =>
              entry.status == BatchCompressionStatus.queued ||
              entry.status == BatchCompressionStatus.failed ||
              entry.status == BatchCompressionStatus.cancelled)
          .length;
    });
    try {
      final existingResultIds = _items
          .map((entry) => entry.result?.operationId)
          .whereType<String>()
          .toSet();
      final results = await _runner.run(
        entries: _items,
        preset: _preset,
        cancellation: cancellation,
        onUpdate: (entries, finished, total) {
          final activeIndex = entries.indexWhere(
              (entry) => entry.status == BatchCompressionStatus.processing);
          if (activeIndex >= 0) _activeDocument = activeIndex + 1;
          if (mounted) {
            setState(() {
              _items
                ..clear()
                ..addAll(entries);
              _finished = finished;
              _total = total;
            });
          }
        },
        onTiming: (index, stage, elapsed) => debugPrint(
            'FileFlow batch timing document=${index + 1} stage=$stage elapsed_ms=${elapsed.inMilliseconds}'),
      );
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(results);
      });
      for (final entry in results) {
        if (entry.status == BatchCompressionStatus.completed &&
            entry.result != null &&
            !existingResultIds.contains(entry.result!.operationId)) {
          final historyClock = Stopwatch()..start();
          await _history.add(entry.result!);
          debugPrint(
              'FileFlow batch timing stage=history_persistence elapsed_ms=${historyClock.elapsedMilliseconds}');
        }
      }
      debugPrint(
          'FileFlow batch timing stage=total elapsed_ms=${batchClock.elapsedMilliseconds}');
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _cancellation = null;
        });
      }
    }
  }

  Future<void> _exportAll() async {
    final completed = _items
        .where((entry) =>
            entry.status == BatchCompressionStatus.completed &&
            entry.result != null)
        .toList();
    if (completed.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    var saved = 0;
    try {
      for (final entry in completed) {
        final file = File(entry.result!.outputPath);
        if (!await file.exists()) continue;
        final publicationClock = Stopwatch()..start();
        final uri = await _outputs.export(file, mimeType: 'application/pdf');
        debugPrint(
            'FileFlow batch timing stage=file_publication elapsed_ms=${publicationClock.elapsedMilliseconds}');
        if (uri == null) break;
        saved++;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Saved $saved of ${completed.length} PDFs.')));
      }
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _remove(int index) {
    if (_busy) return;
    setState(() => _items.removeAt(index));
  }

  @override
  void dispose() {
    _cancellation?.cancel();
    _history.close();
    _service.dispose();
    super.dispose();
  }

  int get _successes => _items
      .where((entry) => entry.status == BatchCompressionStatus.completed)
      .length;
  int get _failures => _items
      .where((entry) => entry.status == BatchCompressionStatus.failed)
      .length;
  bool get _hasWork => _items.any((entry) =>
      entry.status == BatchCompressionStatus.queued ||
      entry.status == BatchCompressionStatus.failed ||
      entry.status == BatchCompressionStatus.cancelled);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Batch PDF compression')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          Text(
              'Choose multiple PDFs. They are compressed one at a time and each result is saved as a new file.',
              style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy ? null : _pick,
            icon: const Icon(Icons.add_to_photos_outlined),
            label: const Text('Choose PDFs'),
          ),
          DropdownButtonFormField<PdfCompressionPreset>(
            initialValue: _preset,
            decoration:
                const InputDecoration(labelText: 'Shared compression preset'),
            items: [
              for (final preset in PdfCompressionPreset.values)
                DropdownMenuItem(value: preset, child: Text(preset.label)),
            ],
            onChanged: _busy
                ? null
                : (value) => setState(() => _preset = value ?? _preset),
          ),
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(_preset.description)),
          if (_busy) ...[
            LinearProgressIndicator(
                value: _total == 0 ? null : _finished / _total),
            const SizedBox(height: 8),
            Text('Processed $_finished of $_total selected PDFs'),
          ],
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _busy || !_hasWork ? null : _run,
                icon: const Icon(Icons.compress),
                label: Text(
                    _failures > 0 ? 'Retry failed' : 'Compress / resume all'),
              ),
            ),
            if (_busy)
              IconButton(
                  tooltip: 'Cancel batch',
                  onPressed: () => _cancellation?.cancel(),
                  icon: const Icon(Icons.cancel_outlined)),
          ]),
          if (_successes > 0)
            OutlinedButton.icon(
              onPressed: _busy ? null : _exportAll,
              icon: const Icon(Icons.save_alt),
              label: Text('Save all successful PDFs ($_successes)'),
            ),
          if (_items.isNotEmpty)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                  '${_items.length} selected · $_successes complete · $_failures failed'),
            ),
          for (var i = 0; i < _items.length; i++) _itemTile(_items[i], i),
          if (_error != null)
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_error!),
              ),
            ),
          const SizedBox(height: 24),
          const Text(
              'Compression uses FileFlow’s existing offline Rust PDF engine. Originals are not changed. Each successful file is recorded separately in History.'),
        ]),
      );

  Widget _itemTile(BatchCompressionEntry entry, int index) {
    final result = entry.result;
    final status = switch (entry.status) {
      BatchCompressionStatus.queued => 'Queued',
      BatchCompressionStatus.processing => 'Compressing…',
      BatchCompressionStatus.completed => result == null
          ? 'Complete'
          : '${_formatBytes(result.outputBytes)} · ${result.duration.inMilliseconds} ms',
      BatchCompressionStatus.failed => entry.error ?? 'Failed',
      BatchCompressionStatus.cancelled => 'Cancelled',
    };
    final icon = switch (entry.status) {
      BatchCompressionStatus.queued => Icons.schedule,
      BatchCompressionStatus.processing => Icons.sync,
      BatchCompressionStatus.completed => Icons.check_circle_outline,
      BatchCompressionStatus.failed => Icons.error_outline,
      BatchCompressionStatus.cancelled => Icons.cancel_outlined,
    };
    return Card(
      child: ListTile(
        leading: Icon(icon),
        title: Text(entry.input.name,
            maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('$status · ${_formatBytes(entry.input.size)}'),
        trailing: IconButton(
          tooltip: 'Remove from batch',
          onPressed: _busy ? null : () => _remove(index),
          icon: const Icon(Icons.close),
        ),
      ),
    );
  }

  String _formatBytes(int bytes) => bytes < 1024 * 1024
      ? '${(bytes / 1024).toStringAsFixed(1)} KB'
      : '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
}
