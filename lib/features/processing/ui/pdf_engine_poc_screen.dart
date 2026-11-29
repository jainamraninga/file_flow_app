import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_manipulator/io.dart';
import 'package:pdf_manipulator/pdf_manipulator.dart' hide PdfColor;
import 'package:pdfrx/pdfrx.dart' as pdfrx;

import '../models/pdf_editing_session.dart';
import '../models/processing_models.dart';
import '../services/pdf_page_management_service.dart';
import '../services/output_file_service.dart';
import 'pdf_reader.dart';

/// Temporary engineering validation screen. Keep out of the production catalogue.
class PdfEnginePocScreen extends StatefulWidget {
  const PdfEnginePocScreen({super.key});

  @override
  State<PdfEnginePocScreen> createState() => _PdfEnginePocScreenState();
}

class _PdfEnginePocScreenState extends State<PdfEnginePocScreen> {
  final _service = PdfPageManagementService();
  final _log = <String>[];
  bool _running = false;
  ProcessingResult? _result;
  String? _failure;

  void _record(String value) {
    if (mounted) setState(() => _log.add(value));
  }

  Future<void> _runProof() async {
    if (_running) return;
    setState(() {
      _running = true;
      _failure = null;
      _result = null;
      _log.clear();
    });
    try {
      final workspace = await OutputFileService().workspace;
      final sample = File(p.join(workspace.path, 'engine-poc-source.pdf'));
      await sample.writeAsBytes(await _fixture(), flush: true);
      final sourceInput = DocumentInput(
          path: sample.path,
          name: 'Engine proof source.pdf',
          size: await sample.length());
      final source = await _service.inspect(sourceInput);
      _expect(source.pages.length == 3, 'three source pages opened');
      _expect(
          source.pages[0].width.round() == 595 &&
              source.pages[0].height.round() == 842,
          'A4 dimensions retained');
      _expect(
          source.pages[1].width.round() == 792 &&
              source.pages[1].height.round() == 612,
          'landscape Letter dimensions retained');

      final native = Pdf();
      final originalDoc = await native.open(PdfFile(sample));
      final beforeText = await originalDoc.text();
      await originalDoc.dispose();
      _expect(
          beforeText.contains('VECTOR_PAGE_A4') &&
              beforeText.contains('VECTOR_PAGE_LETTER') &&
              beforeText.contains('VECTOR_PAGE_A5'),
          'selectable source text extracted');

      final session = PdfEditingSession(sources: [source], pages: source.pages);
      session.movePage(2, 0);
      session.setSelected(source.pages[0].id, true);
      session.rotateSelected(90);
      session.duplicateSelected();
      final result = await _service.exportSession(
          session: session,
          toolName: 'PDF engine proof',
          outputName: 'Engine proof output',
          onProgress: (progress) => _record(progress.message));
      final output = File(result.outputPath);

      final outputDoc = await native.open(PdfFile(output));
      final pageInfo = await outputDoc.pageInfo();
      final outputText = await outputDoc.text();
      await outputDoc.dispose();
      _expect(
          pageInfo.length == 4, 'reorder and duplicate produced four pages');
      _expect(
          outputText.indexOf('VECTOR_PAGE_A5') <
                  outputText.indexOf('VECTOR_PAGE_A4') &&
              outputText.indexOf('VECTOR_PAGE_A4') <
                  outputText.indexOf('VECTOR_PAGE_LETTER'),
          'page sequence preserved after reorder');
      _expect(
          pageInfo[1].rotation == PdfRotation.r90 &&
              pageInfo[2].rotation == PdfRotation.r90,
          'rotation and duplicated rotation retained');
      _expect(
          pageInfo[0].width.round() == 420 && pageInfo[0].height.round() == 595,
          'A5 page dimensions retained after structural rewrite');
      _expect(
          pageInfo[3].width.round() == 792 && pageInfo[3].height.round() == 612,
          'mixed page sizes retained after structural rewrite');

      final viewer = await pdfrx.PdfDocument.openFile(output.path);
      final rendered =
          await viewer.pages.first.render(fullWidth: 320, fullHeight: 460);
      _expect(rendered != null && rendered.width > 0 && rendered.height > 0,
          'pdfrx/PDFium reopened and rendered structurally edited vector pages');
      rendered?.dispose();
      await viewer.dispose();
      await native.dispose();
      _result = result;
      _record('Structural rewrite: ${result.duration.inMilliseconds} ms; '
          '${result.inputBytes} B in → ${result.outputBytes} B out for '
          '${result.pageCount} pages.');
      _record('Native edit and PDFium render checks passed.');
      await _checkOperations(source);
      await _checkCancellation(source);
      _record(
          'Proof complete. Output remains available for visual inspection below.');
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted) setState(() => _failure = error.toString());
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<List<int>> _fixture() async {
    final document = pw.Document();
    final pages = <(PdfPageFormat, String, PdfColor)>[
      (PdfPageFormat.a4, 'VECTOR_PAGE_A4', PdfColors.red),
      (PdfPageFormat.letter.landscape, 'VECTOR_PAGE_LETTER', PdfColors.blue),
      (PdfPageFormat.a5, 'VECTOR_PAGE_A5', PdfColors.green),
    ];
    for (final item in pages) {
      document.addPage(pw.Page(
          pageFormat: item.$1,
          build: (_) => pw.Stack(children: [
                pw.Positioned(
                    left: 45,
                    top: 80,
                    child:
                        pw.Container(width: 130, height: 90, color: item.$3)),
                pw.Positioned(
                    left: 45,
                    top: 200,
                    child: pw.Text(item.$2,
                        style: const pw.TextStyle(
                            fontSize: 20,
                            color: PdfColors.black,
                            fontWeight: pw.FontWeight.bold))),
              ])));
    }
    return document.save();
  }

  Future<void> _checkCancellation(PdfSourceDocument source) async {
    final workspace = await OutputFileService().workspace;
    final large = File(p.join(workspace.path, 'engine-poc-large.pdf'));
    final document = pw.Document();
    for (var i = 0; i < 200; i++) {
      document.addPage(pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (_) => pw.Stack(children: [
                pw.Container(color: PdfColors.orange, width: 200, height: 120),
                pw.Text('CANCEL_PAGE_$i'),
              ])));
    }
    await large.writeAsBytes(await document.save(), flush: true);
    final largeSource = await _service.inspect(DocumentInput(
        path: large.path,
        name: 'Cancellation proof.pdf',
        size: await large.length()));
    final token = CancellationToken();
    final editing =
        PdfEditingSession(sources: [largeSource], pages: largeSource.pages);
    final pending = _service.exportSession(
        session: editing,
        toolName: 'PDF engine cancellation proof',
        outputName: 'Cancelled proof',
        cancellation: token);
    await Future<void>.delayed(const Duration(milliseconds: 2));
    token.cancel();
    var cancelled = false;
    String? outputPath;
    try {
      final result = await pending;
      outputPath = result.outputPath;
    } on ProcessingFailure {
      cancelled = true;
    } on PdfManagementFailure catch (error) {
      cancelled = error.message.toLowerCase().contains('cancel');
    }
    _expect(cancelled, 'native operation cancellation completed');
    _expect(outputPath == null || !await File(outputPath).exists(),
        'cancelled output cleaned up');
    await large.delete();
    _record(
        '200-page cancellation request stopped without keeping a partial output.');
    // Closing the service must release its native runtime and all read handles.
    await _service.dispose();
    await File(source.path).delete();
    _record('Native handles disposed; source fixture could be deleted.');
  }

  Future<void> _checkOperations(PdfSourceDocument source) async {
    final mergeInput = File('${source.path}.merge.pdf');
    await mergeInput.writeAsBytes(await _fixture(), flush: true);
    final second = await _service.inspect(DocumentInput(
        path: mergeInput.path,
        name: 'Engine merge source.pdf',
        size: await mergeInput.length()));

    Future<ProcessingResult> export(String label, List<PdfPageInstance> pages,
        {List<PdfSourceDocument>? inputs,
        void Function(PdfEditingSession)? edit}) async {
      final session =
          PdfEditingSession(sources: inputs ?? [source], pages: pages);
      edit?.call(session);
      try {
        final result = await _service.exportSession(
            session: session,
            toolName: 'PDF $label proof',
            outputName: 'Engine operation $label');
        _expect(result.pageCount == session.pages.length,
            '$label operation produced ${session.pages.length} pages');
        return result;
      } finally {
        session.dispose();
      }
    }

    final merged = await export('merge', [...source.pages, ...second.pages],
        inputs: [source, second]);
    await File(merged.outputPath).delete();

    final split = await _service.splitEvery(
        source: source, pagesPerFile: 1, outputName: 'Engine split proof');
    _expect(split.length == source.pages.length,
        'split operation produced one output per source page');
    for (final item in split) {
      await File(item.file.path).delete();
    }

    final extracted =
        await export('extract', [source.pages[0], source.pages[2]]);
    await File(extracted.outputPath).delete();
    final removed = await export('remove', [source.pages[0], source.pages[2]]);
    await File(removed.outputPath).delete();

    final rotated = await export('rotate', source.pages, edit: (session) {
      session.setSelected(source.pages.first.id, true);
      session.rotateSelected(90);
    });
    final rotateEngine = Pdf();
    final reader = await rotateEngine.open(PdfFile(File(rotated.outputPath)));
    final rotatedInfo = await reader.pageInfo();
    _expect(rotatedInfo.first.rotation == PdfRotation.r90,
        'rotate operation retained page rotation');
    await reader.dispose();
    await rotateEngine.dispose();
    await File(rotated.outputPath).delete();

    final reordered = await export('reorder', source.pages, edit: (session) {
      session.movePage(0, 2);
    });
    final reorderEngine = Pdf();
    final reorderedReader =
        await reorderEngine.open(PdfFile(File(reordered.outputPath)));
    final reorderedText = await reorderedReader.text();
    _expect(
        reorderedText.indexOf('VECTOR_PAGE_LETTER') <
            reorderedText.indexOf('VECTOR_PAGE_A4'),
        'reorder operation changed page sequence');
    await reorderedReader.dispose();
    await reorderEngine.dispose();
    await File(reordered.outputPath).delete();

    final duplicated = await export('duplicate', source.pages, edit: (session) {
      session.setSelected(source.pages[1].id, true);
      session.duplicateSelected();
    });
    await File(duplicated.outputPath).delete();

    final insertedPages = [...source.pages]..insert(1, second.pages[1]);
    final inserted =
        await export('insert', insertedPages, inputs: [source, second]);
    final insertEngine = Pdf();
    final insertedReader =
        await insertEngine.open(PdfFile(File(inserted.outputPath)));
    final insertedInfo = await insertedReader.pageInfo();
    _expect(insertedInfo[1].width.round() == 792,
        'insert operation retained the inserted page dimensions');
    await insertedReader.dispose();
    await insertEngine.dispose();
    await File(inserted.outputPath).delete();

    final history = PdfEditingSession(sources: [source], pages: source.pages);
    history.movePage(0, 2);
    history.undo();
    _expect(history.pages.first.id == source.pages.first.id,
        'undo restored the original page order');
    history.redo();
    _expect(history.pages.last.id == source.pages.first.id,
        'redo restored the reordered pages');
    history.dispose();
    await mergeInput.delete();
  }

  void _expect(bool value, String message) {
    if (!value) throw StateError('POC failed: $message');
    _record('PASS — $message');
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('PDF engine proof of concept')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Text(
              'This engineering screen verifies native structural edits, page fidelity, cancellation, cleanup and compatibility with the existing PDFium viewer.'),
          const SizedBox(height: 12),
          FilledButton.icon(
              onPressed: _running ? null : _runProof,
              icon: const Icon(Icons.play_arrow),
              label: Text(
                  _running ? 'Running native checks…' : 'Run Android proof')),
          if (_failure != null)
            Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                    padding: const EdgeInsets.all(12), child: Text(_failure!))),
          for (final entry in _log)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Text(entry)),
          if (_result case final result?) ...[
            const SizedBox(height: 12),
            SizedBox(
                height: 620,
                child: PdfReader(
                    path: result.outputPath, pageCount: result.pageCount!)),
          ],
        ]),
      );
}
