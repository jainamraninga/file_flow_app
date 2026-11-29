import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:fileflow/features/processing/data/conversion_history_repository.dart';
import 'package:fileflow/features/processing/models/processing_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late ConversionHistoryRepository repository;

  setUpAll(() {
    sqfliteFfiInit();
    sqflite.databaseFactory = databaseFactoryFfi;
  });
  setUp(() async {
    root = await Directory.systemTemp.createTemp('fileflow-history-test-');
    repository = ConversionHistoryRepository(
        factory: databaseFactoryFfi,
        databasePath: '${root.path}/history.sqlite');
  });
  tearDown(() async {
    await repository.close();
    await root.delete(recursive: true);
  });

  test(
      'persists records, filters them, and deleting a row preserves its output',
      () async {
    final output = File('${root.path}/created.pdf');
    await output.writeAsString('%PDF-test');
    await repository.add(ProcessingResult(
        operationId: 'op-1',
        toolName: 'Image to PDF',
        inputNames: const ['a.png', 'b.jpg'],
        outputPath: output.path,
        outputName: 'created.pdf',
        inputBytes: 512,
        outputBytes: 1024,
        duration: const Duration(milliseconds: 250),
        pageCount: 2,
        createdAt: DateTime.utc(2026, 1, 1)));
    final rows = await repository.list(query: 'b.jpg', tool: 'Image to PDF');
    expect(rows, hasLength(1));
    expect(rows.single.pageCount, 2);
    await repository.close();
    repository = ConversionHistoryRepository(
        factory: databaseFactoryFfi,
        databasePath: '${root.path}/history.sqlite');
    expect((await repository.list()).single.outputName, 'created.pdf');
    await repository.remove('op-1');
    expect(await repository.list(), isEmpty);
    expect(await output.exists(), isTrue);
  });
}
