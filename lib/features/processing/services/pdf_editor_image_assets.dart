import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

class ValidatedEditorImage {
  const ValidatedEditorImage(
      {required this.path,
      required this.width,
      required this.height,
      required this.bytes,
      required this.format});
  final String path;
  final int width, height, bytes;
  final String format;
  double get aspectRatio => width / height;
}

/// Owns bounded temporary image copies for one editor session. Undo snapshots
/// reference paths, so image data is never duplicated in the history stack.
class PdfEditorImageAssets {
  static const maxFileBytes = 12 * 1024 * 1024;
  static const maxPixels = 8 * 1024 * 1024;
  static const maxSessionDecodedBytes = 64 * 1024 * 1024;
  static const maxSessionFilesBytes = 48 * 1024 * 1024;

  Directory? _directory;
  int _decodedBytes = 0;
  int _fileBytes = 0;
  final Map<String, (int, int)> _assets = {};

  Future<ValidatedEditorImage> importFile(String sourcePath) async {
    final source = File(sourcePath);
    if (!await source.exists()) {
      throw const FormatException('The selected image is no longer available.');
    }
    final length = await source.length();
    if (length <= 0 || length > maxFileBytes) {
      throw const FormatException('Choose an image no larger than 12 MB.');
    }
    if (_fileBytes + length > maxSessionFilesBytes) {
      throw const FormatException(
          'Images in this editing session may use up to 48 MB of file storage.');
    }

    // File-size limits are checked before reading. Decode guards are also
    // configured before any full-resolution pixel buffer is allocated.
    final bytes = await source.readAsBytes();
    final Uint8List data = Uint8List.fromList(bytes);
    img.Decoder decoder;
    final png = img.PngDecoder(maxPixels: maxPixels);
    final jpeg = img.JpegDecoder(maxPixels: maxPixels);
    if (png.isValidFile(data)) {
      decoder = png;
    } else if (jpeg.isValidFile(data)) {
      decoder = jpeg;
    } else {
      throw const FormatException(
          'Only valid PNG and JPEG images are supported.');
    }
    final img.DecodeInfo? info;
    try {
      info = decoder.startDecode(data);
    } on img.ImageException {
      throw const FormatException(
          'This image is damaged or cannot be decoded.');
    }
    if (info == null ||
        info.width < 1 ||
        info.height < 1 ||
        info.width * info.height > maxPixels) {
      throw const FormatException(
          'This image is damaged or exceeds the 8 megapixel limit.');
    }
    final estimatedDecodedBytes = info.width * info.height * 4;
    if (_decodedBytes + estimatedDecodedBytes > maxSessionDecodedBytes) {
      throw const FormatException(
          'Imported images exceed the 64 MB decoded session limit. Remove an image or choose smaller files.');
    }
    final img.Image? decoded;
    try {
      decoded = decoder.decode(data);
    } on img.ImageException {
      throw const FormatException(
          'This image is damaged or cannot be decoded.');
    }
    if (decoded == null) {
      throw const FormatException(
          'This image is damaged or cannot be decoded.');
    }
    final width = decoded.width;
    final height = decoded.height;
    final decodedBytes = width * height * 4;
    if (_decodedBytes + decodedBytes > maxSessionDecodedBytes) {
      decoded.clear();
      throw const FormatException(
          'Imported images exceed the 64 MB decoded session limit. Remove an image or choose smaller files.');
    }

    // The image package exposes EXIF orientation after decode. The PDF stamp
    // writer consumes raster pixels, so normalize non-default JPEG orientation
    // into pixel data before handing it to the writer.
    Uint8List normalized = data;
    var outWidth = width;
    var outHeight = height;
    if (decoder is img.JpegDecoder &&
        decoded.exif.imageIfd.orientation != null &&
        decoded.exif.imageIfd.orientation != 1) {
      final oriented = img.bakeOrientation(decoded);
      normalized = Uint8List.fromList(img.encodeJpg(oriented, quality: 95));
      outWidth = oriented.width;
      outHeight = oriented.height;
    }
    decoded.clear();
    final dir = _directory ??=
        await Directory.systemTemp.createTemp('fileflow-pdf-editor-');
    final extension = decoder is img.PngDecoder ? '.png' : '.jpg';
    final path =
        p.join(dir.path, '${DateTime.now().microsecondsSinceEpoch}$extension');
    await File(path).writeAsBytes(normalized, flush: true);
    _fileBytes += normalized.length;
    _decodedBytes += outWidth * outHeight * 4;
    _assets[path] = (outWidth * outHeight * 4, normalized.length);
    return ValidatedEditorImage(
        path: path,
        width: outWidth,
        height: outHeight,
        bytes: normalized.length,
        format: extension == '.png' ? 'PNG' : 'JPEG');
  }

  Future<void> release(String path) async {
    final size = _assets.remove(path);
    if (size != null) {
      _decodedBytes -= size.$1;
      _fileBytes -= size.$2;
    }
    final file = File(path);
    if (await file.exists()) await file.delete();
  }

  Future<void> dispose() async {
    final dir = _directory;
    _directory = null;
    _decodedBytes = 0;
    _fileBytes = 0;
    _assets.clear();
    if (dir != null && await dir.exists()) await dir.delete(recursive: true);
  }
}
