enum PagePreset { a4, a3, a5, letter, legal, original, custom }

enum PageOrientation { automatic, portrait, landscape }

enum PageMargins { none, small, large, custom }

enum ImagePlacement { fit, fill }

class ImageToPdfConfig {
  const ImageToPdfConfig(
      {this.pagePreset = PagePreset.a4,
      this.orientation = PageOrientation.automatic,
      this.margins = PageMargins.small,
      this.placement = ImagePlacement.fit,
      this.quality = 85,
      this.outputName = 'FileFlow images',
      this.customWidth = 595,
      this.customHeight = 842,
      this.customMargin = 24});
  final PagePreset pagePreset;
  final PageOrientation orientation;
  final PageMargins margins;
  final ImagePlacement placement;
  final int quality;
  final String outputName;
  final double customWidth;
  final double customHeight;
  final double customMargin;

  ImageToPdfConfig copyWith(
          {PagePreset? pagePreset,
          PageOrientation? orientation,
          PageMargins? margins,
          ImagePlacement? placement,
          int? quality,
          String? outputName,
          double? customWidth,
          double? customHeight,
          double? customMargin}) =>
      ImageToPdfConfig(
          pagePreset: pagePreset ?? this.pagePreset,
          orientation: orientation ?? this.orientation,
          margins: margins ?? this.margins,
          placement: placement ?? this.placement,
          quality: quality ?? this.quality,
          outputName: outputName ?? this.outputName,
          customWidth: customWidth ?? this.customWidth,
          customHeight: customHeight ?? this.customHeight,
          customMargin: customMargin ?? this.customMargin);
}
