import 'dart:math' as math;

import 'package:pdf_manipulator/pdf_manipulator.dart';

import '../models/pdf_text_watermark.dart';

class PdfWatermarkGeometry {
  const PdfWatermarkGeometry._();

  static PdfRect rectFor(
      PdfTextWatermark watermark, double pageWidth, double pageHeight) {
    const margin = 24.0;
    final cornerWidth = pageWidth * .3;
    final cornerHeight = pageHeight * .08;
    final center = PdfRect(
        x: pageWidth * .1,
        y: pageHeight * .3,
        width: pageWidth * .8,
        height: pageHeight * .4);
    return switch (watermark.position) {
      PdfWatermarkPositionPreset.center ||
      PdfWatermarkPositionPreset.diagonalCenter =>
        center,
      PdfWatermarkPositionPreset.topLeft => PdfRect(
          x: margin,
          y: pageHeight - margin - cornerHeight,
          width: cornerWidth,
          height: cornerHeight),
      PdfWatermarkPositionPreset.topRight => PdfRect(
          x: pageWidth - margin - cornerWidth,
          y: pageHeight - margin - cornerHeight,
          width: cornerWidth,
          height: cornerHeight),
      PdfWatermarkPositionPreset.bottomLeft =>
        PdfRect(x: margin, y: margin, width: cornerWidth, height: cornerHeight),
      PdfWatermarkPositionPreset.bottomRight => PdfRect(
          x: pageWidth - margin - cornerWidth,
          y: margin,
          width: cornerWidth,
          height: cornerHeight),
      PdfWatermarkPositionPreset.topCenter => PdfRect(
          x: margin,
          y: pageHeight -
              margin -
              (watermark.fontSize * 1.6).clamp(24.0, pageHeight * .2),
          width: pageWidth - margin * 2,
          height: (watermark.fontSize * 1.6).clamp(24.0, pageHeight * .2)),
      PdfWatermarkPositionPreset.bottomCenter => PdfRect(
          x: margin,
          y: margin,
          width: pageWidth - margin * 2,
          height: (watermark.fontSize * 1.6).clamp(24.0, pageHeight * .2)),
    };
  }

  static PdfWatermarkPosition enginePosition(
      PdfTextWatermark watermark, PdfPageInfo page) {
    const margin = 24.0;
    switch (watermark.position) {
      case PdfWatermarkPositionPreset.center:
      case PdfWatermarkPositionPreset.diagonalCenter:
        return const PdfWatermarkPosition.center();
      case PdfWatermarkPositionPreset.topLeft:
        return const PdfWatermarkPosition.corner(PdfCorner.topLeft,
            marginX: margin, marginY: margin);
      case PdfWatermarkPositionPreset.topRight:
        return const PdfWatermarkPosition.corner(PdfCorner.topRight,
            marginX: margin, marginY: margin);
      case PdfWatermarkPositionPreset.bottomLeft:
        return const PdfWatermarkPosition.corner(PdfCorner.bottomLeft,
            marginX: margin, marginY: margin);
      case PdfWatermarkPositionPreset.bottomRight:
        return const PdfWatermarkPosition.corner(PdfCorner.bottomRight,
            marginX: margin, marginY: margin);
      case PdfWatermarkPositionPreset.topCenter:
      case PdfWatermarkPositionPreset.bottomCenter:
        return PdfWatermarkPosition.exact(
            rectFor(watermark, page.width, page.height));
    }
  }

  static bool textFits(
      PdfTextWatermark watermark, double pageWidth, double pageHeight) {
    final rect = rectFor(watermark, pageWidth, pageHeight);
    final textWidth = watermark.text.length * watermark.fontSize * .5;
    final textHeight = watermark.fontSize;
    final angle = watermark.angleDegrees * math.pi / 180;
    final rotatedWidth = angle == 0
        ? textWidth
        : textWidth * angle.cosAbs() + textHeight * angle.sinAbs();
    final rotatedHeight = angle == 0
        ? textHeight
        : textWidth * angle.sinAbs() + textHeight * angle.cosAbs();
    return rotatedWidth + 4 <= rect.width && rotatedHeight + 4 <= rect.height;
  }
}

extension on double {
  double cosAbs() => math.cos(this).abs();
  double sinAbs() => math.sin(this).abs();
}
