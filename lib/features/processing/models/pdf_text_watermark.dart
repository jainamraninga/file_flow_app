import 'dart:ui' as ui;

enum PdfWatermarkPositionPreset {
  center,
  diagonalCenter,
  topLeft,
  topCenter,
  topRight,
  bottomLeft,
  bottomCenter,
  bottomRight,
}

/// One pending, multi-page native text-watermark operation.
class PdfTextWatermark {
  PdfTextWatermark({
    required this.id,
    required this.text,
    required List<int> pageNumbers,
    this.fontSize = 48,
    this.color = const ui.Color(0xff808080),
    this.opacity = .3,
    this.angleDegrees = 0,
    this.position = PdfWatermarkPositionPreset.center,
  }) : pageNumbers = List.unmodifiable(pageNumbers);

  final String id;
  final String text;
  final List<int> pageNumbers; // 1-based page numbers.
  final double fontSize;
  final ui.Color color;
  final double opacity;
  final double angleDegrees;
  final PdfWatermarkPositionPreset position;

  PdfTextWatermark copyWith({
    String? text,
    List<int>? pageNumbers,
    double? fontSize,
    ui.Color? color,
    double? opacity,
    double? angleDegrees,
    PdfWatermarkPositionPreset? position,
  }) =>
      PdfTextWatermark(
        id: id,
        text: text ?? this.text,
        pageNumbers: pageNumbers ?? this.pageNumbers,
        fontSize: fontSize ?? this.fontSize,
        color: color ?? this.color,
        opacity: opacity ?? this.opacity,
        angleDegrees: angleDegrees ?? this.angleDegrees,
        position: position ?? this.position,
      );
}

class PdfWatermarkPageRange {
  const PdfWatermarkPageRange._();

  /// Parses 1-based expressions such as `1-3,7,9-12`. Repeated page numbers
  /// are coalesced into a sorted unique result.
  static List<int> parse(String expression, int pageCount) {
    if (pageCount < 1) throw const FormatException('The PDF has no pages.');
    final input = expression.trim();
    if (input.isEmpty) throw const FormatException('Enter a page range.');
    final selected = <int>{};
    for (final rawPart in input.split(',')) {
      final part = rawPart.trim();
      final match = RegExp(r'^(\d+)(?:\s*-\s*(\d+))?$').firstMatch(part);
      if (match == null) {
        throw FormatException('Invalid page range: "$part".');
      }
      final start = int.parse(match.group(1)!);
      final end = int.parse(match.group(2) ?? match.group(1)!);
      if (start < 1 || end > pageCount) {
        throw FormatException('Choose pages from 1 to $pageCount.');
      }
      if (start > end) {
        throw FormatException('Page range "$part" is reversed.');
      }
      for (var page = start; page <= end; page++) {
        selected.add(page);
      }
    }
    if (selected.isEmpty) {
      throw const FormatException('Choose at least one page.');
    }
    return selected.toList()..sort();
  }
}

String? validatePdfTextWatermark(PdfTextWatermark watermark, int pageCount) {
  final text = watermark.text.trim();
  if (text.isEmpty) {
    return 'Enter watermark text.';
  }
  if (text.length > 80) {
    return 'Watermark text can contain up to 80 characters.';
  }
  if (text.contains('\n') ||
      text.contains('\r') ||
      text.runes.any((rune) => rune < 0x20 || rune > 0x7e)) {
    return 'Use single-line basic Latin text for this watermark font.';
  }
  if (watermark.pageNumbers.isEmpty ||
      watermark.pageNumbers.any((page) => page < 1 || page > pageCount)) {
    return 'The selected watermark page range is invalid.';
  }
  if (watermark.pageNumbers.toSet().length != watermark.pageNumbers.length) {
    return 'The watermark page range contains duplicates.';
  }
  if (watermark.fontSize < 8 || watermark.fontSize > 96) {
    return 'Choose a font size between 8 and 96 points.';
  }
  if (watermark.opacity < .1 || watermark.opacity > 1) {
    return 'Choose opacity from 10% to 100%.';
  }
  if (watermark.angleDegrees < -180 || watermark.angleDegrees > 180) {
    return 'Choose an angle between -180 and 180 degrees.';
  }
  if ((watermark.color.a * 255).round() != 255) {
    return 'Choose a solid text color.';
  }
  return null;
}
