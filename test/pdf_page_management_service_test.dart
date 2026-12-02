import 'dart:io';

import 'package:fileflow/features/processing/models/pdf_editing_session.dart';
import 'package:fileflow/features/processing/models/processing_models.dart';
import 'package:fileflow/features/processing/services/output_file_service.dart';
import 'package:fileflow/features/processing/services/pdf_page_management_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_manipulator/io.dart';
import 'package:pdf_manipulator/pdf_manipulator.dart';

class _Outputs extends OutputFileService {
  _Outputs(this.root);
  final Directory root;
  @override
  Future<File> createOutput(String name, String extension) async =>
      File('${root.path}/$name.$extension');
  @override
  Future<Directory> get workspace async => root;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late PdfPageManagementService service;
  late List<PdfSourceDocument> sources;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fileflow-edit-test-');
    service = PdfPageManagementService(outputFiles: _Outputs(root));
    sources = [];
    for (var docIndex = 0; docIndex < 2; docIndex++) {
      final document = pw.Document();
      for (var page = 0; page < 3; page++) {
        document.addPage(pw.Page(
            pageFormat: docIndex == 1 ? PdfPageFormat.a5 : PdfPageFormat.a4,
            build: (_) => pw.Stack(children: [
                  pw.Container(color: PdfColors.blue, width: 80, height: 60),
                  pw.Center(child: pw.Text('DOC_$docIndex PAGE_$page')),
                ])));
      }
      final file = File('${root.path}/source-$docIndex.pdf');
      await file.writeAsBytes(await document.save());
      sources.add(await service.inspect(DocumentInput(
          path: file.path,
          name: 'source-$docIndex.pdf',
          size: await file.length())));
    }
  });

  tearDown(() async {
    await service.dispose();
    await root.delete(recursive: true);
  });

  test('merge appends source pages while keeping their page sizes', () async {
    final session = PdfEditingSession(
        sources: sources, pages: [...sources[0].pages, ...sources[1].pages]);
    final result = await service.exportSession(
        session: session, toolName: 'Merge PDF', outputName: 'merge');
    expect(result.pageCount, 6);
    final doc = await Pdf().open(PdfFile(File(result.outputPath)));
    final info = await doc.pageInfo();
    expect(info.first.width, closeTo(595, 1));
    expect(info[3].width, closeTo(420, 1));
    await doc.dispose();
    session.dispose();
  });

  test('split produces one structurally valid PDF for each page', () async {
    final outputs =
        await service.splitEvery(source: sources.first, pagesPerFile: 1);
    expect(outputs, hasLength(3));
    expect(outputs.map((item) => item.pageCount), everyElement(1));
    for (final item in outputs) {
      expect(await File(item.file.path).exists(), isTrue);
    }
  });

  test('extract keeps only the selected original pages', () async {
    final source = sources.first;
    final extracted = PdfEditingSession(
        sources: [source], pages: [source.pages.first, source.pages.last]);
    final result = await service.exportSession(
        session: extracted, toolName: 'Extract Pages', outputName: 'extract');
    expect(result.pageCount, 2);
    extracted.dispose();
  });

  test('remove keeps the remaining original pages', () async {
    final source = sources.first;
    final session = PdfEditingSession(
        sources: [source], pages: [source.pages.first, source.pages.last]);
    final result = await service.exportSession(
        session: session, toolName: 'Remove Pages', outputName: 'remove');
    expect(result.pageCount, 2);
    session.dispose();
  });

  test('rotate retains selectable text and page dimensions', () async {
    final source = sources.first;
    final session = PdfEditingSession(sources: [source], pages: source.pages);
    session.setSelected(source.pages[0].id, true);
    session.rotateSelected(90);
    final result = await service.exportSession(
        session: session, toolName: 'Rotate PDF', outputName: 'rotate');
    final engine = Pdf();
    final doc = await engine.open(PdfFile(File(result.outputPath)));
    final info = await doc.pageInfo();
    expect(info.first.rotation, PdfRotation.r90);
    expect(await doc.text(), contains('DOC_0 PAGE_0'));
    expect(info.first.width, closeTo(595, 1));
    await doc.dispose();
    await engine.dispose();
    session.dispose();
  });

  test('reorder retains page order and selectable text', () async {
    final source = sources.first;
    final session = PdfEditingSession(sources: [source], pages: source.pages);
    session.movePage(0, 2);
    final result = await service.exportSession(
        session: session, toolName: 'Reorder Pages', outputName: 'reorder');
    final engine = Pdf();
    final doc = await engine.open(PdfFile(File(result.outputPath)));
    final text = await doc.text();
    expect(text.indexOf('PAGE_1'), lessThan(text.indexOf('PAGE_0')));
    await doc.dispose();
    await engine.dispose();
    session.dispose();
  });

  test('reorder output follows successive edge and middle moves', () async {
    final source = sources.first;
    final session = PdfEditingSession(sources: [source], pages: source.pages);
    // Move first to last, last to first, then move within the middle.
    session.movePage(0, 2);
    session.movePage(2, 0);
    session.movePage(0, 1);
    final result = await service.exportSession(
        session: session, toolName: 'Reorder Pages', outputName: 'reorder-seq');
    final engine = Pdf();
    final doc = await engine.open(PdfFile(File(result.outputPath)));
    final text = await doc.text();
    expect(text.indexOf('PAGE_1'), lessThan(text.indexOf('PAGE_0')));
    expect(text.indexOf('PAGE_0'), lessThan(text.indexOf('PAGE_2')));
    await doc.dispose();
    await engine.dispose();
    session.dispose();
  });

  test('insert one page at beginning, middle and end preserves order/sizes',
      () async {
    final base = sources.first;
    final insertSource = sources.last;
    for (final position in [0, 1, base.pages.length]) {
      final pages = [...base.pages]..insert(position, insertSource.pages[1]);
      final session =
          PdfEditingSession(sources: [base, insertSource], pages: pages);
      final result = await service.exportSession(
          session: session,
          toolName: 'Insert Pages',
          outputName: 'insert-$position');
      final engine = Pdf();
      final doc = await engine.open(PdfFile(File(result.outputPath)));
      final info = await doc.pageInfo();
      final text = await doc.text();
      expect(info, hasLength(4));
      expect(info[position].width, closeTo(420, 1));
      expect(text, contains('DOC_1 PAGE_1'));
      final markerPositions = position == 0
          ? [
              text.indexOf('DOC_1 PAGE_1'),
              text.indexOf('DOC_0 PAGE_0'),
              text.indexOf('DOC_0 PAGE_1'),
              text.indexOf('DOC_0 PAGE_2'),
            ]
          : position == base.pages.length
              ? [
                  text.indexOf('DOC_0 PAGE_0'),
                  text.indexOf('DOC_0 PAGE_1'),
                  text.indexOf('DOC_0 PAGE_2'),
                  text.indexOf('DOC_1 PAGE_1'),
                ]
              : [
                  text.indexOf('DOC_0 PAGE_0'),
                  text.indexOf('DOC_1 PAGE_1'),
                  text.indexOf('DOC_0 PAGE_1'),
                  text.indexOf('DOC_0 PAGE_2'),
                ];
      expect(markerPositions, orderedEquals(markerPositions.toList()..sort()));
      await doc.dispose();
      await engine.dispose();
      session.dispose();
    }
  });

  test('insert multiple pages from another document preserves sequence',
      () async {
    final base = sources.first;
    final insertSource = sources.last;
    final pages = [...base.pages]..insertAll(2, insertSource.pages);
    final session =
        PdfEditingSession(sources: [base, insertSource], pages: pages);
    final result = await service.exportSession(
        session: session,
        toolName: 'Insert Pages',
        outputName: 'insert-multiple');
    final engine = Pdf();
    final doc = await engine.open(PdfFile(File(result.outputPath)));
    final info = await doc.pageInfo();
    final text = await doc.text();
    expect(info, hasLength(6));
    expect(info[2].width, closeTo(420, 1));
    expect(info[3].width, closeTo(420, 1));
    expect(
        text.indexOf('DOC_0 PAGE_1'), lessThan(text.indexOf('DOC_1 PAGE_0')));
    expect(
        text.indexOf('DOC_1 PAGE_0'), lessThan(text.indexOf('DOC_1 PAGE_1')));
    expect(
        text.indexOf('DOC_1 PAGE_1'), lessThan(text.indexOf('DOC_1 PAGE_2')));
    expect(
        text.indexOf('DOC_1 PAGE_2'), lessThan(text.indexOf('DOC_0 PAGE_2')));
    await doc.dispose();
    await engine.dispose();
    session.dispose();
  });

  test('insert 50 image-bearing pages retains source readers through export',
      () async {
    final base = sources.first;
    final imageBytes =
        await File('android/app/src/main/res/mipmap-hdpi/ic_launcher.png')
            .readAsBytes();
    final appendix = pw.Document();
    for (var page = 0; page < 50; page++) {
      appendix.addPage(pw.Page(
        pageFormat: page.isEven ? PdfPageFormat.a4 : PdfPageFormat.a5,
        build: (_) => pw.Stack(children: [
          pw.Image(pw.MemoryImage(imageBytes), width: 48, height: 48),
          pw.Center(child: pw.Text('APPENDIX_PAGE_$page')),
          pw.Positioned(
              left: 12,
              top: 12,
              child: pw.Container(width: 80, height: 1, color: PdfColors.red)),
        ]),
      ));
    }
    final appendixFile = File('${root.path}/appendix-50.pdf');
    await appendixFile.writeAsBytes(await appendix.save());
    final appendixSource = await service.inspect(DocumentInput(
        path: appendixFile.path,
        name: 'appendix-50.pdf',
        size: await appendixFile.length()));
    final originalBytes = await appendixFile.length();
    final session = PdfEditingSession(sources: [
      base,
      appendixSource
    ], pages: [
      base.pages.first,
      ...appendixSource.pages,
      ...base.pages.skip(1)
    ]);
    final result = await service.exportSession(
        session: session,
        toolName: 'Insert Pages',
        outputName: 'insert-50-images');
    final engine = Pdf();
    final doc = await engine.open(PdfFile(File(result.outputPath)));
    final info = await doc.pageInfo();
    final text = await doc.text();
    expect(info, hasLength(53));
    expect(info[1].width, closeTo(PdfPageFormat.a4.width, 1));
    expect(info[2].width, closeTo(PdfPageFormat.a5.width, 1));
    expect(text.indexOf('DOC_0 PAGE_0'),
        lessThan(text.indexOf('APPENDIX_PAGE_0')));
    expect(text.indexOf('APPENDIX_PAGE_0'),
        lessThan(text.indexOf('APPENDIX_PAGE_49')));
    expect(text.indexOf('APPENDIX_PAGE_49'),
        lessThan(text.indexOf('DOC_0 PAGE_1')));
    final rendered = await doc.bitmap(1,
        size: const PdfRenderSize.fit(maxWidth: 200, maxHeight: 200));
    expect(rendered.bytes, isNotEmpty);
    expect(await appendixFile.length(), originalBytes);
    await doc.dispose();
    await engine.dispose();
    session.dispose();
  });

  test('duplicate adds a structural copy', () async {
    final first = sources.first;
    final duplicate = PdfEditingSession(sources: [first], pages: first.pages);
    duplicate.setSelected(first.pages[1].id, true);
    duplicate.duplicateSelected();
    expect(duplicate.pages, hasLength(4));
    final duplicated = await service.exportSession(
        session: duplicate,
        toolName: 'Duplicate Pages',
        outputName: 'duplicate');
    expect(duplicated.pageCount, 4);
    duplicate.dispose();
  });

  test('insert keeps the other PDF page structure in position', () async {
    final first = sources.first;
    final second = sources.last;
    final insertedPages = [...first.pages]..insertAll(1, second.pages.take(1));
    final insert =
        PdfEditingSession(sources: [first, second], pages: insertedPages);
    final inserted = await service.exportSession(
        session: insert, toolName: 'Insert Pages', outputName: 'insert');
    expect(inserted.pageCount, 4);
    final engine = Pdf();
    final doc = await engine.open(PdfFile(File(inserted.outputPath)));
    final info = await doc.pageInfo();
    expect(info[1].width, closeTo(420, 1));
    expect(await doc.text(), contains('DOC_1 PAGE_0'));
    await doc.dispose();
    await engine.dispose();
    insert.dispose();
  });
}
