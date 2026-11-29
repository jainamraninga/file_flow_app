import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart' as pdfrx;
import '../models/processing_models.dart';
import '../models/text_to_pdf_config.dart';
import 'output_file_service.dart';

class TextToPdfService {
  TextToPdfService({OutputFileService? outputFiles})
      : _outputFiles = outputFiles ?? OutputFileService();
  final OutputFileService _outputFiles;

  Future<ProcessingResult> convert(
      {required String text,
      required List<String> inputNames,
      required int inputBytes,
      required TextToPdfConfig config,
      CancellationToken? cancellation,
      ProcessingProgressCallback? onProgress}) async {
    if (text.trim().isEmpty) {
      throw const ProcessingFailure('Enter or import some text first.');
    }
    final token = cancellation ?? CancellationToken();
    token.throwIfCancelled();
    final id =
        '${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 32)}';
    final output = await _outputFiles.createOutput(config.outputName, 'pdf');
    final port = ReceivePort();
    final done = Completer<int>();
    Isolate? isolate;
    var finished = false;
    port.listen((message) {
      if (message is List && message.isNotEmpty) {
        if (message.first == 'result') {
          finished = true;
          done.complete(message[1] as int);
        }
        if (message.first == 'error') {
          finished = true;
          done.completeError(ProcessingFailure(message[1] as String));
        }
        if (message.first == 'progress') {
          onProgress?.call(
              ProcessingProgress(message[1] as int, 1, 'Preparing text PDF'));
        }
      }
    });
    token.onCancel(() {
      if (!finished) {
        isolate?.kill(priority: Isolate.immediate);
        if (!done.isCompleted) {
          done.completeError(const ProcessingFailure('Processing cancelled.'));
        }
      }
    });
    final started = DateTime.now();
    try {
      isolate = await Isolate.spawn(_textPdfWorker, [
        port.sendPort,
        text,
        output.path,
        config.pageSize.name,
        config.orientation.name,
        config.margins.name,
        config.fontSize,
        config.alignment.name,
        config.lineSpacing
      ]);
      if (token.isCancelled) isolate.kill(priority: Isolate.immediate);
      final pages = await done.future;
      if (!await output.exists() || await output.length() < 100) {
        throw const ProcessingFailure(
            'PDF generation did not produce a valid file.');
      }
      final doc = await pdfrx.PdfDocument.openFile(output.path);
      final validPages = doc.pages.length;
      await doc.dispose();
      if (validPages != pages) {
        throw const ProcessingFailure(
            'Generated PDF failed page-count validation.');
      }
      return ProcessingResult(
          operationId: id,
          toolName: 'Text to PDF',
          inputNames: inputNames,
          outputPath: output.path,
          outputName: p.basename(output.path),
          inputBytes: inputBytes,
          outputBytes: await output.length(),
          duration: DateTime.now().difference(started),
          pageCount: pages,
          createdAt: DateTime.now());
    } catch (error) {
      if (await output.exists()) await output.delete();
      if (error is ProcessingFailure) rethrow;
      throw ProcessingFailure(
          'Could not create the PDF. The text may contain unsupported characters.',
          error);
    } finally {
      finished = true;
      isolate?.kill(priority: Isolate.immediate);
      port.close();
    }
  }
}

void _textPdfWorker(List<dynamic> args) async {
  final send = args[0] as SendPort;
  try {
    send.send(['progress', 0]);
    final preset = args[3] as String;
    var width = PdfPageFormat.a4.width, height = PdfPageFormat.a4.height;
    switch (preset) {
      case 'a3':
        width = PdfPageFormat.a3.width;
        height = PdfPageFormat.a3.height;
        break;
      case 'a5':
        width = PdfPageFormat.a5.width;
        height = PdfPageFormat.a5.height;
        break;
      case 'letter':
        width = PdfPageFormat.letter.width;
        height = PdfPageFormat.letter.height;
        break;
      case 'legal':
        width = PdfPageFormat.legal.width;
        height = PdfPageFormat.legal.height;
        break;
    }
    final landscape = args[4] == 'landscape';
    if ((width > height) != landscape) {
      final swap = width;
      width = height;
      height = swap;
    }
    final margin = switch (args[5] as String) {
      'none' => 0.0,
      'small' => 24.0,
      'large' => 48.0,
      _ => 24.0
    };
    final fontSize = args[6] as int;
    final alignment = switch (args[7] as String) {
      'center' => pw.TextAlign.center,
      'right' => pw.TextAlign.right,
      'justified' => pw.TextAlign.justify,
      _ => pw.TextAlign.left
    };
    final style = pw.TextStyle(
        font: pw.Font.helvetica(),
        fontSize: fontSize.toDouble(),
        lineSpacing: fontSize * (args[8] as double));
    final paragraphs = (args[1] as String)
        .replaceAll('\r\n', '\n')
        .split(RegExp(r'\n\s*\n'))
        .map((text) => text.isEmpty ? ' ' : text)
        .toList();
    final document = pw.Document();
    document.addPage(pw.MultiPage(
        pageFormat: PdfPageFormat(width, height, marginAll: 0),
        margin: pw.EdgeInsets.all(margin),
        maxPages: 1000,
        build: (_) => paragraphs
            .map((paragraph) => pw.Paragraph(
                text: paragraph, textAlign: alignment, style: style))
            .toList()));
    final bytes = await document.save();
    await File(args[2] as String).writeAsBytes(bytes, flush: true);
    send.send(['result', document.document.pdfPageList.pages.length]);
  } catch (error) {
    send.send(['error', error.toString()]);
  }
}
