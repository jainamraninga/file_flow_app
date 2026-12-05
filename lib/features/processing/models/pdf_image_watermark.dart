enum PdfImageWatermarkPosition {
  center,
  topLeft,
  topCenter,
  topRight,
  centerLeft,
  centerRight,
  bottomLeft,
  bottomCenter,
  bottomRight,
}

/// One pending foreground image-stamp operation applied to selected pages.
/// The image bytes stay in the editor's session-owned asset file; snapshots
/// retain this one path and small immutable configuration only.
class PdfImageWatermark {
  PdfImageWatermark({
    required this.id,
    required this.assetPath,
    required this.pixelWidth,
    required this.pixelHeight,
    required List<int> pageNumbers,
    this.relativeSize = .24,
    this.opacity = .35,
    this.position = PdfImageWatermarkPosition.center,
    this.marginX = 24,
    this.marginY = 24,
    this.enabled = true,
  }) : pageNumbers = List.unmodifiable(pageNumbers);

  final String id;
  final String assetPath;
  final int pixelWidth;
  final int pixelHeight;
  final List<int> pageNumbers; // 1-based.
  final double relativeSize; // Longest image edge / shorter page edge.
  final double opacity;
  final PdfImageWatermarkPosition position;
  final double marginX; // PDF points.
  final double marginY; // PDF points.
  final bool enabled;

  double get aspectRatio => pixelWidth / pixelHeight;

  PdfImageWatermark copyWith({
    String? assetPath,
    int? pixelWidth,
    int? pixelHeight,
    List<int>? pageNumbers,
    double? relativeSize,
    double? opacity,
    PdfImageWatermarkPosition? position,
    double? marginX,
    double? marginY,
    bool? enabled,
  }) =>
      PdfImageWatermark(
        id: id,
        assetPath: assetPath ?? this.assetPath,
        pixelWidth: pixelWidth ?? this.pixelWidth,
        pixelHeight: pixelHeight ?? this.pixelHeight,
        pageNumbers: pageNumbers ?? this.pageNumbers,
        relativeSize: relativeSize ?? this.relativeSize,
        opacity: opacity ?? this.opacity,
        position: position ?? this.position,
        marginX: marginX ?? this.marginX,
        marginY: marginY ?? this.marginY,
        enabled: enabled ?? this.enabled,
      );
}

String? validatePdfImageWatermark(PdfImageWatermark watermark, int pageCount) {
  if (watermark.id.isEmpty || watermark.assetPath.isEmpty) {
    return 'Choose an image for the watermark.';
  }
  if (watermark.pixelWidth < 1 ||
      watermark.pixelHeight < 1 ||
      watermark.pixelWidth * watermark.pixelHeight > 8 * 1024 * 1024) {
    return 'The watermark image dimensions are invalid.';
  }
  if (watermark.pageNumbers.isEmpty ||
      watermark.pageNumbers.any((page) => page < 1 || page > pageCount)) {
    return 'The selected watermark page range is invalid.';
  }
  if (watermark.pageNumbers.toSet().length != watermark.pageNumbers.length) {
    return 'The watermark page range contains duplicates.';
  }
  if (watermark.relativeSize < .05 || watermark.relativeSize > .8) {
    return 'Choose an image size between 5% and 80%.';
  }
  if (watermark.opacity < .1 || watermark.opacity > 1) {
    return 'Choose opacity from 10% to 100%.';
  }
  if (watermark.marginX < 0 ||
      watermark.marginX > 144 ||
      watermark.marginY < 0 ||
      watermark.marginY > 144) {
    return 'Choose page margins between 0 and 144 points.';
  }
  return null;
}
