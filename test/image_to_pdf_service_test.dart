import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:pdfrx/pdfrx.dart';
import 'package:fileflow/features/processing/models/image_to_pdf_config.dart';
import 'package:fileflow/features/processing/models/processing_models.dart';
import 'package:fileflow/features/processing/services/image_to_pdf_service.dart';
import 'package:fileflow/features/processing/services/pdf_to_image_service.dart';
import 'package:fileflow/features/processing/services/output_file_service.dart';
import 'package:fileflow/features/processing/models/pdf_to_image_config.dart';

import 'package:fileflow/features/processing/models/image_format_config.dart';
import 'package:fileflow/features/processing/models/text_to_pdf_config.dart';
import 'package:fileflow/features/processing/services/image_format_service.dart';
import 'package:fileflow/features/processing/services/text_to_pdf_service.dart';

class _TestOutputFiles extends OutputFileService {
  _TestOutputFiles(this.root);
  final Directory root;
  @override
  Future<File> createOutput(String name, String extension) async {
    var file = File('${root.path}/$name.$extension');
    var index = 1;
    while (await file.exists()) {
      file = File('${root.path}/$name ($index).$extension');
      index++;
    }
    return file;
  }

  @override
  Future<Directory> createOutputDirectory(String name) async {
    final directory = Directory(
        '${root.path}/$name-${DateTime.now().microsecondsSinceEpoch}');
    return directory.create();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late List<DocumentInput> inputs;

  setUpAll(() {
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            channel, (_) async => Directory.systemTemp.path);
  });

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fileflow-pdf-test-');
    inputs = [];
    for (var index = 0; index < 2; index++) {
      final image = img.Image(width: 40 + index * 10, height: 24);
      img.fill(image, color: img.ColorRgb8(index == 0 ? 240 : 30, 40, 180));
      final file = File('${root.path}/source_$index.png');
      await file.writeAsBytes(img.encodePng(image));
      inputs.add(DocumentInput(
          path: file.path,
          name: file.uri.pathSegments.last,
          size: await file.length()));
    }
  });

  tearDown(() async {
    await root.delete(recursive: true);
  });

  test('creates a valid single-image PDF that PDFium can reopen and render',
      () async {
    await pdfrxFlutterInitialize();
    final service = ImageToPdfService(outputFiles: _TestOutputFiles(root));
    final result = await service
        .convert(inputs: [inputs.first], config: const ImageToPdfConfig());
    expect(result.pageCount, 1);
    expect(result.outputBytes, greaterThan(100));
    final document = await PdfDocument.openFile(result.outputPath);
    expect(document.pages.length, 1);
    final page = document.pages.first;
    final rendered = await page.render(fullWidth: 240);
    expect(rendered, isNotNull);
    rendered?.dispose();
    await document.dispose();
  });

  test(
      'keeps selected order, creates one page per input, and avoids filename collisions',
      () async {
    final service = ImageToPdfService(outputFiles: _TestOutputFiles(root));
    final first = await service.convert(
        inputs: inputs, config: const ImageToPdfConfig(outputName: 'ordered'));
    final second = await service.convert(
        inputs: inputs.reversed.toList(),
        config: const ImageToPdfConfig(outputName: 'ordered'));
    expect(first.pageCount, 2);
    expect(second.pageCount, 2);
    expect(first.outputName, 'ordered.pdf');
    expect(second.outputName, 'ordered (1).pdf');
    final document = await PdfDocument.openFile(first.outputPath);
    expect(document.pages.length, 2);
    expect(
        document.pages.first.width, greaterThan(document.pages.first.height));
    final firstImage = await document.pages.first.render(fullWidth: 120);
    expect(firstImage, isNotNull);
    final firstCenter =
        ((firstImage!.height ~/ 2) * firstImage.width + firstImage.width ~/ 2) *
            4;
    expect(firstImage.pixels[firstCenter + 2],
        greaterThan(firstImage.pixels[firstCenter]));
    firstImage.dispose();
    await document.dispose();
    final reversedDocument = await PdfDocument.openFile(second.outputPath);
    final reversedFirst =
        await reversedDocument.pages.first.render(fullWidth: 120);
    final reversedCenter = ((reversedFirst!.height ~/ 2) * reversedFirst.width +
            reversedFirst.width ~/ 2) *
        4;
    expect(reversedFirst.pixels[reversedCenter + 2],
        lessThan(reversedFirst.pixels[reversedCenter]));
    reversedFirst.dispose();
    await reversedDocument.dispose();
  });

  test('rejects empty and missing input without creating output', () async {
    final service = ImageToPdfService(outputFiles: _TestOutputFiles(root));
    await expectLater(
        service.convert(inputs: [], config: const ImageToPdfConfig()),
        throwsA(isA<ProcessingFailure>()));
    await expectLater(
        service.convert(inputs: [
          DocumentInput(
              path: '${root.path}/missing.png', name: 'missing.png', size: 0)
        ], config: const ImageToPdfConfig()),
        throwsA(isA<ProcessingFailure>()));
  });

  test('renders selected PDF pages into JPG and PNG output files', () async {
    await pdfrxFlutterInitialize();
    final outputFiles = _TestOutputFiles(root);
    final pdf = await ImageToPdfService(outputFiles: outputFiles).convert(
      inputs: inputs,
      config: const ImageToPdfConfig(outputName: 'render source'),
    );
    final source = DocumentInput(
        path: pdf.outputPath, name: pdf.outputName, size: pdf.outputBytes);
    final jpg = await PdfToImageService(outputFiles: outputFiles).convert(
      input: source,
      config: const PdfToImageConfig(
          format: PdfImageFormat.jpg, dpi: 72, pages: [2]),
    );
    expect(jpg.pageCount, 1);
    final jpgFiles =
        Directory(jpg.outputPath).listSync().whereType<File>().toList();
    expect(jpgFiles, hasLength(1));
    expect(jpgFiles.single.path.endsWith('page-002.jpg'), isTrue);
    expect(img.decodeImage(await jpgFiles.single.readAsBytes()), isNotNull);

    final png = await PdfToImageService(outputFiles: outputFiles).convert(
      input: source,
      config: const PdfToImageConfig(format: PdfImageFormat.png, dpi: 72),
    );
    expect(
        Directory(png.outputPath).listSync().whereType<File>(), hasLength(2));
    expect(
        Directory(png.outputPath)
            .listSync()
            .whereType<File>()
            .every((file) => file.path.endsWith('.png')),
        isTrue);
  });

  test('converts PNG to JPG and JPG to PNG without modifying original images',
      () async {
    final outputFiles = _TestOutputFiles(root);
    final originalBytes = await File(inputs.first.path).readAsBytes();
    final jpg = await ImageFormatService(outputFiles: outputFiles).convert(
      inputs: [inputs.first],
      config: const ImageFormatConfig(
          format: ImageTargetFormat.jpg, maxDimension: 20),
    );
    final jpgFile =
        Directory(jpg.outputPath).listSync().whereType<File>().single;
    final jpgImage = img.decodeImage(await jpgFile.readAsBytes());
    expect(jpgImage?.width, 20);
    expect(jpgImage?.height, 12);
    expect(await File(inputs.first.path).readAsBytes(), originalBytes);

    final png = await ImageFormatService(outputFiles: outputFiles).convert(
      inputs: [
        DocumentInput(
            path: jpgFile.path,
            name: 'source.jpg',
            size: await jpgFile.length())
      ],
      config: const ImageFormatConfig(format: ImageTargetFormat.png),
    );
    final pngFile =
        Directory(png.outputPath).listSync().whereType<File>().single;
    expect(pngFile.path.endsWith('.png'), isTrue);
    expect(img.decodeImage(await pngFile.readAsBytes()), isNotNull);
  });

  test('creates a multi-page text PDF that PDFium can reopen', () async {
    await pdfrxFlutterInitialize();
    final text = List.generate(
            180, (index) => 'Line ${index + 1}: local text conversion test.')
        .join('\n');
    final result =
        await TextToPdfService(outputFiles: _TestOutputFiles(root)).convert(
      text: text,
      inputNames: const ['Entered text'],
      inputBytes: 0,
      config: const TextToPdfConfig(),
    );
    expect(result.pageCount, greaterThan(1));
    final document = await PdfDocument.openFile(result.outputPath);
    expect(document.pages.length, result.pageCount);
    await document.dispose();
  });
}
