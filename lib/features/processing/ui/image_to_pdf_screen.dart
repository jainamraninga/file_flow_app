import 'dart:io';
import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import '../data/conversion_history_repository.dart';
import '../models/image_to_pdf_config.dart';
import '../models/processing_models.dart';
import '../services/image_to_pdf_service.dart';
import '../services/image_validation_service.dart';
import 'pdf_result_screen.dart';

class _SelectedImage {
  const _SelectedImage(
      this.path, this.name, this.bytes, this.width, this.height,
      {this.rotation = 0});
  final String path, name;
  final int bytes, width, height, rotation;
  _SelectedImage rotated() => _SelectedImage(path, name, bytes, width, height,
      rotation: (rotation + 90) % 360);
}

class ImageToPdfScreen extends StatefulWidget {
  const ImageToPdfScreen({super.key});
  @override
  State<ImageToPdfScreen> createState() => _ImageToPdfScreenState();
}

class _ImageToPdfScreenState extends State<ImageToPdfScreen> {
  final _validator = ImageValidationService();
  final _name = TextEditingController(text: 'FileFlow images');
  final _width = TextEditingController(text: '595');
  final _height = TextEditingController(text: '842');
  final _margin = TextEditingController(text: '24');
  final List<_SelectedImage> _images = [];
  ImageToPdfConfig _config = const ImageToPdfConfig();
  bool _selecting = false, _processing = false;
  ProcessingProgress? _progress;
  CancellationToken? _cancellation;

  @override
  void dispose() {
    _cancellation?.cancel();
    _name.dispose();
    _width.dispose();
    _height.dispose();
    _margin.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    setState(() => _selecting = true);
    try {
      final files = await FilePicker.pickFiles(
          type: FileType.custom, allowedExtensions: ['jpg', 'jpeg', 'png']);
      for (final file in files) {
        final path = file.path;
        if (path == null) {
          _toast('This selected image is not available as a local file.');
          continue;
        }
        if (_images.any((image) => image.path == path)) {
          continue;
        }
        try {
          final info = await _validator.validate(path);
          if (mounted) {
            setState(() => _images.add(_SelectedImage(path, file.name,
                File(path).lengthSync(), info.width, info.height)));
          }
        } on ProcessingFailure catch (error) {
          _toast('${file.name}: ${error.message}');
        }
      }
    } catch (error) {
      _toast('Could not open the image picker: $error');
    } finally {
      if (mounted) setState(() => _selecting = false);
    }
  }

  void _toast(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  void _updateConfig(ImageToPdfConfig value) => setState(() => _config = value);
  String _size(int bytes) => bytes < 1024 * 1024
      ? '${(bytes / 1024).ceil()} KB'
      : '${(bytes / 1048576).toStringAsFixed(1)} MB';

  Future<void> _convert() async {
    if (_images.isEmpty) {
      _toast('Choose at least one JPG or PNG image.');
      return;
    }
    final width = double.tryParse(_width.text.trim()) ?? _config.customWidth;
    final height = double.tryParse(_height.text.trim()) ?? _config.customHeight;
    final margin = double.tryParse(_margin.text.trim()) ?? _config.customMargin;
    if (_config.pagePreset == PagePreset.custom &&
        (width < 72 || height < 72 || width > 14400 || height > 14400)) {
      _toast('Custom page dimensions must be between 72 and 14,400 points.');
      return;
    }
    final config = _config.copyWith(
        outputName:
            _name.text.trim().isEmpty ? 'FileFlow images' : _name.text.trim(),
        customWidth: width,
        customHeight: height,
        customMargin: margin);
    final token = CancellationToken();
    setState(() {
      _processing = true;
      _progress = ProcessingProgress(0, _images.length, 'Starting conversion');
      _cancellation = token;
    });
    try {
      final result = await ImageToPdfService().convert(
          inputs: _images
              .map((image) => DocumentInput(
                  path: image.path, name: image.name, size: image.bytes))
              .toList(),
          config: config,
          rotations: _images.map((image) => image.rotation).toList(),
          cancellation: token,
          onProgress: (progress) {
            if (mounted) setState(() => _progress = progress);
          });
      await ConversionHistoryRepository().add(result);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => PdfResultScreen(result: result)));
    } on ProcessingFailure catch (error) {
      _toast(error.message);
    } catch (error) {
      _toast('Conversion failed: $error');
    } finally {
      if (mounted) {
        setState(() {
          _processing = false;
          _progress = null;
          _cancellation = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Image to PDF')),
        body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              Text('Choose images',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              if (_images.isEmpty)
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(children: [
                          const Icon(Icons.add_photo_alternate_outlined,
                              size: 40),
                          const SizedBox(height: 8),
                          const Text(
                              'Add JPG or PNG images. Each image becomes one PDF page.'),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                              onPressed: _selecting ? null : _pickImages,
                              icon: const Icon(Icons.add),
                              label: Text(_selecting
                                  ? 'Opening picker…'
                                  : 'Choose images')),
                        ])))
              else ...[
                ReorderableListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _images.length,
                    onReorderItem: (oldIndex, newIndex) => setState(() {
                          final image = _images.removeAt(oldIndex);
                          _images.insert(newIndex, image);
                        }),
                    itemBuilder: (context, index) {
                      final image = _images[index];
                      return Card(
                          key: ValueKey('${image.path}-$index'),
                          child: ListTile(
                            leading: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.file(File(image.path),
                                    width: 52,
                                    height: 52,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) =>
                                        const SizedBox(
                                            width: 52,
                                            height: 52,
                                            child: Icon(
                                                Icons.broken_image_outlined)))),
                            title: Text(image.name,
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(
                                '${image.width} × ${image.height}  •  ${_size(image.bytes)}${image.rotation == 0 ? '' : '  •  ${image.rotation}°'}'),
                            trailing: PopupMenuButton<String>(
                                onSelected: (value) => setState(() {
                                      if (value == 'rotate') {
                                        _images[index] = image.rotated();
                                      }
                                      if (value == 'remove') {
                                        _images.removeAt(index);
                                      }
                                    }),
                                itemBuilder: (_) => const [
                                      PopupMenuItem(
                                          value: 'rotate',
                                          child: Text('Rotate 90°')),
                                      PopupMenuItem(
                                          value: 'remove',
                                          child: Text('Remove'))
                                    ]),
                          ));
                    }),
                Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                        onPressed: _selecting ? null : _pickImages,
                        icon: const Icon(Icons.add),
                        label: const Text('Add more images'))),
              ],
              const SizedBox(height: 12),
              Text('PDF options',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              DropdownButtonFormField<PagePreset>(
                  initialValue: _config.pagePreset,
                  decoration: const InputDecoration(labelText: 'Page size'),
                  items: const [
                    DropdownMenuItem(value: PagePreset.a4, child: Text('A4')),
                    DropdownMenuItem(value: PagePreset.a3, child: Text('A3')),
                    DropdownMenuItem(value: PagePreset.a5, child: Text('A5')),
                    DropdownMenuItem(
                        value: PagePreset.letter, child: Text('Letter')),
                    DropdownMenuItem(
                        value: PagePreset.legal, child: Text('Legal')),
                    DropdownMenuItem(
                        value: PagePreset.original,
                        child: Text('Original image dimensions')),
                    DropdownMenuItem(
                        value: PagePreset.custom, child: Text('Custom'))
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      _updateConfig(_config.copyWith(pagePreset: v));
                    }
                  }),
              if (_config.pagePreset == PagePreset.custom)
                Row(children: [
                  Expanded(child: _field(_width, 'Width (pt)')),
                  const SizedBox(width: 8),
                  Expanded(child: _field(_height, 'Height (pt)'))
                ]),
              const SizedBox(height: 10),
              DropdownButtonFormField<PageOrientation>(
                  initialValue: _config.orientation,
                  decoration: const InputDecoration(labelText: 'Orientation'),
                  items: const [
                    DropdownMenuItem(
                        value: PageOrientation.automatic,
                        child: Text('Automatic per image')),
                    DropdownMenuItem(
                        value: PageOrientation.portrait,
                        child: Text('Portrait')),
                    DropdownMenuItem(
                        value: PageOrientation.landscape,
                        child: Text('Landscape'))
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      _updateConfig(_config.copyWith(orientation: v));
                    }
                  }),
              const SizedBox(height: 10),
              DropdownButtonFormField<PageMargins>(
                  initialValue: _config.margins,
                  decoration: const InputDecoration(labelText: 'Margins'),
                  items: const [
                    DropdownMenuItem(
                        value: PageMargins.none, child: Text('None')),
                    DropdownMenuItem(
                        value: PageMargins.small, child: Text('Small')),
                    DropdownMenuItem(
                        value: PageMargins.large, child: Text('Large')),
                    DropdownMenuItem(
                        value: PageMargins.custom, child: Text('Custom'))
                  ],
                  onChanged: (v) {
                    if (v != null) _updateConfig(_config.copyWith(margins: v));
                  }),
              if (_config.margins == PageMargins.custom)
                _field(_margin, 'Custom margin (pt)'),
              const SizedBox(height: 10),
              DropdownButtonFormField<ImagePlacement>(
                  initialValue: _config.placement,
                  decoration:
                      const InputDecoration(labelText: 'Image placement'),
                  items: const [
                    DropdownMenuItem(
                        value: ImagePlacement.fit,
                        child: Text('Fit, preserve aspect ratio')),
                    DropdownMenuItem(
                        value: ImagePlacement.fill,
                        child: Text('Fill page (may crop edges)'))
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      _updateConfig(_config.copyWith(placement: v));
                    }
                  }),
              const SizedBox(height: 10),
              Text(
                  'JPEG quality: ${_config.quality} (PNG keeps original quality)'),
              Slider(
                  value: _config.quality.toDouble(),
                  min: 40,
                  max: 100,
                  divisions: 12,
                  label: '${_config.quality}',
                  onChanged: (v) =>
                      _updateConfig(_config.copyWith(quality: v.round()))),
              _field(_name, 'Output filename', suffix: '.pdf'),
              const SizedBox(height: 14),
              if (_processing)
                Column(children: [
                  LinearProgressIndicator(value: _progress?.fraction),
                  const SizedBox(height: 6),
                  Text(_progress?.message ?? 'Preparing…'),
                  TextButton(
                      onPressed: () => _cancellation?.cancel(),
                      child: const Text('Cancel'))
                ]),
              FilledButton.icon(
                  onPressed: _processing || _selecting ? null : _convert,
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  label: Text(_processing ? 'Creating PDF…' : 'Create PDF')),
              const SizedBox(height: 10),
              const Text(
                  'Files remain on this device. Original images are never modified.',
                  textAlign: TextAlign.center),
            ]),
      );

  Widget _field(TextEditingController controller, String label,
          {String? suffix}) =>
      Padding(
          padding: const EdgeInsets.only(top: 10),
          child: TextField(
              controller: controller,
              decoration:
                  InputDecoration(labelText: label, suffixText: suffix)));
}
