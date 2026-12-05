import 'dart:math' as math;

import 'package:pdf_manipulator/pdf_manipulator.dart';

import '../models/pdf_image_watermark.dart';

class PdfImageWatermarkGeometry {
  const PdfImageWatermarkGeometry._();

  /// Computes each mark in the page's unrotated PDF coordinate system.
  /// Size is based on the page's shorter edge, then fit within its safe area.
  static PdfRect rectFor(
    PdfImageWatermark watermark,
    double pageWidth,
    double pageHeight,
  ) {
    if (pageWidth <= 0 || pageHeight <= 0 || watermark.aspectRatio <= 0) {
      throw ArgumentError(
          'Page dimensions and image aspect ratio must be positive.');
    }
    final marginX = math.min(watermark.marginX, pageWidth / 2);
    final marginY = math.min(watermark.marginY, pageHeight / 2);
    final availableWidth = math.max(0.0, pageWidth - marginX * 2);
    final availableHeight = math.max(0.0, pageHeight - marginY * 2);
    if (availableWidth <= 0 || availableHeight <= 0) {
      throw ArgumentError('The selected safe margins leave no image area.');
    }

    final targetEdge = math.min(pageWidth, pageHeight) * watermark.relativeSize;
    var width = watermark.aspectRatio >= 1
        ? targetEdge
        : targetEdge * watermark.aspectRatio;
    var height = width / watermark.aspectRatio;
    final fit = math.min(
      1.0,
      math.min(availableWidth / width, availableHeight / height),
    );
    width *= fit;
    height *= fit;

    final x = switch (watermark.position) {
      PdfImageWatermarkPosition.topLeft ||
      PdfImageWatermarkPosition.centerLeft ||
      PdfImageWatermarkPosition.bottomLeft =>
        marginX,
      PdfImageWatermarkPosition.center ||
      PdfImageWatermarkPosition.topCenter ||
      PdfImageWatermarkPosition.bottomCenter =>
        (pageWidth - width) / 2,
      PdfImageWatermarkPosition.topRight ||
      PdfImageWatermarkPosition.centerRight ||
      PdfImageWatermarkPosition.bottomRight =>
        pageWidth - marginX - width,
    };
    final y = switch (watermark.position) {
      PdfImageWatermarkPosition.topLeft ||
      PdfImageWatermarkPosition.topCenter ||
      PdfImageWatermarkPosition.topRight =>
        pageHeight - marginY - height,
      PdfImageWatermarkPosition.center ||
      PdfImageWatermarkPosition.centerLeft ||
      PdfImageWatermarkPosition.centerRight =>
        (pageHeight - height) / 2,
      PdfImageWatermarkPosition.bottomLeft ||
      PdfImageWatermarkPosition.bottomCenter ||
      PdfImageWatermarkPosition.bottomRight =>
        marginY,
    };
    return PdfRect(x: x, y: y, width: width, height: height);
  }
}
