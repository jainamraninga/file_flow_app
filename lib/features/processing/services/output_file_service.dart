import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class OutputFileService {
  Future<Directory> get workspace async {
    final root = await getTemporaryDirectory();
    final dir = Directory(p.join(root.path, 'fileflow', 'work'));
    await dir.create(recursive: true);
    return dir;
  }

  Future<File> createOutput(String requestedName, String extension) async {
    final root = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(root.path, 'FileFlow'));
    await dir.create(recursive: true);
    final sanitized = p
        .basenameWithoutExtension(requestedName)
        .replaceAll(RegExp(r'[^a-zA-Z0-9 _-]'), '_')
        .trim();
    final stem = sanitized.isEmpty ? 'FileFlow document' : sanitized;
    var candidate = File(p.join(dir.path, '$stem.$extension'));
    var suffix = 1;
    while (await candidate.exists()) {
      candidate = File(p.join(dir.path, '$stem ($suffix).$extension'));
      suffix++;
    }
    return candidate;
  }

  Future<Directory> createOutputDirectory(String requestedName) async {
    final root = await getApplicationDocumentsDirectory();
    final base = Directory(p.join(root.path, 'FileFlow'));
    await base.create(recursive: true);
    final stem = p
        .basename(requestedName)
        .replaceAll(RegExp(r'[^a-zA-Z0-9 _-]'), '_')
        .trim();
    final safeStem = stem.isEmpty ? 'FileFlow output' : stem;
    var candidate = Directory(p.join(base.path, safeStem));
    var suffix = 1;
    while (await candidate.exists()) {
      candidate = Directory(p.join(base.path, '$safeStem ($suffix)'));
      suffix++;
    }
    await candidate.create();
    return candidate;
  }

  Future<Uri?> export(File file, {required String mimeType}) async {
    // The SAF-backed save dialog lets the user choose a destination without broad storage access.
    final bytes = await file.readAsBytes();
    final uri = await FilePicker.saveFile(
        fileName: p.basename(file.path),
        bytes: bytes,
        mimeType: mimeType,
        dialogTitle: 'Save ${p.basename(file.path)}');
    return uri;
  }

  Future<File> rename(File file, String requestedName) async {
    final target = await createOutput(
        requestedName, p.extension(file.path).replaceFirst('.', ''));
    return file.rename(target.path);
  }
}
