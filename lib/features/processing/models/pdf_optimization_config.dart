import 'package:pdf_manipulator/pdf_manipulator.dart';

enum PdfCompressionPreset { lossless, highQuality, recommended, extreme }

extension PdfCompressionPresetPolicy on PdfCompressionPreset {
  String get label => switch (this) {
        PdfCompressionPreset.lossless => 'Lossless',
        PdfCompressionPreset.highQuality => 'High quality',
        PdfCompressionPreset.recommended => 'Recommended',
        PdfCompressionPreset.extreme => 'Extreme',
      };

  String get description => switch (this) {
        PdfCompressionPreset.lossless =>
          'Optimize supported streams and images without lossy image changes.',
        PdfCompressionPreset.highQuality =>
          'Target 300 DPI images at JPEG quality 90.',
        PdfCompressionPreset.recommended =>
          'Target 150 DPI images at JPEG quality 75.',
        PdfCompressionPreset.extreme =>
          'Target 96 DPI images at JPEG quality 45; image detail may be reduced.',
      };

  PdfImagePolicy get policy => switch (this) {
        PdfCompressionPreset.lossless => PdfImagePolicy.lossless,
        PdfCompressionPreset.highQuality => const PdfImagePolicy(
            colorPpi: 300,
            grayPpi: 300,
            bilevelPpi: 1200,
            jpegQuality: 90,
            allowLossy: true,
            minSavingsRatio: 0.10,
            chromaSubsampling: PdfChromaSubsampling.full),
        PdfCompressionPreset.recommended => PdfImagePolicy.ebook,
        PdfCompressionPreset.extreme => const PdfImagePolicy(
            colorPpi: 96,
            grayPpi: 96,
            bilevelPpi: 300,
            jpegQuality: 45,
            allowLossy: true,
            minSavingsRatio: 0.10,
            recompressJpeg: true,
            convertCmykToRgb: true),
      };
}

class PdfAnalysis {
  const PdfAnalysis(
      {required this.info,
      required this.pages,
      required this.signatures,
      required this.imageCount,
      required this.annotations,
      required this.formFields,
      required this.pageText});
  final PdfDocumentInfo info;
  final List<PdfPageInfo> pages;
  final List<PdfSignatureInfo> signatures;
  final int imageCount;
  final int annotations;
  final int formFields;
  final List<String> pageText;
}
