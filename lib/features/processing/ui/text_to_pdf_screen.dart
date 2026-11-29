import 'dart:convert';
import 'dart:io';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import '../data/conversion_history_repository.dart';
import '../models/image_to_pdf_config.dart';
import '../models/processing_models.dart';
import '../models/text_to_pdf_config.dart';
import '../services/text_to_pdf_service.dart';
import 'pdf_result_screen.dart';

class TextToPdfScreen extends StatefulWidget {
  const TextToPdfScreen({super.key});
  @override
  State<TextToPdfScreen> createState() => _TextToPdfScreenState();
}

class _TextToPdfScreenState extends State<TextToPdfScreen> {
  final _text = TextEditingController();
  final _name = TextEditingController(text: 'FileFlow text');
  PagePreset _size = PagePreset.a4;
  PageOrientation _orientation = PageOrientation.portrait;
  PageMargins _margins = PageMargins.small;
  TextAlignment _alignment = TextAlignment.left;
  int _fontSize = 12;
  double _lineSpacing = 1.25;
  String? _sourceName;
  int _sourceBytes = 0;
  bool _processing = false;
  CancellationToken? _cancel;
  @override
  void dispose() {
    _cancel?.cancel();
    _text.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _importText() async {
    try {
      final files = await FilePicker.pickFiles(
          type: FileType.custom, allowedExtensions: ['txt']);
      if (files.isEmpty || files.first.path == null) return;
      final file = File(files.first.path!);
      final text = utf8.decode(await file.readAsBytes(), allowMalformed: false);
      setState(() {
        _text.text = text;
        _sourceName = files.first.name;
        _sourceBytes = file.lengthSync();
      });
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not read this text file: $error')));
      }
    }
  }

  Future<void> _convert() async {
    final token = CancellationToken();
    setState(() {
      _processing = true;
      _cancel = token;
    });
    try {
      final result = await TextToPdfService().convert(
          text: _text.text,
          inputNames:
              _sourceName == null ? const ['Entered text'] : [_sourceName!],
          inputBytes: _sourceBytes,
          config: TextToPdfConfig(
              pageSize: _size,
              orientation: _orientation,
              margins: _margins,
              fontSize: _fontSize,
              alignment: _alignment,
              lineSpacing: _lineSpacing,
              outputName: _name.text.trim().isEmpty
                  ? 'FileFlow text'
                  : _name.text.trim()),
          cancellation: token);
      await ConversionHistoryRepository().add(result);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => PdfResultScreen(result: result)));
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
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Text to PDF')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
          controller: _text,
          minLines: 8,
          maxLines: 18,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
              labelText: 'Text',
              hintText: 'Enter or paste text here',
              border: const OutlineInputBorder(),
              helperText: _sourceName == null
                  ? 'Text stays on this device.'
                  : 'Imported from $_sourceName'),
        ),
        Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
                onPressed: _processing ? null : _importText,
                icon: const Icon(Icons.file_open_outlined),
                label: const Text('Import TXT file'))),
        const SizedBox(height: 10),
        DropdownButtonFormField<PagePreset>(
            initialValue: _size,
            decoration: const InputDecoration(labelText: 'Page size'),
            items: const [
              DropdownMenuItem(value: PagePreset.a4, child: Text('A4')),
              DropdownMenuItem(value: PagePreset.a3, child: Text('A3')),
              DropdownMenuItem(value: PagePreset.a5, child: Text('A5')),
              DropdownMenuItem(value: PagePreset.letter, child: Text('Letter')),
              DropdownMenuItem(value: PagePreset.legal, child: Text('Legal'))
            ],
            onChanged: (value) {
              if (value != null) setState(() => _size = value);
            }),
        const SizedBox(height: 10),
        DropdownButtonFormField<PageOrientation>(
            initialValue: _orientation,
            decoration: const InputDecoration(labelText: 'Orientation'),
            items: const [
              DropdownMenuItem(
                  value: PageOrientation.portrait, child: Text('Portrait')),
              DropdownMenuItem(
                  value: PageOrientation.landscape, child: Text('Landscape'))
            ],
            onChanged: (value) {
              if (value != null) setState(() => _orientation = value);
            }),
        const SizedBox(height: 10),
        DropdownButtonFormField<PageMargins>(
            initialValue: _margins,
            decoration: const InputDecoration(labelText: 'Margins'),
            items: const [
              DropdownMenuItem(value: PageMargins.none, child: Text('None')),
              DropdownMenuItem(value: PageMargins.small, child: Text('Small')),
              DropdownMenuItem(value: PageMargins.large, child: Text('Large'))
            ],
            onChanged: (value) {
              if (value != null) setState(() => _margins = value);
            }),
        const SizedBox(height: 10),
        Text('Font size: $_fontSize pt'),
        Slider(
            value: _fontSize.toDouble(),
            min: 8,
            max: 32,
            divisions: 24,
            onChanged: (value) => setState(() => _fontSize = value.round())),
        DropdownButtonFormField<TextAlignment>(
            initialValue: _alignment,
            decoration: const InputDecoration(labelText: 'Text alignment'),
            items: const [
              DropdownMenuItem(value: TextAlignment.left, child: Text('Left')),
              DropdownMenuItem(
                  value: TextAlignment.center, child: Text('Center')),
              DropdownMenuItem(
                  value: TextAlignment.right, child: Text('Right')),
              DropdownMenuItem(
                  value: TextAlignment.justified, child: Text('Justified'))
            ],
            onChanged: (value) {
              if (value != null) setState(() => _alignment = value);
            }),
        const SizedBox(height: 8),
        Text('Line spacing: ${_lineSpacing.toStringAsFixed(2)}×'),
        Slider(
            value: _lineSpacing,
            min: 1,
            max: 2,
            divisions: 10,
            onChanged: (value) => setState(() => _lineSpacing = value)),
        TextField(
            controller: _name,
            decoration: const InputDecoration(
                labelText: 'Output filename', suffixText: '.pdf')),
        const SizedBox(height: 14),
        if (_processing)
          TextButton(
              onPressed: () => _cancel?.cancel(), child: const Text('Cancel')),
        FilledButton.icon(
            onPressed: _processing ? null : _convert,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: Text(_processing ? 'Creating PDF…' : 'Create PDF')),
        const SizedBox(height: 12),
        const Text(
            'Standard PDF fonts cover common Latin text. Some scripts, symbols, and emoji may not render without an embedded font.'),
      ]));
}
