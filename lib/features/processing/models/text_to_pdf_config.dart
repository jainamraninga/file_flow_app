import 'image_to_pdf_config.dart';

enum TextAlignment { left, center, right, justified }

class TextToPdfConfig {
  const TextToPdfConfig(
      {this.pageSize = PagePreset.a4,
      this.orientation = PageOrientation.portrait,
      this.margins = PageMargins.small,
      this.fontSize = 12,
      this.alignment = TextAlignment.left,
      this.lineSpacing = 1.25,
      this.outputName = 'FileFlow text'});
  final PagePreset pageSize;
  final PageOrientation orientation;
  final PageMargins margins;
  final int fontSize;
  final TextAlignment alignment;
  final double lineSpacing;
  final String outputName;
}
