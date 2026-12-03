import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

typedef OutputDirectoryProvider = Future<Directory> Function();

class OutputFileService {
  OutputFileService({OutputDirectoryProvider? documentsDirectory})
      : _documentsDirectory = documentsDirectory;

  final OutputDirectoryProvider? _documentsDirectory;

  static final Map<String, int> _directoryReservations = {};

  Future<Directory> get workspace async {
    final root = await getTemporaryDirectory();
    final dir = Directory(p.join(root.path, 'fileflow', 'work'));
    await dir.create(recursive: true);
    return dir;
  }

  Future<File> createOutput(String requestedName, String extension) async {
    final root =
        await (_documentsDirectory ?? getApplicationDocumentsDirectory)();
    final dir = Directory(p.join(root.path, 'FileFlow'));
    await dir.create(recursive: true);
    final sanitized = p
        .basenameWithoutExtension(requestedName)
        .replaceAll(RegExp(r'[^a-zA-Z0-9 _-]'), '_')
        .trim();
    final stem = sanitized.isEmpty ? 'FileFlow document' : sanitized;
    for (var suffix = 0;; suffix++) {
      final suffixText = suffix == 0 ? '' : ' ($suffix)';
      final candidate = File(p.join(dir.path, '$stem$suffixText.$extension'));
      try {
        // Reserve the path atomically. The engine opens this empty placeholder
        // for writing after this method returns; two overlapping operations
        // can no longer select and truncate the same output name.
        return await candidate.create(exclusive: true);
      } on FileSystemException {
        if (!await candidate.exists()) rethrow;
      }
    }
  }

  Future<Directory> createOutputDirectory(String requestedName) async {
    final root =
        await (_documentsDirectory ?? getApplicationDocumentsDirectory)();
    final base = Directory(p.join(root.path, 'FileFlow'));
    await base.create(recursive: true);
    final stem = p
        .basename(requestedName)
        .replaceAll(RegExp(r'[^a-zA-Z0-9 _-]'), '_')
        .trim();
    final safeStem = stem.isEmpty ? 'FileFlow output' : stem;
    // Directory.create succeeds when the path already exists, so a plain
    // check-then-create loop is racy. Reserve a distinct name synchronously
    // within this app process before the first await in the loop.
    final reservationKey = p.join(base.path, safeStem);
    final reservation = _directoryReservations[reservationKey] ?? 0;
    _directoryReservations[reservationKey] = reservation + 1;
    for (var suffix = reservation;; suffix++) {
      final suffixText = suffix == 0 ? '' : ' ($suffix)';
      final candidate = Directory(p.join(base.path, '$safeStem$suffixText'));
      if (await candidate.exists()) continue;
      try {
        return await candidate.create(recursive: false);
      } on FileSystemException {
        if (!await candidate.exists()) rethrow;
      }
    }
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
