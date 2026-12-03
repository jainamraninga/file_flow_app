import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:pdf_manipulator/io.dart';
import 'package:pdf_manipulator/pdf_manipulator.dart';

import '../models/pdf_annotation_session.dart';
import '../models/processing_models.dart';
import 'output_file_service.dart';

/// Persists freehand strokes as PDF Stamp annotations containing transparent
/// raster appearances. This does not flatten or rasterize the source pages.
class PdfAnnotationService {
  PdfAnnotationService({OutputFileService? outputFiles, Pdf? engine})
      : _outputFiles = outputFiles ?? OutputFileService(),
        _pdf = engine ?? Pdf();

  final OutputFileService _outputFiles;
  final Pdf _pdf;

  Future<ProcessingResult> export({
    required DocumentInput input,
    required PdfAnnotationSession session,
    required String operationId,
    CancellationToken? cancellation,
  }) async {
    final token = cancellation ?? CancellationToken();
    token.throwIfCancelled();
    if (session.strokes.isEmpty) {
      throw const ProcessingFailure('Draw at least one stroke before saving.');
    }
    final source = File(input.path);
    if (!await source.exists()) {
      throw const ProcessingFailure('The selected PDF is no longer available.');
    }
    final before = await source.stat();
    final output = await _outputFiles.createOutput(
        '${p.basenameWithoutExtension(input.name)} annotated', 'pdf');
    final sink = await FileSink.open(output);
    var activeTask = <PdfTask<void>>[];
    token.onCancel(() {
      for (final task in activeTask) {
        task.cancel();
      }
    });
    final elapsed = Stopwatch()..start();
    var pageCount = 0;
    try {
      final inspect = await _pdf.open(PdfFile(source));
      late final List<PdfPageInfo> pages;
      final originalStampCounts = <int, int>{};
      try {
        pages = await inspect.pageInfo();
        pageCount = pages.length;
        for (var page = 0; page < pages.length; page++) {
          final annotations = await inspect.annotations(page);
          originalStampCounts[page] = annotations
              .where((item) => item.subtype == PdfAnnotationSubtype.stamp)
              .length;
        }
      } finally {
        await inspect.dispose();
      }
      if (session.strokes.any((stroke) =>
          stroke.pageNumber < 1 || stroke.pageNumber > pages.length)) {
        throw const ProcessingFailure('A stroke refers to an invalid page.');
      }
      final task = _pdf.rewrite(PdfFile(source), sink, (editor) async {
        for (var index = 0; index < session.strokes.length; index++) {
          token.throwIfCancelled();
          final stroke = session.strokes[index];
          final info = pages[stroke.pageNumber - 1];
          final boundsAndBytes = _renderStroke(stroke, info);
          await editor.addImageStamp(
            MemorySource(boundsAndBytes.$2),
            bounds: boundsAndBytes.$1,
            pages: PdfPages.single(stroke.pageNumber - 1),
          );
        }
      });
      activeTask = [task];
      if (token.isCancelled) task.cancel();
      await task;
      await sink.close();
      token.throwIfCancelled();

      // Reopen the output with the same structural engine. Also verify that
      // every authored stroke is represented by an annotation on its page.
      final check = await _pdf.open(PdfFile(output));
      try {
        final outPages = await check.pageInfo();
        if (outPages.length != pages.length) {
          throw const ProcessingFailure('Export changed the PDF page count.');
        }
        for (var page = 0; page < pages.length; page++) {
          if (pages[page].width != outPages[page].width ||
              pages[page].height != outPages[page].height ||
              pages[page].rotation != outPages[page].rotation) {
            throw const ProcessingFailure(
                'Export changed a PDF page size or rotation.');
          }
        }
        final expected = <int, int>{};
        for (final stroke in session.strokes) {
          expected.update(stroke.pageNumber - 1, (count) => count + 1,
              ifAbsent: () => 1);
        }
        for (final entry in expected.entries) {
          final annotations = await check.annotations(entry.key);
          final stampCount = annotations
              .where((item) => item.subtype == PdfAnnotationSubtype.stamp)
              .length;
          if (stampCount <
              (originalStampCounts[entry.key] ?? 0) + entry.value) {
            throw const ProcessingFailure(
                'The PDF engine did not retain all drawing annotations.');
          }
        }
      } finally {
        await check.dispose();
      }
      final after = await source.stat();
      if (after.size != before.size || after.modified != before.modified) {
        throw const ProcessingFailure(
            'The original PDF changed during export.');
      }
      return ProcessingResult(
        operationId: operationId,
        toolName: 'Draw on PDF',
        inputNames: [input.name],
        outputPath: output.path,
        outputName: p.basename(output.path),
        inputBytes: input.size,
        outputBytes: await output.length(),
        duration: elapsed.elapsed,
        pageCount: pageCount,
        createdAt: DateTime.now(),
        details: 'Freehand marks saved as raster-backed PDF Stamp annotations.',
      );
    } catch (error) {
      if (await output.exists()) await output.delete();
      if (error is ProcessingFailure) rethrow;
      if (error is PdfCancelled) {
        throw const ProcessingFailure('PDF export was cancelled.');
      }
      throw ProcessingFailure(
          'Could not save the drawing. The original PDF is unchanged.', error);
    } finally {
      activeTask = [];
      await sink.close();
    }
  }

  Future<void> dispose() => _pdf.dispose();

  (PdfRect, Uint8List) _renderStroke(
      PdfFreehandStroke stroke, PdfPageInfo page) {
    final pdfPoints = stroke.points
        .map((point) => (x: point.x * page.width, y: point.y * page.height))
        .toList();
    final pad = stroke.width / 2 + 1;
    final minX =
        math.max(0.0, pdfPoints.map((point) => point.x).reduce(math.min) - pad);
    final maxX = math.min(
        page.width, pdfPoints.map((point) => point.x).reduce(math.max) + pad);
    final minY =
        math.max(0.0, pdfPoints.map((point) => point.y).reduce(math.min) - pad);
    final maxY = math.min(
        page.height, pdfPoints.map((point) => point.y).reduce(math.max) + pad);
    const pixelsPerPoint = 3.0;
    final width = math.max(2, ((maxX - minX) * pixelsPerPoint).ceil());
    final height = math.max(2, ((maxY - minY) * pixelsPerPoint).ceil());
    final canvas = img.Image(width: width, height: height, numChannels: 4);
    final argb = stroke.color.toARGB32();
    final color = img.ColorRgba8(
        (argb >> 16) & 0xff, (argb >> 8) & 0xff, argb & 0xff, argb >> 24);
    final thickness = math.max(1, stroke.width * pixelsPerPoint).round();
    final local = pdfPoints.map((point) => (
          x: ((point.x - minX) * pixelsPerPoint).round().clamp(0, width - 1),
          y: ((maxY - point.y) * pixelsPerPoint).round().clamp(0, height - 1),
        ));
    if (local.length == 1) {
      img.drawLine(canvas,
          x1: local.first.x,
          y1: local.first.y,
          x2: local.first.x,
          y2: local.first.y,
          color: color,
          thickness: thickness,
          antialias: true);
    } else {
      final points = local.toList();
      for (var i = 1; i < points.length; i++) {
        img.drawLine(canvas,
            x1: points[i - 1].x,
            y1: points[i - 1].y,
            x2: points[i].x,
            y2: points[i].y,
            color: color,
            thickness: thickness,
            antialias: true);
      }
    }
    return (
      PdfRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY),
      Uint8List.fromList(img.encodePng(canvas)),
    );
  }
}
