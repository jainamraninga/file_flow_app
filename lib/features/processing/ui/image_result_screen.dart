import 'dart:io';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../models/processing_models.dart';
import '../services/file_sharing_service.dart';
import '../services/output_file_service.dart';

class ImageResultScreen extends StatefulWidget {
  const ImageResultScreen({required this.result, super.key});
  final ProcessingResult result;
  @override
  State<ImageResultScreen> createState() => _ImageResultScreenState();
}

class _ImageResultScreenState extends State<ImageResultScreen> {
  late final Future<List<File>> _files = _listFiles();
  int _index = 0;
  Future<List<File>> _listFiles() async =>
      (await Directory(widget.result.outputPath)
          .list()
          .where((e) => e is File)
          .cast<File>()
          .toList())
        ..sort((a, b) => a.path.compareTo(b.path));

  Future<void> _share(List<File> files) async {
    try {
      await FileSharingService().shareMany(files);
    } catch (error) {
      if (mounted) _message('Could not share images: $error');
    }
  }

  Future<void> _save(File file) async {
    try {
      final uri = await OutputFileService().export(file,
          mimeType: file.path.toLowerCase().endsWith('.png')
              ? 'image/png'
              : 'image/jpeg');
      if (mounted && uri != null) _message('Saved ${p.basename(file.path)}.');
    } catch (error) {
      if (mounted) _message('Could not save image: $error');
    }
  }

  void _message(String value) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(value)));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.result.outputName), actions: [
          IconButton(
              tooltip: 'Share all images',
              onPressed: () async => _share(await _files),
              icon: const Icon(Icons.share_outlined))
        ]),
        body: FutureBuilder<List<File>>(
            future: _files,
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final files = snapshot.data!;
              if (files.isEmpty) {
                return const Center(child: Text('Output images are missing.'));
              }
              return Column(children: [
                Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                        '${widget.result.pageCount} images  •  ${_formatSize(widget.result.outputBytes)}  •  ${(widget.result.duration.inMilliseconds / 1000).toStringAsFixed(1)} sec')),
                Expanded(
                    child: PageView.builder(
                        itemCount: files.length,
                        onPageChanged: (value) =>
                            setState(() => _index = value),
                        itemBuilder: (context, index) => InteractiveViewer(
                            child: Image.file(files[index],
                                fit: BoxFit.contain,
                                errorBuilder: (_, __, ___) => const Center(
                                    child: Text(
                                        'This image could not be opened.')))))),
                Text(
                    '${_index + 1} / ${files.length}  •  ${p.basename(files[_index].path)}'),
                SafeArea(
                    top: false,
                    child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(children: [
                          Expanded(
                              child: OutlinedButton.icon(
                                  onPressed: () => _share([files[_index]]),
                                  icon: const Icon(Icons.share),
                                  label: const Text('Share this image'))),
                          const SizedBox(width: 12),
                          Expanded(
                              child: FilledButton.icon(
                                  onPressed: () => _save(files[_index]),
                                  icon: const Icon(Icons.save_alt),
                                  label: const Text('Save this image'))),
                        ]))),
              ]);
            }),
      );

  String _formatSize(int bytes) => bytes < 1024 * 1024
      ? '${(bytes / 1024).ceil()} KB'
      : '${(bytes / 1048576).toStringAsFixed(1)} MB';
}
