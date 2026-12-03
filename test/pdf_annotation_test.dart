import 'dart:io';

import 'package:fileflow/features/processing/models/pdf_annotation_session.dart';
import 'package:fileflow/features/processing/models/processing_models.dart';
import 'package:fileflow/features/processing/services/output_file_service.dart';
import 'package:fileflow/features/processing/services/pdf_annotation_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_manipulator/io.dart';
import 'package:pdf_manipulator/pdf_manipulator.dart' hide PdfPoint;

class _Outputs extends OutputFileService {
  _Outputs(this.root);
  final Directory root;

  @override
  Future<File> createOutput(String name, String extension) async =>
      File('${root.path}/$name.$extension');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late File source;
  late PdfAnnotationService service;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fileflow-annotation-test-');
    service = PdfAnnotationService(outputFiles: _Outputs(root));
    final document = pw.Document();
    document.addPage(pw.Page(
        pageFormat: pdf.PdfPageFormat.a4,
        build: (_) => pw.Center(child: pw.Text('SELECTABLE_ANNOTATION_TEXT'))));
    source = File('${root.path}/source.pdf');
    await source.writeAsBytes(await document.save());
  });

  tearDown(() async {
    await service.dispose();
    await root.delete(recursive: true);
  });

  test('stroke undo and redo restore the exact stroke sequence', () {
    final session = PdfAnnotationSession();
    const first = PdfFreehandStroke(pageNumber: 1, points: [
      PdfNormalizedPoint(0.05, 0.07),
      PdfNormalizedPoint(0.12, 0.14)
    ]);
    const second = PdfFreehandStroke(pageNumber: 2, points: [
      PdfNormalizedPoint(0.06, 0.08),
      PdfNormalizedPoint(0.15, 0.2)
    ]);
    session.add(first);
    session.add(second);
    expect(session.undo(), isTrue);
    expect(session.strokes, [first]);
    expect(session.undo(), isTrue);
    expect(session.strokes, isEmpty);
    expect(session.redo(), isTrue);
    expect(session.strokes, [first]);
    expect(session.redo(), isTrue);
    expect(session.strokes, [first, second]);
  });

  test('exports real Stamp annotations and preserves source text and bytes',
      () async {
    final original = await source.readAsBytes();
    final session = PdfAnnotationSession()
      ..add(const PdfFreehandStroke(pageNumber: 1, points: [
        PdfNormalizedPoint(0.14, 0.17),
        PdfNormalizedPoint(0.22, 0.24)
      ]))
      ..add(const PdfFreehandStroke(pageNumber: 1, points: [
        PdfNormalizedPoint(0.3, 0.34),
        PdfNormalizedPoint(0.37, 0.41)
      ]));
    final result = await service.export(
        input: DocumentInput(
            path: source.path, name: 'source.pdf', size: source.lengthSync()),
        session: session,
        operationId: 'annotation-test');

    expect(await source.readAsBytes(), original);
    final check = Pdf();
    final output = await check.open(PdfFile(File(result.outputPath)));
    try {
      expect(await output.text(), contains('SELECTABLE_ANNOTATION_TEXT'));
      final annotations = await output.annotations(0);
      expect(
          annotations
              .where((item) => item.subtype == PdfAnnotationSubtype.stamp),
          hasLength(2));
      expect((await output.pageInfo()).single.width, closeTo(595, 1));
    } finally {
      await output.dispose();
      await check.dispose();
    }
  });
}
