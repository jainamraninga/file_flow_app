// Development fixture generator for organizer drag/stress acceptance.
// Generated PDFs are intentionally kept outside Git.
import 'dart:io';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

Future<void> main(List<String> arguments) async {
  final destination = Directory(
      arguments.isEmpty ? '/tmp/fileflow-phase4g-fixtures' : arguments.single);
  await destination.create(recursive: true);

  for (final pageCount in [10, 50, 100, 200]) {
    final document = pw.Document();
    for (var page = 1; page <= pageCount; page++) {
      final format = page.isEven ? PdfPageFormat.a4 : PdfPageFormat.a5;
      document.addPage(pw.Page(
        pageFormat: format,
        build: (_) => pw.Stack(children: [
          pw.Positioned(
            left: 28,
            top: 28,
            child: pw.Text(
                'FILEFLOW ACCEPTANCE - PAGE ${page.toString().padLeft(3, '0')}',
                style: const pw.TextStyle(
                    fontSize: 18,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.blue900)),
          ),
          pw.Positioned(
            left: 28,
            top: 72,
            child: pw.Container(
              width: 170 + (page % 3) * 30,
              height: 70 + (page % 4) * 12,
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.deepOrange, width: 2),
                color:
                    page.isEven ? PdfColors.lightBlue100 : PdfColors.amber100,
              ),
            ),
          ),
          pw.Positioned(
            left: 28,
            top: 190,
            child: pw.Text('Selectable unique marker: UNIQUE_PAGE_$page'),
          ),
        ]),
      ));
    }
    final output = File('${destination.path}/organizer_${pageCount}p.pdf');
    await output.writeAsBytes(await document.save());
    stdout.writeln('${output.path}\t${await output.length()} bytes');
  }

  final batch = pw.Document()
    ..addPage(pw.Page(
      build: (_) => pw.Center(child: pw.Text('BATCH_RETRY_RECOVERY_FIXTURE')),
    ));
  final batchFile = File('${destination.path}/batch_retry_success.pdf');
  await batchFile.writeAsBytes(await batch.save());
  stdout.writeln('${batchFile.path}\t${await batchFile.length()} bytes');
}
