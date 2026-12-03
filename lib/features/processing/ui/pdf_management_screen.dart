import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;

import '../data/conversion_history_repository.dart';
import '../models/pdf_editing_session.dart';
import '../models/processing_models.dart';
import '../services/pdf_page_management_service.dart';

class PdfManagementScreen extends StatefulWidget {
  const PdfManagementScreen({required this.tool, super.key});
  final String tool;

  @override
  State<PdfManagementScreen> createState() => _PdfManagementScreenState();
}

class _PdfManagementScreenState extends State<PdfManagementScreen> {
  // Exact-position movement remains available for long documents, while
  // drag autoscroll/drop targeting is only exposed for lists up to 50 pages.
  static const _maxPagesForDragReorder = 50;
  final _service = PdfPageManagementService();
  final _history = ConversionHistoryRepository();
  final _sources = <PdfSourceDocument>[];
  PdfEditingSession? _session;
  bool _busy = false;
  int _splitSize = 1;
  String? _error;

  bool get _isMerge => widget.tool == 'Merge PDF';
  bool get _isSplit => widget.tool == 'Split PDF';
  bool get _isOrganizer =>
      widget.tool == 'Visual PDF Page Organizer' ||
      widget.tool == 'Reorder Pages';
  String get _title => widget.tool;

  Future<void> _pick({bool multiple = false, bool insert = false}) async {
    try {
      final result = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: const ['pdf'],
          dialogTitle:
              multiple ? 'Choose PDFs in merge order' : 'Choose a PDF');
      if (result.isEmpty) return;
      setState(() => _busy = true);
      final loaded = <PdfSourceDocument>[];
      for (final file in result) {
        if (file.path == null) continue;
        loaded.add(await _service.inspect(DocumentInput(
            path: file.path!,
            name: file.name,
            size: await file.length() ?? 0)));
      }
      if (loaded.isEmpty) return;
      if (insert && _session != null) {
        final old = _session!;
        final allSources = [..._sources, ...loaded];
        final current = old.pages;
        final position = current.indexWhere((page) => page.isSelected);
        final pages = [...current];
        pages.insertAll(position < 0 ? pages.length : position,
            loaded.expand((source) => source.pages));
        _sources
          ..clear()
          ..addAll(allSources);
        old.dispose();
        _session = PdfEditingSession(sources: _sources, pages: pages);
      } else if (_isMerge && _sources.isNotEmpty) {
        final combined = [..._sources, ...loaded];
        _session?.dispose();
        _sources
          ..clear()
          ..addAll(combined);
        _session = PdfEditingSession(
            sources: _sources,
            pages: combined.expand((source) => source.pages).toList());
      } else {
        _sources
          ..clear()
          ..addAll(loaded);
        _session?.dispose();
        _session = PdfEditingSession(
            sources: _sources,
            pages: loaded.expand((source) => source.pages).toList());
      }
      setState(() => _error = null);
    } catch (error) {
      setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _export() async {
    final session = _session;
    if (session == null || session.pages.isEmpty) return;
    setState(() => _busy = true);
    try {
      if (_isMerge && _sources.length < 2) {
        throw const PdfManagementFailure('Choose at least two PDFs to merge.');
      }
      if (widget.tool == 'Insert Pages' && _sources.length < 2) {
        throw const PdfManagementFailure('Choose a second PDF to insert.');
      }
      if (['Extract Pages', 'Remove Pages', 'Rotate PDF', 'Duplicate Pages']
              .contains(widget.tool) &&
          session.selectedCount == 0) {
        throw const PdfManagementFailure('Select at least one page first.');
      }
      if (widget.tool == 'Extract Pages') {
        final keep = session.pages.where((page) => page.isSelected).toList();
        if (keep.isEmpty) {
          throw const PdfManagementFailure(
              'Select at least one page to extract.');
        }
        final extracted = PdfEditingSession(sources: _sources, pages: keep);
        final result = await _service.exportSession(
            session: extracted,
            toolName: widget.tool,
            outputName: 'Extracted pages');
        extracted.dispose();
        await _history.add(result);
        if (mounted) await context.push('/pdf-result', extra: result);
        return;
      }
      if (widget.tool == 'Remove Pages' &&
          session.selectedCount == session.pages.length) {
        throw const PdfManagementFailure('A PDF must keep at least one page.');
      }
      if (widget.tool == 'Remove Pages') session.removeSelected();
      if (widget.tool == 'Rotate PDF') session.rotateSelected(90);
      if (widget.tool == 'Duplicate Pages') session.duplicateSelected();
      if (_isSplit) {
        final outputs = await _service.splitEvery(
            source: _sources.first,
            pagesPerFile: _splitSize,
            outputName: p.basenameWithoutExtension(_sources.first.name));
        for (final output in outputs) {
          await _history.add(ProcessingResult(
              operationId:
                  '${DateTime.now().microsecondsSinceEpoch}-${output.file.name}',
              toolName: 'Split PDF',
              inputNames: [_sources.first.name],
              outputPath: output.file.path,
              outputName: output.file.name,
              inputBytes: _sources.first.bytes,
              outputBytes: output.file.size,
              duration: Duration.zero,
              pageCount: output.pageCount,
              createdAt: DateTime.now()));
        }
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Created ${outputs.length} PDF files.')));
        return;
      }
      final result = await _service.exportSession(
          session: session,
          toolName: widget.tool,
          outputName:
              '${widget.tool} ${p.basenameWithoutExtension(_sources.first.name)}');
      await _history.add(result);
      if (!mounted) return;
      await context.push('/pdf-result', extra: result);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _remove() {
    final session = _session!;
    if (session.selectedCount == session.pages.length) {
      session.selectAll(false);
      if (session.pages.isNotEmpty) {
        session.setSelected(session.pages.first.id, true);
      }
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('A PDF must keep at least one page.')));
      return;
    }
    session.removeSelected();
  }

  Future<void> _movePageDialog(
      PdfEditingSession session, PdfPageInstance page) async {
    final sourceIndex = session.pages.indexWhere((item) => item.id == page.id);
    if (sourceIndex < 0) return;
    var positionText = '${sourceIndex + 1}';
    String? error;
    final destination = await showDialog<int>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, refresh) {
        void submit() {
          final target = int.tryParse(positionText.trim());
          if (target == null || target < 1 || target > session.pages.length) {
            refresh(() => error =
                'Enter a page number from 1 to ${session.pages.length}.');
            return;
          }
          Navigator.pop(dialogContext, target - 1);
        }

        return AlertDialog(
          title: Text('Move page ${session.pages.indexOf(page) + 1}'),
          content: TextFormField(
            initialValue: positionText,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Move to page',
              helperText: 'Enter a position from 1 to ${session.pages.length}.',
              errorText: error,
            ),
            onChanged: (value) => refresh(() {
              positionText = value;
              error = null;
            }),
            onFieldSubmitted: (_) => submit(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(onPressed: submit, child: const Text('Move')),
          ],
        );
      }),
    );
    if (destination == null || !mounted) return;
    final currentIndex = session.pages.indexWhere((item) => item.id == page.id);
    if (currentIndex < 0 || destination >= session.pages.length) return;
    session.movePage(currentIndex, destination);
    setState(() {});
  }

  @override
  void dispose() {
    _session?.dispose();
    _service.dispose();
    _history.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    return Scaffold(
      appBar: AppBar(title: Text(_title), actions: [
        if (session != null) ...[
          IconButton(
              tooltip: 'Undo',
              onPressed: session.canUndo ? () => setState(session.undo) : null,
              icon: const Icon(Icons.undo)),
          IconButton(
              tooltip: 'Redo',
              onPressed: session.canRedo ? () => setState(session.redo) : null,
              icon: const Icon(Icons.redo)),
        ]
      ]),
      body: _busy && session == null
          ? const Center(child: CircularProgressIndicator())
          : session == null
              ? _emptyState()
              : Column(children: [
                  if (_isMerge || _isSplit)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(children: [
                        Expanded(
                            child: Text(
                                '${_sources.length} PDF(s) • ${session.pages.length} pages')),
                        if (_isMerge)
                          TextButton.icon(
                              onPressed:
                                  _busy ? null : () => _pick(multiple: true),
                              icon: const Icon(Icons.add),
                              label: const Text('Add PDF')),
                        if (_isSplit)
                          DropdownButton<int>(
                              value: _splitSize,
                              items: [
                                for (var i = 1; i <= 20; i++)
                                  DropdownMenuItem(
                                      value: i,
                                      child: Text(
                                          '$i page${i == 1 ? '' : 's'} per file'))
                              ],
                              onChanged: (value) =>
                                  setState(() => _splitSize = value ?? 1)),
                      ]),
                    ),
                  if (_isOrganizer ||
                      !['Merge PDF', 'Split PDF', 'Insert Pages']
                          .contains(widget.tool))
                    Wrap(spacing: 4, children: [
                      TextButton.icon(
                          onPressed: () => session.selectAll(),
                          icon: const Icon(Icons.select_all),
                          label: const Text('Select all')),
                      if (_isOrganizer) ...[
                        IconButton(
                            tooltip: 'Rotate selected',
                            onPressed: () => session.rotateSelected(90),
                            icon: const Icon(Icons.rotate_right)),
                        IconButton(
                            tooltip: 'Duplicate selected',
                            onPressed: () => session.duplicateSelected(),
                            icon: const Icon(Icons.copy)),
                        IconButton(
                            tooltip: 'Remove selected',
                            onPressed: _remove,
                            icon: const Icon(Icons.delete_outline)),
                        TextButton.icon(
                            onPressed: () => _pick(insert: true),
                            icon: const Icon(Icons.note_add),
                            label: const Text('Insert PDF')),
                      ],
                    ]),
                  if (widget.tool == 'Insert Pages')
                    Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                            onPressed: () => _pick(insert: true),
                            icon: const Icon(Icons.note_add),
                            label: const Text('Choose PDF to insert'))),
                  if (_error != null)
                    MaterialBanner(content: Text(_error!), actions: [
                      TextButton(
                          onPressed: () => setState(() => _error = null),
                          child: const Text('Dismiss'))
                    ]),
                  Expanded(
                      child: _isOrganizer
                          ? _organizer(session)
                          : _pageList(session)),
                  SafeArea(
                      top: false,
                      child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: FilledButton.icon(
                              onPressed: _busy ? null : _export,
                              icon: _busy
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2))
                                  : const Icon(Icons.picture_as_pdf),
                              label: Text(_busy
                                  ? 'Processing…'
                                  : _isSplit
                                      ? 'Split PDF'
                                      : 'Create PDF')))),
                ]),
    );
  }

  Widget _emptyState() => Center(
      child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.picture_as_pdf_outlined, size: 56),
            const SizedBox(height: 16),
            Text(
                _isMerge
                    ? 'Select PDFs in the order to merge them.'
                    : 'Choose a PDF to get started.',
                textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
                onPressed: _busy ? null : () => _pick(multiple: _isMerge),
                icon: const Icon(Icons.folder_open),
                label: Text(_isMerge ? 'Choose PDFs' : 'Choose PDF')),
          ])));

  Widget _pageList(PdfEditingSession session) => ListView.builder(
      itemCount: session.pages.length,
      itemBuilder: (context, index) {
        final page = session.pages[index];
        return ListTile(
          leading: Checkbox(
              value: page.isSelected,
              onChanged: (_) =>
                  setState(() => session.toggleSelected(page.id))),
          title: Text('Page ${index + 1}'),
          subtitle: Text(
              '${page.width.round()} × ${page.height.round()} pt • ${page.rotation}°'),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
                tooltip: 'Rotate',
                onPressed: () {
                  session.setSelected(page.id, true);
                  session.rotateSelected(90);
                  session.setSelected(page.id, false);
                  setState(() {});
                },
                icon: const Icon(Icons.rotate_right)),
            IconButton(
                tooltip: 'Duplicate',
                onPressed: () {
                  session.setSelected(page.id, true);
                  session.duplicateSelected();
                  setState(() {});
                },
                icon: const Icon(Icons.copy)),
          ]),
        );
      });

  Widget _organizer(PdfEditingSession session) => AnimatedBuilder(
        animation: session,
        builder: (context, _) => CustomScrollView(
          slivers: [
            if (session.pages.length > _maxPagesForDragReorder)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Text(
                    'Drag reordering is disabled for documents over 50 pages. '
                    'Use “Move page to position” on a page instead.',
                  ),
                ),
              ),
            SliverReorderableList(
              itemCount: session.pages.length,
              autoScrollerVelocityScalar: 80,
              findChildIndexCallback: (key) {
                final childKey = key is GlobalObjectKey ? key.value : key;
                if (childKey is! ValueKey<String>) return null;
                final pageId = childKey.value;
                final index =
                    session.pages.indexWhere((page) => page.id == pageId);
                return index < 0 ? null : index;
              },
              onReorderItem: (oldIndex, newIndex) =>
                  setState(() => session.movePage(oldIndex, newIndex)),
              itemBuilder: (context, index) {
                final page = session.pages[index];
                return ListTile(
                  key: ValueKey(page.id),
                  leading: FutureBuilder<Uint8List>(
                    future: _service.thumbnail(page),
                    builder: (context, snapshot) => SizedBox(
                        width: 54,
                        height: 70,
                        child: snapshot.hasData
                            ? Image.memory(snapshot.data!, fit: BoxFit.contain)
                            : const Center(
                                child: Icon(Icons.picture_as_pdf_outlined))),
                  ),
                  title: Text('Page ${index + 1}'),
                  subtitle: Text(
                      '${page.width.round()} × ${page.height.round()} pt • ${page.rotation}°'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    Checkbox(
                        value: page.isSelected,
                        onChanged: (_) => session.toggleSelected(page.id)),
                    IconButton(
                      tooltip: 'Move page to position',
                      onPressed: () => _movePageDialog(session, page),
                      icon: const Icon(Icons.drive_file_move_outlined),
                    ),
                    if (session.pages.length <= _maxPagesForDragReorder)
                      ReorderableDragStartListener(
                        index: index,
                        child: const Padding(
                          padding: EdgeInsets.all(8),
                          child: Icon(Icons.drag_handle),
                        ),
                      ),
                  ]),
                  onTap: () => session.toggleSelected(page.id),
                );
              },
            ),
          ],
        ),
      );
}
