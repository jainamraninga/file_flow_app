// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';

import '../../shared/providers/files_provider.dart';
import '../../shared/widgets/empty_state.dart';

class FilesScreen extends ConsumerWidget {
  const FilesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final files = ref.watch(pickedFilesProvider);
    final controller = ref.read(pickedFilesProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Files'),
        actions: [
          IconButton(onPressed: controller.pick, icon: const Icon(Icons.add)),
        ],
      ),
      body: files.isEmpty
          ? EmptyState(
              icon: Icons.folder_open_outlined,
              title: 'No documents yet',
              message:
                  'Import a PDF or image from your device to see its details here.',
              action: FilledButton.icon(
                onPressed: controller.pick,
                icon: const Icon(Icons.add),
                label: const Text('Choose files'),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                const TextField(
                  decoration: InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Search documents',
                  ),
                ),
                const SizedBox(height: 12),
                for (final file in files)
                  Card(
                    child: ListTile(
                      leading: Icon(_icon(file.extension)),
                      title: Text(
                        file.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${_formatSize(file.lengthSync())}  •  '
                        '${file.extension?.toUpperCase() ?? 'FILE'}',
                      ),
                      trailing: IconButton(
                        onPressed: () => controller.remove(file),
                        icon: const Icon(Icons.close),
                      ),
                      onTap: () => _showMetadata(context, file),
                    ),
                  ),
              ],
            ),
      floatingActionButton: files.isEmpty
          ? null
          : FloatingActionButton(
              onPressed: controller.pick,
              child: const Icon(Icons.add),
            ),
    );
  }

  Future<void> _showMetadata(BuildContext context, PlatformFile file) {
    return showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(file.name, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              Text('Type: ${file.extension ?? 'Unknown'}'),
              Text('Size: ${_formatSize(file.lengthSync())}'),
              Text('Location: ${file.path ?? 'System document provider'}'),
              const SizedBox(height: 12),
              const Text(
                'Preview becomes available when document viewing is implemented.',
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _icon(String? extension) => extension?.toLowerCase() == 'pdf'
      ? Icons.picture_as_pdf_outlined
      : Icons.image_outlined;

  String _formatSize(int? bytes) {
    if (bytes == null) return 'Size unavailable';
    return bytes < 1024 * 1024
        ? '${(bytes / 1024).toStringAsFixed(0)} KB'
        : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
