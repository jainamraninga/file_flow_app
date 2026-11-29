import 'dart:io';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import '../data/conversion_history_repository.dart';
import '../models/image_format_config.dart';
import '../models/processing_models.dart';
import '../services/image_format_service.dart';
import '../services/image_validation_service.dart';
import 'image_result_screen.dart';

class ImageFormatScreen extends StatefulWidget {
  const ImageFormatScreen({required this.format, super.key});
  final ImageTargetFormat format;
  @override
  State<ImageFormatScreen> createState() => _ImageFormatScreenState();
}

class _ImageFormatScreenState extends State<ImageFormatScreen> {
  final _validator = ImageValidationService();
  final _maxDimension = TextEditingController(text: '');
  final _name = TextEditingController(text: 'Converted images');
  final List<DocumentInput> _images = [];
  int _quality = 90;
  ImageBackground _background = ImageBackground.white;
  bool _selecting = false, _processing = false;
  CancellationToken? _cancel;
  ProcessingProgress? _progress;
  @override
  void dispose() {
    _cancel?.cancel();
    _maxDimension.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    setState(() => _selecting = true);
    try {
      final extensions =
          widget.format == ImageTargetFormat.jpg ? ['png'] : ['jpg', 'jpeg'];
      final files = await FilePicker.pickFiles(
          type: FileType.custom, allowedExtensions: extensions);
      for (final file in files) {
        final path = file.path;
        if (path == null || _images.any((image) => image.path == path)) {
          continue;
        }
        try {
          final ext = path.split('.').last.toLowerCase();
          if (!extensions.contains(ext)) {
            _message(
                'Select only ${extensions.join('/').toUpperCase()} images.');
            continue;
          }
          await _validator.validate(path);
          if (mounted) {
            setState(() => _images.add(DocumentInput(
                path: path, name: file.name, size: File(path).lengthSync())));
          }
        } on ProcessingFailure catch (error) {
          _message('${file.name}: ${error.message}');
        }
      }
    } catch (error) {
      _message('Could not open the image picker: $error');
    } finally {
      if (mounted) setState(() => _selecting = false);
    }
  }

  Future<void> _convert() async {
    final maxDimension = int.tryParse(_maxDimension.text.trim()) ?? 0;
    if (maxDimension != 0 && maxDimension < 64) {
      _message('Resize dimension must be at least 64 pixels.');
      return;
    }
    final token = CancellationToken();
    setState(() {
      _processing = true;
      _cancel = token;
    });
    try {
      final result = await ImageFormatService().convert(
          inputs: _images,
          config: ImageFormatConfig(
              format: widget.format,
              jpegQuality: _quality,
              maxDimension: maxDimension,
              background: _background,
              outputName: _name.text.trim().isEmpty
                  ? 'Converted images'
                  : _name.text.trim()),
          cancellation: token,
          onProgress: (value) {
            if (mounted) setState(() => _progress = value);
          });
      await ConversionHistoryRepository().add(result);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => ImageResultScreen(result: result)));
    } on ProcessingFailure catch (error) {
      _message(error.message);
    } catch (error) {
      _message('Image conversion failed: $error');
    } finally {
      if (mounted) {
        setState(() {
          _processing = false;
          _cancel = null;
          _progress = null;
        });
      }
    }
  }

  void _message(String value) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(value)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          title: Text(widget.format == ImageTargetFormat.jpg
              ? 'PNG to JPG'
              : 'JPG to PNG')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
            child: ListTile(
                leading: const Icon(Icons.image_outlined),
                title: Text(_images.isEmpty
                    ? 'Choose JPG or PNG images'
                    : '${_images.length} images selected'),
                subtitle: const Text('The original image files are preserved.'),
                trailing: OutlinedButton(
                    onPressed: _selecting || _processing ? null : _pickImages,
                    child: Text(_selecting
                        ? 'Opening'
                        : _images.isEmpty
                            ? 'Choose'
                            : 'Add')))),
        if (_images.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (final image in _images)
            Card(
                child: ListTile(
                    leading: Image.file(File(image.path),
                        width: 48, height: 48, fit: BoxFit.cover),
                    title: Text(image.name,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text('${(image.size / 1024).ceil()} KB'),
                    trailing: IconButton(
                        onPressed: _processing
                            ? null
                            : () => setState(() => _images.remove(image)),
                        icon: const Icon(Icons.close)))),
          const SizedBox(height: 10),
          TextField(
              controller: _maxDimension,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: 'Resize longest edge (optional)',
                  suffixText: 'px',
                  helperText:
                      'Leave empty to preserve original dimensions and aspect ratio.')),
          const SizedBox(height: 10),
          if (widget.format == ImageTargetFormat.jpg) ...[
            Text('JPEG quality: $_quality'),
            Slider(
                value: _quality.toDouble(),
                min: 40,
                max: 100,
                divisions: 12,
                onChanged: (value) => setState(() => _quality = value.round())),
            DropdownButtonFormField<ImageBackground>(
                initialValue: _background,
                decoration: const InputDecoration(
                    labelText: 'Background for transparent pixels'),
                items: const [
                  DropdownMenuItem(
                      value: ImageBackground.white, child: Text('White')),
                  DropdownMenuItem(
                      value: ImageBackground.black, child: Text('Black')),
                  DropdownMenuItem(
                      value: ImageBackground.lightGray,
                      child: Text('Light gray'))
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _background = value);
                }),
            const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                    'JPG cannot store transparency. Transparent pixels are filled with the selected background color.')),
          ],
          const SizedBox(height: 10),
          TextField(
              controller: _name,
              decoration:
                  const InputDecoration(labelText: 'Output folder name')),
          const SizedBox(height: 12),
          if (_processing) ...[
            LinearProgressIndicator(value: _progress?.fraction),
            Text(_progress?.message ?? 'Converting images…'),
            TextButton(
                onPressed: () => _cancel?.cancel(), child: const Text('Cancel'))
          ],
          FilledButton.icon(
              onPressed: _processing ? null : _convert,
              icon: const Icon(Icons.transform),
              label: Text(_processing ? 'Converting…' : 'Convert images')),
        ],
      ]));
}
