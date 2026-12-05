import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:pdf_manipulator/io.dart';
import 'package:pdf_manipulator/pdf_manipulator.dart';

import '../models/pdf_annotation_session.dart';
import '../models/pdf_editor_error.dart';
import '../models/pdf_image_watermark.dart';
import '../models/processing_models.dart';
import '../models/pdf_text_watermark.dart';
import 'output_file_service.dart';
import 'pdf_editor_image_assets.dart';
import 'pdf_watermark_geometry.dart';
import 'pdf_image_watermark_geometry.dart';

/// Persists freehand strokes as PDF Stamp annotations containing transparent
/// raster appearances. This does not flatten or rasterize the source pages.
class PdfAnnotationService {
  PdfAnnotationService({OutputFileService? outputFiles, Pdf? engine})
      : _outputFiles = outputFiles ?? OutputFileService(),
        _pdf = engine ?? Pdf();

  final OutputFileService _outputFiles;
  final Pdf _pdf;

  Future<int> pageCount(DocumentInput input) async =>
      (await _pdf.info(PdfFile(File(input.path)))).pageCount;

  Future<List<PdfPageInfo>> pageInfo(DocumentInput input) async {
    final document = await _pdf.open(PdfFile(File(input.path)));
    try {
      return await document.pageInfo();
    } finally {
      await document.dispose();
    }
  }

  /// Rejects inaccessible, empty, malformed and encrypted inputs before the
  /// PDFium viewer is constructed. This avoids exposing native error traces.
  Future<void> validateForEditing(DocumentInput input) async {
    final source = File(input.path);
    try {
      if (!await source.exists()) {
        throw const PdfEditorError(
          PdfEditorErrorKind.missing,
          'This file is no longer available. Choose another PDF.',
        );
      }
      final length = await source.length();
      if (length == 0) {
        throw const PdfEditorError(
          PdfEditorErrorKind.malformed,
          'This file is empty and is not a valid PDF.',
        );
      }
      final handle = await source.open(mode: FileMode.read);
      late final List<int> headerBytes;
      try {
        headerBytes = await handle.read(length < 1024 ? length : 1024);
      } finally {
        await handle.close();
      }
      if (!String.fromCharCodes(headerBytes).contains('%PDF-')) {
        throw const PdfEditorError(
          PdfEditorErrorKind.malformed,
          'This file is not a valid PDF.',
        );
      }

      final info = await _pdf.info(PdfFile(source));
      if (info.pageCount < 1) {
        throw const PdfEditorError(
          PdfEditorErrorKind.malformed,
          'This PDF has no readable pages.',
        );
      }
      if (info.encryption != null) {
        throw const PdfEditorError(
          PdfEditorErrorKind.password,
          'Password-protected PDFs are not supported for editing. Choose an unencrypted PDF.',
        );
      }
    } catch (error) {
      if (error is PdfEditorError) rethrow;
      if (kDebugMode) {
        debugPrint('PDF editor preflight failed (${error.runtimeType}).');
      }
      throw PdfEditorError.from(error);
    }
  }

  Future<int> signatureCount(DocumentInput input) async {
    final document = await _pdf.open(PdfFile(File(input.path)));
    try {
      return (await document.signatures()).length;
    } finally {
      await document.dispose();
    }
  }

  Future<ProcessingResult> export({
    required DocumentInput input,
    required PdfAnnotationSession session,
    required String operationId,
    CancellationToken? cancellation,
    ProcessingProgressCallback? onProgress,
  }) async {
    final token = cancellation ?? CancellationToken();
    token.throwIfCancelled();
    if (!session.hasPendingChanges) {
      throw const ProcessingFailure('Add content before saving.');
    }
    final source = File(input.path);
    if (!await source.exists()) {
      throw const ProcessingFailure('The selected PDF is no longer available.');
    }
    final before = await source.stat();
    late final PdfDocumentInfo documentInfo;
    try {
      documentInfo = await _pdf.info(PdfFile(source));
    } catch (error) {
      if (kDebugMode) {
        debugPrint(
            'PDF editor export preflight failed (${error.runtimeType}).');
      }
      throw PdfEditorError.from(error);
    }
    if (documentInfo.encryption != null) {
      throw const PdfEditorError(
        PdfEditorErrorKind.password,
        'Password-protected PDFs are not supported for editing. Choose an unencrypted PDF.',
      );
    }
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
    final totalItems = session.strokes.length +
        session.textObjects.length +
        session.imageObjects.length +
        session.watermarks.fold<int>(
            0, (total, watermark) => total + watermark.pageNumbers.length) +
        session.imageWatermarks.fold<int>(
            0,
            (total, watermark) =>
                total + (watermark.enabled ? watermark.pageNumbers.length : 0));
    var completedItems = 0;
    void reportProgress(String message) => onProgress
        ?.call(ProcessingProgress(++completedItems, totalItems, message));
    var pageCount = 0;
    var hadSignatures = false;
    var originalSignatureCount = 0;
    final originalForms = <Object>[];
    final originalAnnotations = <int, List<PdfAnnotationInfo>>{};
    final originalText = <String>[];
    final watermarkImageSources = <FileSource>[];
    try {
      final inspect = await _pdf.open(PdfFile(source));
      late final List<PdfPageInfo> pages;
      final originalStampCounts = <int, int>{};
      try {
        pages = await inspect.pageInfo();
        pageCount = pages.length;
        final signatures = await inspect.signatures();
        originalSignatureCount = signatures.length;
        hadSignatures = signatures.isNotEmpty;
        originalForms.addAll(await inspect.formFields());
        for (var page = 0; page < pages.length; page++) {
          originalText.add(await inspect.text(pages: PdfPages.single(page)));
          final annotations = await inspect.annotations(page);
          originalAnnotations[page] = annotations;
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
      if (session.textObjects.any((object) =>
          object.pageNumber < 1 ||
          object.pageNumber > pages.length ||
          object.text.trim().isEmpty ||
          object.text.length > 500 ||
          object.width <= 0 ||
          object.height <= 0 ||
          object.width * pages[object.pageNumber - 1].width > 1365 ||
          object.height * pages[object.pageNumber - 1].height > 1365 ||
          object.fontSize < 8 ||
          object.fontSize > 72 ||
          object.opacity < 0.1 ||
          object.opacity > 1 ||
          object.rotation != 0 ||
          object.x < 0 ||
          object.y < 0 ||
          object.x + object.width > 1 ||
          object.y + object.height > 1)) {
        throw const ProcessingFailure('A text object has invalid page bounds.');
      }
      if (session.imageObjects.any((object) =>
          object.pageNumber < 1 ||
          object.pageNumber > pages.length ||
          object.pixelWidth < 1 ||
          object.pixelHeight < 1 ||
          object.pixelWidth * object.pixelHeight > 8 * 1024 * 1024 ||
          object.width * pages[object.pageNumber - 1].width > 1365 ||
          object.height * pages[object.pageNumber - 1].height > 1365 ||
          object.opacity < 0 ||
          object.opacity > 1 ||
          object.rotation != 0 ||
          object.x < 0 ||
          object.y < 0 ||
          object.width <= 0 ||
          object.height <= 0 ||
          object.x + object.width > 1 ||
          object.y + object.height > 1 ||
          !File(object.assetPath).existsSync())) {
        throw const ProcessingFailure(
            'An image is unavailable or has invalid page bounds.');
      }
      for (final watermark in session.imageWatermarks) {
        final issue = validatePdfImageWatermark(watermark, pages.length);
        if (issue != null) throw ProcessingFailure(issue);
        if (watermark.enabled &&
            (!await File(watermark.assetPath).exists() ||
                await File(watermark.assetPath).length() >
                    PdfEditorImageAssets.maxFileBytes)) {
          throw const ProcessingFailure(
              'A watermark image is unavailable or exceeds the image limit.');
        }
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
          reportProgress(
              'Adding drawing ${index + 1} of ${session.strokes.length}');
        }
        for (final object in session.textObjects) {
          token.throwIfCancelled();
          final info = pages[object.pageNumber - 1];
          final bounds = PdfRect(
            x: object.x * info.width,
            y: object.y * info.height,
            width: object.width * info.width,
            height: object.height * info.height,
          );
          await editor.addImageStamp(
            MemorySource(await _renderText(object, bounds)),
            bounds: bounds,
            pages: PdfPages.single(object.pageNumber - 1),
            opacity: object.opacity,
          );
          reportProgress('Adding text ${completedItems + 1}');
        }
        for (final object in session.imageObjects) {
          token.throwIfCancelled();
          final info = pages[object.pageNumber - 1];
          final bounds = PdfRect(
            x: object.x * info.width,
            y: object.y * info.height,
            width: object.width * info.width,
            height: object.height * info.height,
          );
          await editor.addImageStamp(
            MemorySource(await File(object.assetPath).readAsBytes()),
            bounds: bounds,
            pages: PdfPages.single(object.pageNumber - 1),
            opacity: object.opacity,
          );
          reportProgress('Adding image ${completedItems + 1}');
        }
        for (final watermark in session.watermarks) {
          final issue = validatePdfTextWatermark(watermark, pages.length);
          if (issue != null) throw ProcessingFailure(issue);
          for (final pageNumber in watermark.pageNumbers) {
            token.throwIfCancelled();
            final pageIndex = pageNumber - 1;
            final page = pages[pageIndex];
            if (!PdfWatermarkGeometry.textFits(
                watermark, page.width, page.height)) {
              throw const ProcessingFailure(
                  'Watermark text is too long for the selected page size and position. Reduce its text or font size.');
            }
            await editor.addWatermark(
              watermark.text,
              pages: PdfPages.single(pageIndex),
              style: PdfWatermarkStyle(
                fontSize: watermark.fontSize,
                opacity: watermark.opacity,
                angleDegrees: watermark.angleDegrees,
                color: PdfColor(
                  watermark.color.r,
                  watermark.color.g,
                  watermark.color.b,
                ),
              ),
              position: PdfWatermarkGeometry.enginePosition(watermark, page),
              layer: PdfWatermarkLayer.foreground,
            );
            reportProgress(
                'Watermarking page $pageNumber (${completedItems + 1} of $totalItems)');
          }
        }
        for (final watermark in session.imageWatermarks) {
          if (!watermark.enabled) continue;
          token.throwIfCancelled();
          final groupedPages = <(double, double, double, double), List<int>>{};
          final boundsByKey = <(double, double, double, double), PdfRect>{};
          for (final pageNumber in watermark.pageNumbers) {
            final page = pages[pageNumber - 1];
            final bounds = PdfImageWatermarkGeometry.rectFor(
                watermark, page.width, page.height);
            final key = (bounds.x, bounds.y, bounds.width, bounds.height);
            groupedPages.putIfAbsent(key, () => []).add(pageNumber - 1);
            boundsByKey[key] = bounds;
          }
          final imageSource = await FileSource.open(File(watermark.assetPath));
          watermarkImageSources.add(imageSource);
          for (final entry in groupedPages.entries) {
            token.throwIfCancelled();
            await editor.addImageStamp(
              imageSource,
              bounds: boundsByKey[entry.key]!,
              pages: PdfPages.list(entry.value),
              opacity: watermark.opacity,
            );
            for (final _ in entry.value) {
              reportProgress(
                  'Adding image watermark (${completedItems + 1} of $totalItems)');
            }
          }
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
          final outputText = await check.text(pages: PdfPages.single(page));
          if (!outputText.contains(originalText[page])) {
            throw const ProcessingFailure(
                'Export changed selectable PDF text. No output was kept.');
          }
          if (pages[page].width != outPages[page].width ||
              pages[page].height != outPages[page].height ||
              pages[page].rotation != outPages[page].rotation) {
            throw const ProcessingFailure(
                'Export changed a PDF page size or rotation.');
          }
          final original = originalAnnotations[page] ?? const [];
          final actual = await check.annotations(page);
          final addedStamps = session.strokes
                  .where((stroke) => stroke.pageNumber == page + 1)
                  .length +
              session.textObjects
                  .where((object) => object.pageNumber == page + 1)
                  .length +
              session.imageObjects
                  .where((object) => object.pageNumber == page + 1)
                  .length;
          final imageWatermarkStamps = session.imageWatermarks
              .where(
                  (item) => item.enabled && item.pageNumbers.contains(page + 1))
              .length;
          final expectedStampCount = original
                  .where((item) => item.subtype == PdfAnnotationSubtype.stamp)
                  .length +
              addedStamps +
              imageWatermarkStamps;
          final actualStampCount = actual
              .where((item) => item.subtype == PdfAnnotationSubtype.stamp)
              .length;
          if (actualStampCount != expectedStampCount) {
            throw const ProcessingFailure(
                'Export did not preserve existing stamps and all new drawing marks.');
          }
          for (final watermark in session.imageWatermarks.where(
              (item) => item.enabled && item.pageNumbers.contains(page + 1))) {
            final expectedBounds = PdfImageWatermarkGeometry.rectFor(
                watermark, pages[page].width, pages[page].height);
            final addedStampBounds = actual
                .where((item) => item.subtype == PdfAnnotationSubtype.stamp)
                .map((item) => item.bounds)
                .whereType<PdfRect>()
                .where((bounds) =>
                    (bounds.x - expectedBounds.x).abs() < .1 &&
                    (bounds.y - expectedBounds.y).abs() < .1 &&
                    (bounds.width - expectedBounds.width).abs() < .1 &&
                    (bounds.height - expectedBounds.height).abs() < .1);
            if (addedStampBounds.isEmpty) {
              throw const ProcessingFailure(
                  'An image watermark was exported with unexpected page bounds.');
            }
          }
          final oldOther = original
              .where((item) =>
                  item.subtype != PdfAnnotationSubtype.stamp &&
                  item.subtype != PdfAnnotationSubtype.watermark)
              .toList();
          final newOther = actual
              .where((item) =>
                  item.subtype != PdfAnnotationSubtype.stamp &&
                  item.subtype != PdfAnnotationSubtype.watermark)
              .toList();
          if (!_sameMultiset(oldOther, newOther)) {
            throw const ProcessingFailure(
                'The PDF engine changed or removed an existing annotation or form widget. No output was kept.');
          }
          final expectedWatermarks = original
                  .where(
                      (item) => item.subtype == PdfAnnotationSubtype.watermark)
                  .length +
              session.watermarks
                  .where((item) => item.pageNumbers.contains(page + 1))
                  .length;
          final actualWatermarks = actual
              .where((item) => item.subtype == PdfAnnotationSubtype.watermark)
              .length;
          if (actualWatermarks != expectedWatermarks) {
            throw const ProcessingFailure(
                'Export did not preserve existing PDF watermarks and all new text watermarks.');
          }
        }
        final outputForms = await check.formFields();
        if (!_sameMultiset(originalForms, outputForms)) {
          throw const ProcessingFailure(
              'The PDF engine changed or removed a form field. No output was kept.');
        }
        final outputSignatures = await check.signatures();
        if (outputSignatures.length != originalSignatureCount) {
          throw const ProcessingFailure(
              'The PDF engine did not preserve the existing signature fields. No output was kept.');
        }
        final expected = <int, int>{};
        for (final stroke in session.strokes) {
          expected.update(stroke.pageNumber - 1, (count) => count + 1,
              ifAbsent: () => 1);
        }
        for (final object in session.imageObjects) {
          expected.update(object.pageNumber - 1, (count) => count + 1,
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
        toolName: 'Edit PDF',
        inputNames: [input.name],
        outputPath: output.path,
        outputName: p.basename(output.path),
        inputBytes: input.size,
        outputBytes: await output.length(),
        duration: elapsed.elapsed,
        pageCount: pageCount,
        createdAt: DateTime.now(),
        details: hadSignatures
            ? 'Drawings and visual text/images are PDF Stamp annotations. Text watermarks are PDF Watermark annotations. Editing may invalidate digital signatures; verify signature validity independently.'
            : 'Drawings and visual text/images, including image watermarks, are removable PDF Stamp annotations. Text watermarks are PDF Watermark annotations; these are not ordinary searchable page text.',
      );
    } catch (error) {
      if (await output.exists()) await output.delete();
      if (error is ProcessingFailure) rethrow;
      if (error is PdfCancelled) {
        throw const ProcessingFailure('PDF export was cancelled.');
      }
      throw ProcessingFailure(
          'Could not save these PDF edits. The original PDF is unchanged.',
          error);
    } finally {
      activeTask = [];
      for (final source in watermarkImageSources) {
        await source.close();
      }
      await sink.close();
    }
  }

  Future<File> createImageWatermarkPreview({
    required DocumentInput input,
    required PdfImageWatermark watermark,
    required int pageNumber,
  }) async {
    final pageHandle = await _pdf.open(PdfFile(File(input.path)));
    late final List<PdfPageInfo> pages;
    try {
      pages = await pageHandle.pageInfo();
    } finally {
      await pageHandle.dispose();
    }
    final issue = validatePdfImageWatermark(
        watermark.copyWith(pageNumbers: [pageNumber]), pages.length);
    if (issue != null) throw ProcessingFailure(issue);
    if (!watermark.enabled || !watermark.pageNumbers.contains(pageNumber)) {
      throw const ProcessingFailure(
          'Choose a preview page included in the image watermark range.');
    }
    final page = pages[pageNumber - 1];
    final bounds =
        PdfImageWatermarkGeometry.rectFor(watermark, page.width, page.height);
    final directory = await Directory.systemTemp
        .createTemp('fileflow-image-watermark-preview-');
    final output = File(p.join(directory.path, 'preview.pdf'));
    final sink = await FileSink.open(output);
    final imageSource = await FileSource.open(File(watermark.assetPath));
    try {
      final task =
          _pdf.rewrite(PdfFile(File(input.path)), sink, (editor) async {
        await editor.addImageStamp(
          imageSource,
          bounds: bounds,
          pages: PdfPages.single(pageNumber - 1),
          opacity: watermark.opacity,
        );
      });
      await task;
      await sink.close();
      if (!await output.exists() || await output.length() == 0) {
        throw const ProcessingFailure(
            'Could not render the image watermark preview.');
      }
      return output;
    } catch (_) {
      try {
        await sink.close();
      } catch (_) {}
      if (await directory.exists()) await directory.delete(recursive: true);
      rethrow;
    } finally {
      await imageSource.close();
    }
  }

  Future<File> createWatermarkPreview({
    required DocumentInput input,
    required PdfTextWatermark watermark,
    required int pageNumber,
  }) async {
    final info = await _pdf.info(PdfFile(File(input.path)));
    final pages = await _pdf.readOnce(PdfFile(File(input.path))).pageInfo();
    final issue = validatePdfTextWatermark(
        watermark.copyWith(pageNumbers: [pageNumber]), info.pageCount);
    if (issue != null) throw ProcessingFailure(issue);
    final page = pages[pageNumber - 1];
    if (!PdfWatermarkGeometry.textFits(watermark, page.width, page.height)) {
      throw const ProcessingFailure(
          'Watermark text is too long for the selected page size and position. Reduce its text or font size.');
    }
    final directory =
        await Directory.systemTemp.createTemp('fileflow-watermark-preview-');
    final output = File(p.join(directory.path, 'preview.pdf'));
    final sink = await FileSink.open(output);
    try {
      await _pdf.rewrite(PdfFile(File(input.path)), sink, (editor) async {
        await editor.addWatermark(
          watermark.text,
          pages: PdfPages.single(pageNumber - 1),
          style: PdfWatermarkStyle(
            fontSize: watermark.fontSize,
            opacity: watermark.opacity,
            angleDegrees: watermark.angleDegrees,
            color: PdfColor(
                watermark.color.r, watermark.color.g, watermark.color.b),
          ),
          position: PdfWatermarkGeometry.enginePosition(watermark, page),
          layer: PdfWatermarkLayer.foreground,
        );
      });
      await sink.close();
      if (!await output.exists() || await output.length() == 0) {
        throw const ProcessingFailure(
            'Could not render the watermark preview.');
      }
      return output;
    } catch (_) {
      try {
        await sink.close();
      } catch (_) {}
      if (await directory.exists()) await directory.delete(recursive: true);
      rethrow;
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
    const targetPixelsPerPoint = 3.0;
    const maxDimension = 4096.0;
    const maxPixels = 16 * 1024 * 1024;
    final boundsWidth = math.max(1.0, maxX - minX);
    final boundsHeight = math.max(1.0, maxY - minY);
    final resolution = math.min(
        targetPixelsPerPoint,
        math.min(maxDimension / math.max(boundsWidth, boundsHeight),
            math.sqrt(maxPixels / (boundsWidth * boundsHeight))));
    final width = math.max(2, (boundsWidth * resolution).ceil());
    final height = math.max(2, (boundsHeight * resolution).ceil());
    final canvas = img.Image(width: width, height: height, numChannels: 4);
    final argb = stroke.color.toARGB32();
    final alpha =
        (((argb >> 24) & 0xff) * stroke.opacity).round().clamp(0, 255);
    final color = img.ColorRgba8(
        (argb >> 16) & 0xff, (argb >> 8) & 0xff, argb & 0xff, alpha);
    final thickness = math.max(1, stroke.width * resolution).round();
    final local = pdfPoints.map((point) => (
          x: ((point.x - minX) * resolution).round().clamp(0, width - 1),
          y: ((maxY - point.y) * resolution).round().clamp(0, height - 1),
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

  Future<Uint8List> _renderText(PdfTextObject object, PdfRect bounds) async {
    const pixelsPerPoint = 3.0;
    final width = (bounds.width * pixelsPerPoint).ceil().clamp(1, 4096);
    final height = (bounds.height * pixelsPerPoint).ceil().clamp(1, 4096);
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final alignment = switch (object.alignment) {
      PdfTextAlignment.left => TextAlign.left,
      PdfTextAlignment.center => TextAlign.center,
      PdfTextAlignment.right => TextAlign.right,
    };
    final painter = TextPainter(
      text: TextSpan(
        text: object.text,
        style: TextStyle(
          color: object.color,
          fontSize: object.fontSize * pixelsPerPoint,
          fontWeight: object.bold ? FontWeight.bold : FontWeight.normal,
          fontStyle: object.italic ? FontStyle.italic : FontStyle.normal,
        ),
      ),
      textAlign: alignment,
      textDirection: TextDirection.ltr,
      maxLines: null,
    )..layout(maxWidth: width.toDouble());
    painter.paint(canvas, Offset.zero);
    final image = await recorder.endRecording().toImage(width, height);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) {
        throw const ProcessingFailure('Could not render the text object.');
      }
      return data.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  bool _sameMultiset<T>(List<T> first, List<T> second) {
    if (first.length != second.length) return false;
    final counts = <T, int>{};
    for (final value in first) {
      counts.update(value, (count) => count + 1, ifAbsent: () => 1);
    }
    for (final value in second) {
      final count = counts[value] ?? 0;
      if (count == 0) return false;
      counts[value] = count - 1;
    }
    return counts.values.every((count) => count == 0);
  }
}
