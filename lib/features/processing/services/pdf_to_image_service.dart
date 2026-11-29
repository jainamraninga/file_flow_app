import 'dart:io';
import 'dart:math';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart' as pdfrx;
import '../models/pdf_to_image_config.dart';
import '../models/processing_models.dart';
import 'output_file_service.dart';

class PdfToImageService {
  PdfToImageService({OutputFileService? outputFiles})
      : _outputFiles = outputFiles ?? OutputFileService();
  final OutputFileService _outputFiles;

  Future<ProcessingResult> convert(
      {required DocumentInput input,
      required PdfToImageConfig config,
      CancellationToken? cancellation,
      ProcessingProgressCallback? onProgress}) async {
    final token = cancellation ?? CancellationToken();
    token.throwIfCancelled();
    final source = File(input.path);
    if (!await source.exists()) {
      throw const ProcessingFailure('The PDF file is no longer available.');
    }
    if (!input.name.toLowerCase().endsWith('.pdf')) {
      throw const ProcessingFailure('Choose a PDF document.');
    }
    pdfrx.PdfDocument? document;
    Directory? output;
    final started = DateTime.now();
    try {
      document = await pdfrx.PdfDocument.openFile(input.path);
      final pageCount = document.pages.length;
      final pages = config.pages.isEmpty
          ? List.generate(pageCount, (index) => index + 1)
          : config.pages.toSet().toList()
        ..sort();
      if (pages.isEmpty || pages.any((page) => page < 1 || page > pageCount)) {
        throw const ProcessingFailure(
            'The selected page range is not valid for this PDF.');
      }
      output = await _outputFiles.createOutputDirectory(config.outputName);
      var totalBytes = 0;
      for (var index = 0; index < pages.length; index++) {
        token.throwIfCancelled();
        final pageNumber = pages[index];
        final page = document.pages[pageNumber - 1];
        final scale = config.dpi.clamp(72, 600) / 72;
        var width = max(1, (page.width * scale).round());
        var height = max(1, (page.height * scale).round());
        final longest = max(width, height);
        if (longest > 6000) {
          final ratio = 6000 / longest;
          width = (width * ratio).round();
          height = (height * ratio).round();
        }
        final renderToken = page.createCancellationToken();
        token.onCancel(renderToken.cancel);
        final rendered = await page.render(
            fullWidth: width.toDouble(),
            fullHeight: height.toDouble(),
            cancellationToken: renderToken);
        token.throwIfCancelled();
        if (rendered == null) {
          throw ProcessingFailure('Could not render page $pageNumber.');
        }
        try {
          final raster = img.Image.fromBytes(
              width: rendered.width,
              height: rendered.height,
              bytes: rendered.pixels.buffer,
              numChannels: 4,
              order: img.ChannelOrder.bgra);
          final encoded = config.format == PdfImageFormat.png
              ? img.encodePng(raster)
              : img.encodeJpg(raster,
                  quality: config.jpegQuality.clamp(40, 100));
          final suffix = config.format == PdfImageFormat.jpg ? 'jpg' : 'png';
          final file = File(p.join(output.path,
              'page-${pageNumber.toString().padLeft(3, '0')}.$suffix'));
          await file.writeAsBytes(encoded, flush: true);
          if (img.decodeImage(encoded) == null) {
            throw ProcessingFailure(
                'Rendered page $pageNumber failed image validation.');
          }
          totalBytes += encoded.length;
        } finally {
          rendered.dispose();
        }
        onProgress?.call(ProcessingProgress(index + 1, pages.length,
            'Rendered page $pageNumber of $pageCount'));
      }
      return ProcessingResult(
          operationId:
              '${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 32)}',
          toolName:
              config.format == PdfImageFormat.jpg ? 'PDF to JPG' : 'PDF to PNG',
          inputNames: [input.name],
          outputPath: output.path,
          outputName: p.basename(output.path),
          inputBytes: input.size,
          outputBytes: totalBytes,
          duration: DateTime.now().difference(started),
          pageCount: pages.length,
          createdAt: DateTime.now());
    } catch (error) {
      if (output != null && await output.exists()) {
        await output.delete(recursive: true);
      }
      if (error is ProcessingFailure) {
        rethrow;
      }
      throw ProcessingFailure(
          'PDF page rendering failed. The file may be damaged or password protected.',
          error);
    } finally {
      await document?.dispose();
    }
  }
}
