enum PdfImageFormat { jpg, png }

class PdfToImageConfig {
  const PdfToImageConfig(
      {this.format = PdfImageFormat.jpg,
      this.dpi = 150,
      this.jpegQuality = 90,
      this.pages = const [],
      this.outputName = 'PDF pages'});
  final PdfImageFormat format;
  final int dpi;
  final int jpegQuality;

  /// 1-based page numbers. Empty means every page.
  final List<int> pages;
  final String outputName;
}
