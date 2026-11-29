import 'dart:io';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import '../processing/data/conversion_history_repository.dart';
import '../processing/services/file_sharing_service.dart';
import '../processing/ui/pdf_reader.dart';
import '../processing/ui/image_result_screen.dart';
import '../processing/models/processing_models.dart';
import '../../shared/widgets/empty_state.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final _repository = ConversionHistoryRepository();
  final _search = TextEditingController();
  List<HistoryRecord> _records = [];
  String? _filter;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      _records = await _repository.list(query: _search.text, tool: _filter);
    } catch (error) {
      if (mounted) _message('Could not load history: $error');
    }
    if (mounted) setState(() => _loading = false);
  }

  void _message(String message) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _clear() async {
    if (_records.isEmpty) return;
    final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Clear conversion history?'),
                content: const Text(
                    'This removes history entries only. Generated files will remain in FileFlow storage.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Clear history'))
                ]));
    if (ok == true) {
      await _repository.clear();
      await _load();
    }
  }

  Future<void> _open(HistoryRecord record) async {
    final fileExists = await File(record.outputPath).exists();
    final directoryExists = await Directory(record.outputPath).exists();
    if (!fileExists && !directoryExists) {
      if (!mounted) return;
      _message('The generated file is missing.');
      return;
    }
    if (!mounted) return;
    if (directoryExists) {
      final result = ProcessingResult(
          operationId: record.id,
          toolName: record.tool,
          inputNames: record.inputNames,
          outputPath: record.outputPath,
          outputName: record.outputName,
          inputBytes: record.inputBytes,
          outputBytes: record.outputBytes,
          duration: Duration(milliseconds: record.durationMs),
          pageCount: record.pageCount,
          createdAt: record.createdAt);
      await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => ImageResultScreen(result: result)));
    } else {
      await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => Scaffold(
              appBar: AppBar(
                  title: Text(record.outputName,
                      maxLines: 1, overflow: TextOverflow.ellipsis)),
              body: PdfReader(
                  path: record.outputPath, pageCount: record.pageCount ?? 1))));
    }
  }

  Future<void> _share(HistoryRecord record) async {
    try {
      final directory = Directory(record.outputPath);
      if (await directory.exists()) {
        await FileSharingService()
            .shareMany(directory.listSync().whereType<File>());
      } else {
        await FileSharingService().share(File(record.outputPath));
      }
    } catch (error) {
      _message('Could not share this file: $error');
    }
  }

  Future<void> _remove(HistoryRecord record) async {
    await _repository.remove(record.id);
    await _load();
    _message('History entry removed. The generated file was kept.');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('History'), actions: [
          IconButton(
              onPressed: _clear,
              tooltip: 'Clear history',
              icon: const Icon(Icons.delete_sweep_outlined))
        ]),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
            child: TextField(
                controller: _search,
                onChanged: (_) => _load(),
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Search history')),
          ),
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: DropdownButtonFormField<String?>(
                  initialValue: _filter,
                  decoration:
                      const InputDecoration(labelText: 'Conversion type'),
                  items: const [
                    DropdownMenuItem<String?>(
                        value: null, child: Text('All conversions')),
                    DropdownMenuItem<String?>(
                        value: 'Image to PDF', child: Text('Image to PDF'))
                  ],
                  onChanged: (value) {
                    _filter = value;
                    _load();
                  })),
          Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _records.isEmpty
                      ? const EmptyState(
                          icon: Icons.history,
                          title: 'No conversions yet',
                          message:
                              'Completed offline conversions will appear here.')
                      : ListView.builder(
                          padding: const EdgeInsets.only(top: 8, bottom: 16),
                          itemCount: _records.length,
                          itemBuilder: (context, index) {
                            final record = _records[index];
                            final exists =
                                File(record.outputPath).existsSync() ||
                                    Directory(record.outputPath).existsSync();
                            return Card(
                                margin: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 5),
                                child: ListTile(
                                  onTap: exists ? () => _open(record) : null,
                                  leading: Icon(exists
                                      ? Icons.picture_as_pdf_outlined
                                      : Icons.warning_amber_outlined),
                                  title: Text(record.outputName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                  subtitle: Text(
                                      '${record.tool} • ${record.pageCount ?? 0} pages • ${DateTime.fromMillisecondsSinceEpoch(record.createdAt.millisecondsSinceEpoch).toLocal()}${exists ? '' : ' • Missing file'}',
                                      maxLines: 2),
                                  trailing: PopupMenuButton<String>(
                                      onSelected: (value) {
                                        if (value == 'share') _share(record);
                                        if (value == 'remove') _remove(record);
                                      },
                                      itemBuilder: (_) => [
                                            if (exists)
                                              const PopupMenuItem(
                                                  value: 'share',
                                                  child: Text('Share')),
                                            const PopupMenuItem(
                                                value: 'remove',
                                                child: Text(
                                                    'Remove history entry'))
                                          ]),
                                ));
                          })),
        ]),
      );
}
