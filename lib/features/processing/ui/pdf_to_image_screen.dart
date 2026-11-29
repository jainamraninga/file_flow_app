import 'dart:io';
import 'dart:typed_data';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image/image.dart' as img;
import 'package:pdfrx/pdfrx.dart' as pdfrx;
import '../data/conversion_history_repository.dart';
import '../models/pdf_to_image_config.dart';
import '../models/processing_models.dart';
import '../services/pdf_to_image_service.dart';
import 'image_result_screen.dart';

class PdfToImageScreen extends StatefulWidget {
  const PdfToImageScreen({required this.format, super.key});
  final PdfImageFormat format;
  @override
  State<PdfToImageScreen> createState() => _PdfToImageScreenState();
}

class _PdfToImageScreenState extends State<PdfToImageScreen> {
  final _range = TextEditingController();
  PlatformFile? _pdf;
  int _pageCount = 0, _dpi = 150, _quality = 90;
  Set<int> _selected = {};
  Map<int, List<int>> _thumbnails = {};
  bool _loading = false, _processing = false;
  ProcessingProgress? _progress;
  CancellationToken? _cancel;
  @override
  void dispose() {
    _cancel?.cancel();
    _range.dispose();
    super.dispose();
  }

  Future<void> _pickPdf() async {
    try {
      final files = await FilePicker.pickFiles(
          type: FileType.custom, allowedExtensions: ['pdf']);
      if (files.isEmpty || files.first.path == null) return;
      setState(() {
        _loading = true;
        _pdf = files.first;
        _pageCount = 0;
        _thumbnails = {};
      });
      final document = await pdfrx.PdfDocument.openFile(files.first.path!);
      final count = document.pages.length;
      final thumbs = <int, List<int>>{};
      for (final page in document.pages.take(12)) {
        final raster = await page.render(fullWidth: 110);
        if (raster == null) continue;
        try {
          final decoded = img.Image.fromBytes(
              width: raster.width,
              height: raster.height,
              bytes: raster.pixels.buffer,
              numChannels: 4,
              order: img.ChannelOrder.bgra);
          thumbs[page.pageNumber] = img.encodePng(decoded);
        } finally {
          raster.dispose();
        }
      }
      await document.dispose();
      if (mounted) {
        setState(() {
          _pageCount = count;
          _selected = Set.from(List.generate(count, (i) => i + 1));
          _thumbnails = thumbs;
        });
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'Could not open this PDF. It may be damaged or password protected. $error')));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Set<int> _parsePages() {
    if (_range.text.trim().isEmpty) return _selected;
    final pages = <int>{};
    for (final part in _range.text.split(',')) {
      final range = part.trim().split('-');
      final start = int.tryParse(range.first);
      final end = range.length == 2 ? int.tryParse(range.last) : start;
      if (start == null ||
          end == null ||
          start < 1 ||
          end < start ||
          end > _pageCount) {
        throw const FormatException('Enter pages such as 1, 3-5.');
      }
      pages.addAll(List.generate(end - start + 1, (i) => start + i));
    }
    return pages;
  }

  Future<void> _convert() async {
    final pdf = _pdf;
    if (pdf?.path == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Choose a PDF first.')));
      return;
    }
    late Set<int> pages;
    try {
      pages = _parsePages();
    } on FormatException catch (error) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
      return;
    }
    if (pages.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Select at least one page.')));
      return;
    }
    final token = CancellationToken();
    setState(() {
      _processing = true;
      _cancel = token;
      _progress = ProcessingProgress(0, pages.length, 'Starting');
    });
    try {
      final name = pdf!.name
          .replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), ' pages');
      final result = await PdfToImageService().convert(
          input: DocumentInput(
              path: pdf.path!,
              name: pdf.name,
              size: File(pdf.path!).lengthSync()),
          config: PdfToImageConfig(
              format: widget.format,
              dpi: _dpi,
              jpegQuality: _quality,
              pages: pages.toList()..sort(),
              outputName: name),
          cancellation: token,
          onProgress: (value) {
            if (mounted) setState(() => _progress = value);
          });
      await ConversionHistoryRepository().add(result);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => ImageResultScreen(result: result)));
    } on ProcessingFailure catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Conversion failed: $error')));
      }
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

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          title: Text(
              'PDF to ${widget.format == PdfImageFormat.jpg ? 'JPG' : 'PNG'}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
            child: ListTile(
                leading: const Icon(Icons.picture_as_pdf_outlined),
                title: Text(_pdf?.name ?? 'Select a PDF'),
                subtitle: Text(_pdf == null
                    ? 'PDF pages will be exported as individual images.'
                    : '$_pageCount pages  •  ${_formatBytes(File(_pdf!.path!).lengthSync())}'),
                trailing: OutlinedButton(
                    onPressed: _loading || _processing ? null : _pickPdf,
                    child: Text(_loading ? 'Loading' : 'Choose')))),
        if (_pageCount > 0) ...[
          const SizedBox(height: 10),
          Text('Pages', style: Theme.of(context).textTheme.titleMedium),
          const Text(
              'Tap a thumbnail to include or exclude that page. You can also enter a page range.'),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final entry in _thumbnails.entries)
              InkWell(
                  onTap: () => setState(() {
                        if (_selected.contains(entry.key)) {
                          _selected.remove(entry.key);
                        } else {
                          _selected.add(entry.key);
                        }
                        _range.clear();
                      }),
                  child: Stack(alignment: Alignment.bottomCenter, children: [
                    Container(
                        decoration: BoxDecoration(
                            border: Border.all(
                                color: _selected.contains(entry.key)
                                    ? Theme.of(context).colorScheme.primary
                                    : Colors.transparent,
                                width: 3)),
                        child: Image.memory(Uint8List.fromList(entry.value),
                            width: 98, height: 136, fit: BoxFit.contain)),
                    Container(
                        width: 98,
                        color: Colors.black54,
                        padding: const EdgeInsets.all(2),
                        child: Text('Page ${entry.key}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white)))
                  ]))
          ]),
          const SizedBox(height: 10),
          TextField(
              controller: _range,
              keyboardType: TextInputType.text,
              decoration: const InputDecoration(
                  labelText: 'Page range (optional)',
                  hintText: '1, 3-5',
                  helperText:
                      'Leave empty to use the selected thumbnails / all pages')),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
              initialValue: _dpi,
              decoration: const InputDecoration(labelText: 'Resolution'),
              items: const [72, 150, 300, 600]
                  .map((value) =>
                      DropdownMenuItem(value: value, child: Text('$value DPI')))
                  .toList(),
              onChanged: (value) {
                if (value != null) setState(() => _dpi = value);
              }),
          if (widget.format == PdfImageFormat.jpg) ...[
            const SizedBox(height: 12),
            Text('JPEG quality: $_quality'),
            Slider(
                value: _quality.toDouble(),
                min: 40,
                max: 100,
                divisions: 12,
                onChanged: (value) => setState(() => _quality = value.round()))
          ],
          const SizedBox(height: 12),
          if (_processing) ...[
            LinearProgressIndicator(value: _progress?.fraction),
            Text(_progress?.message ?? 'Rendering pages…'),
            TextButton(
                onPressed: () => _cancel?.cancel(), child: const Text('Cancel'))
          ],
          FilledButton.icon(
              onPressed: _processing ? null : _convert,
              icon: const Icon(Icons.image_outlined),
              label:
                  Text(_processing ? 'Rendering…' : 'Convert selected pages')),
        ],
      ]));

  String _formatBytes(int value) => value < 1024 * 1024
      ? '${(value / 1024).ceil()} KB'
      : '${(value / 1048576).toStringAsFixed(1)} MB';
}
