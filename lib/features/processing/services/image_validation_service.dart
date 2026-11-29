import 'dart:io';
import 'dart:isolate';
import 'package:image/image.dart' as img;
import '../models/processing_models.dart';

class ImageInfo {
  const ImageInfo({required this.width, required this.height});
  final int width;
  final int height;
}

class ImageValidationService {
  static const supportedExtensions = {'jpg', 'jpeg', 'png'};

  Future<ImageInfo> validate(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      throw ProcessingFailure(
          'File no longer exists: ${file.uri.pathSegments.last}');
    }
    final extension = path.split('.').last.toLowerCase();
    if (!supportedExtensions.contains(extension)) {
      throw const ProcessingFailure(
          'Only JPG, JPEG, and PNG images are supported.');
    }
    try {
      final decoded = await Isolate.run(
          () async => img.decodeImage(await File(path).readAsBytes()));
      if (decoded == null || decoded.width < 1 || decoded.height < 1) {
        throw const FormatException('Image could not be decoded.');
      }
      return ImageInfo(width: decoded.width, height: decoded.height);
    } catch (error) {
      throw ProcessingFailure('This image is damaged or unsupported.', error);
    }
  }
}
