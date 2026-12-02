import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart' as pw_pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_manipulator/io.dart';
import 'package:pdf_manipulator/pdf_manipulator.dart';

import '../models/pdf_editing_session.dart';
import '../models/processing_models.dart';
import 'output_file_service.dart';

/// Structural page edits. Inputs are never written to; all exports are new files.
class PdfPageManagementService {
  PdfPageManagementService({OutputFileService? outputFiles, Pdf? engine})
      : _outputFiles = outputFiles ?? OutputFileService(),
        _pdf = engine ?? Pdf();

  final OutputFileService _outputFiles;
  final Pdf _pdf;
  static const _maxCachedThumbnails = 40;
  static final Map<String, Uint8List> _thumbnailBytes = {};
  bool _disposed = false;

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _pdf.dispose();
  }

  Future<PdfSourceDocument> inspect(DocumentInput input) async {
    if (!await File(input.path).exists()) {
      throw const PdfManagementFailure(
          'The selected PDF is no longer available.');
    }
    if (!input.name.toLowerCase().endsWith('.pdf')) {
      throw const PdfManagementFailure('Choose a PDF document.');
    }
    PdfDocumentHandle? doc;
    try {
      doc = await _pdf.open(PdfFile(File(input.path)));
      final infos = await doc.pageInfo();
      final id =
          '${input.path}:${File(input.path).statSync().modified.millisecondsSinceEpoch}';
      final pages = List.generate(infos.length, (index) {
        final info = infos[index];
        final rotation = switch (info.rotation) {
          PdfRotation.r0 => 0,
          PdfRotation.r90 => 90,
          PdfRotation.r180 => 180,
          PdfRotation.r270 => 270,
        };
        return PdfPageInstance(
          id: '$id:$index',
          sourceDocumentId: id,
          sourcePath: input.path,
          originalPageIndex: index,
          currentPosition: index,
          width: info.width,
          height: info.height,
          rotation: rotation,
        );
      });
      return PdfSourceDocument(
        id: id,
        path: input.path,
        name: input.name,
        bytes: input.size,
        pages: pages,
      );
    } catch (error) {
      if (error is PdfManagementFailure) rethrow;
      throw PdfManagementFailure(
          'Could not open this PDF. It may be damaged or password protected.',
          error);
    } finally {
      await doc?.dispose();
    }
  }

  Future<Uint8List> thumbnail(PdfPageInstance page, {int maxEdge = 320}) async {
    final key = '${page.sourcePath}:${page.originalPageIndex}:$maxEdge';
    final cached = _thumbnailBytes.remove(key);
    if (cached != null) {
      _thumbnailBytes[key] = cached;
      return cached;
    }
    PdfDocumentHandle? doc;
    try {
      doc = await _pdf.open(PdfFile(File(page.sourcePath)));
      final bitmap = await doc.bitmap(
        page.originalPageIndex,
        size: PdfRenderSize.fit(maxWidth: maxEdge, maxHeight: maxEdge),
      );
      _thumbnailBytes[key] = bitmap.bytes;
      while (_thumbnailBytes.length > _maxCachedThumbnails) {
        _thumbnailBytes.remove(_thumbnailBytes.keys.first);
      }
      return bitmap.bytes;
    } finally {
      await doc?.dispose();
    }
  }

  Future<ProcessingResult> exportSession({
    required PdfEditingSession session,
    required String toolName,
    required String outputName,
    CancellationToken? cancellation,
    ProcessingProgressCallback? onProgress,
  }) async {
    final token = cancellation ?? CancellationToken();
    token.throwIfCancelled();
    if (session.pages.isEmpty) {
      throw const PdfManagementFailure('A PDF must contain at least one page.');
    }
    final elapsed = Stopwatch()..start();
    final output = await _outputFiles.createOutput(outputName, 'pdf');
    var activeTask = <PdfTask<void>>[];
    final retainedSourceReaders = <FileSource>[];
    token.onCancel(() {
      for (final task in activeTask) {
        task.cancel();
      }
    });
    try {
      final orderedPages = session.pages;
      final sources = {for (final source in session.sources) source.id: source};
      final first = sources[orderedPages.first.sourceDocumentId];
      if (first == null) {
        throw const PdfManagementFailure('The first page source is missing.');
      }
      final sink = await FileSink.open(output);
      try {
        final task =
            _pdf.rewrite(PdfFile(File(first.path)), sink, (editor) async {
          final sourcePageIndices = <String, Map<int, int>>{};
          var count = first.pages.length;
          // Append only the pages this session references. Explicit page lists
          // avoid the engine's implicit all-pages source reader and give every
          // original page a stable output index for the final reorder.
          for (final source
              in session.sources.where((source) => source.id != first.id)) {
            final usedIndices = <int>{
              for (final page in orderedPages)
                if (page.sourceDocumentId == source.id) page.originalPageIndex,
            }.toList();
            if (usedIndices.isEmpty) continue;
            final pageIndices = <int, int>{};
            final sourceReader = await FileSource.open(File(source.path));
            retainedSourceReaders.add(sourceReader);
            await editor.appendPages(PdfInput(sourceReader),
                pages: PdfPages.list(usedIndices));
            for (final originalIndex in usedIndices) {
              pageIndices[originalIndex] = count++;
            }
            sourcePageIndices[source.id] = pageIndices;
          }
          final usedPages = <String, int>{};
          final finalIndices = <int>[];
          for (var i = 0; i < orderedPages.length; i++) {
            token.throwIfCancelled();
            final page = orderedPages[i];
            final source = sources[page.sourceDocumentId];
            if (source == null) {
              throw const PdfManagementFailure('A page source is missing.');
            }
            final index = source.id == first.id
                ? page.originalPageIndex
                : sourcePageIndices[source.id]?[page.originalPageIndex];
            if (index == null) {
              throw const PdfManagementFailure(
                  'A selected source page could not be mapped.');
            }
            final originalKey = '${source.id}:${page.originalPageIndex}';
            final prior = usedPages[originalKey];
            if (prior != null) {
              final at = count;
              final sourceReader = await FileSource.open(File(source.path));
              retainedSourceReaders.add(sourceReader);
              await editor.appendPages(
                PdfInput(sourceReader),
                pages: PdfPages.single(page.originalPageIndex),
              );
              count++;
              finalIndices.add(at);
            } else {
              usedPages[originalKey] = index;
              finalIndices.add(index);
            }
            onProgress?.call(ProcessingProgress(
                i + 1, orderedPages.length, 'Preparing page ${i + 1}'));
          }
          await editor.reorderPages(PdfPageOrder(finalIndices));
          final rotations = <int, List<int>>{};
          for (var index = 0; index < orderedPages.length; index++) {
            rotations
                .putIfAbsent(orderedPages[index].rotation, () => [])
                .add(index);
          }
          for (final entry in rotations.entries) {
            if (entry.value.isNotEmpty) {
              await editor.setRotation(
                _rotation(entry.key),
                pages: PdfPages.list(entry.value),
              );
            }
          }
        });
        activeTask = [task];
        if (token.isCancelled) task.cancel();
        await task;
      } finally {
        await sink.close();
      }
      token.throwIfCancelled();
      await _validate(output, expectedPages: orderedPages.length);
      final inputBytes =
          session.sources.fold<int>(0, (sum, source) => sum + source.bytes);
      onProgress?.call(ProcessingProgress(
          orderedPages.length, orderedPages.length, 'Validating PDF output'));
      return ProcessingResult(
        operationId: _operationId(),
        toolName: toolName,
        inputNames: session.sources.map((source) => source.name).toList(),
        outputPath: output.path,
        outputName: p.basename(output.path),
        inputBytes: inputBytes,
        outputBytes: await output.length(),
        duration: elapsed.elapsed,
        pageCount: orderedPages.length,
        createdAt: DateTime.now(),
      );
    } catch (error) {
      if (await output.exists()) await output.delete();
      if (error is PdfManagementFailure) rethrow;
      if (error is PdfCancelled) {
        throw const ProcessingFailure('PDF processing was cancelled.');
      }
      final rawDetail = error.toString().replaceAll(RegExp(r'[\r\n]+'), ' ');
      final safeDetail = rawDetail
          .replaceAll(RegExp(r'(?<![A-Za-z0-9])(?:/[^\s:]+)+'), '<path>')
          .replaceAll(RegExp(r'\b[A-Fa-f0-9]{48,}\b'), '<redacted-data>');
      debugPrint(
          'PDF export diagnostic: operation=$toolName sources=${session.sources.length} pages=${session.pages.length} errorType=${error.runtimeType} detail=$safeDetail');
      final message = error is PdfIoFailed
          ? 'The PDF engine could not read page data from a selected source. The original documents are unchanged.'
          : 'Could not create the PDF. The input may be encrypted, damaged, or unsupported.';
      throw PdfManagementFailure(message, error);
    } finally {
      activeTask = [];
      for (final sourceReader in retainedSourceReaders) {
        await sourceReader.close();
      }
    }
  }

  Future<List<PdfSplitOutput>> splitEvery({
    required PdfSourceDocument source,
    required int pagesPerFile,
    String outputName = 'Split PDF',
    CancellationToken? cancellation,
  }) async {
    if (pagesPerFile < 1) {
      throw const PdfManagementFailure('Pages per file must be at least 1.');
    }
    final result = <PdfSplitOutput>[];
    for (var start = 0; start < source.pages.length; start += pagesPerFile) {
      cancellation?.throwIfCancelled();
      final end = min(start + pagesPerFile, source.pages.length);
      final session = PdfEditingSession(
        sources: [source],
        pages: source.pages.sublist(start, end),
      );
      final output = await exportSession(
        session: session,
        toolName: 'Split PDF',
        outputName: '$outputName ${result.length + 1}',
        cancellation: cancellation,
      );
      result.add(PdfSplitOutput(
        file: DocumentInput(
          path: output.outputPath,
          name: output.outputName,
          size: output.outputBytes,
        ),
        pageCount: end - start,
      ));
    }
    return result;
  }

  Future<PdfSourceDocument> createBlankSource({
    required double width,
    required double height,
    required String name,
  }) async {
    final workspace = await _outputFiles.workspace;
    final file = File(p.join(workspace.path, '${_operationId()}.pdf'));
    final document = pw.Document();
    document.addPage(pw.Page(
      pageFormat: pw_pdf.PdfPageFormat(width, height),
      build: (_) => pw.SizedBox.expand(),
    ));
    await file.writeAsBytes(await document.save(), flush: true);
    return inspect(DocumentInput(
      path: file.path,
      name: name,
      size: await file.length(),
    ));
  }

  Future<void> _validate(File file, {required int expectedPages}) async {
    if (!await file.exists() || await file.length() < 8) {
      throw const PdfManagementFailure(
          'The output PDF was not written correctly.');
    }
    PdfDocumentHandle? doc;
    try {
      doc = await _pdf.open(PdfFile(file));
      if (doc.pageCount != expectedPages) {
        throw PdfManagementFailure(
            'The output PDF has ${doc.pageCount} pages; expected $expectedPages.');
      }
    } finally {
      await doc?.dispose();
    }
  }

  static PdfRotation _rotation(int value) => switch (value % 360) {
        90 => PdfRotation.r90,
        180 => PdfRotation.r180,
        270 => PdfRotation.r270,
        _ => PdfRotation.r0,
      };

  static String _operationId() =>
      '${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 32)}';
}
