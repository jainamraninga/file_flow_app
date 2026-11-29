import 'dart:io';
import 'package:share_plus/share_plus.dart';

class FileSharingService {
  Future<void> share(File file, {String? text}) async {
    if (!await file.exists()) {
      throw const FileSystemException(
          'This output file is no longer available.');
    }
    await SharePlus.instance
        .share(ShareParams(files: [XFile(file.path)], text: text));
  }

  Future<void> shareMany(Iterable<File> files, {String? text}) async {
    final existing = <XFile>[];
    for (final file in files) {
      if (await file.exists()) existing.add(XFile(file.path));
    }
    if (existing.isEmpty) {
      throw const FileSystemException(
          'No output images are available to share.');
    }
    await SharePlus.instance.share(ShareParams(files: existing, text: text));
  }
}
