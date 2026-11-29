import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final pickedFilesProvider =
    StateNotifierProvider<PickedFilesController, List<PlatformFile>>(
  (ref) => PickedFilesController(),
);

class PickedFilesController extends StateNotifier<List<PlatformFile>> {
  PickedFilesController() : super(const []);

  Future<void> pick() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: [
        'pdf',
        'png',
        'jpg',
        'jpeg',
        'webp',
        'heic',
        'txt',
        'doc',
        'docx',
        'xls',
        'xlsx',
        'ppt',
        'pptx'
      ],
    );
    if (result.isNotEmpty) {
      final merged = [...state];
      for (final file in result) {
        if (!merged.any((item) => item.path == file.path)) merged.add(file);
      }
      state = merged;
    }
  }

  void remove(PlatformFile file) =>
      state = state.where((item) => item.path != file.path).toList();
}
