enum ImageTargetFormat { jpg, png }

enum ImageBackground { white, black, lightGray }

class ImageFormatConfig {
  const ImageFormatConfig(
      {this.format = ImageTargetFormat.jpg,
      this.jpegQuality = 90,
      this.maxDimension = 0,
      this.background = ImageBackground.white,
      this.outputName = 'Converted images'});
  final ImageTargetFormat format;
  final int jpegQuality;

  /// Zero preserves the source dimensions; otherwise the longest edge is limited to this value.
  final int maxDimension;
  final ImageBackground background;
  final String outputName;
}
