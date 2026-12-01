import 'dart:io';

import 'package:fileflow/features/processing/services/output_file_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;
  late OutputFileService service;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fileflow-output-test-');
    service = OutputFileService(documentsDirectory: () async => root);
  });

  tearDown(() async {
    await root.delete(recursive: true);
  });

  test('overlapping same-name reservations return distinct output files',
      () async {
    final outputs = await Future.wait(List.generate(
      48,
      (_) => service.createOutput('shared report', 'pdf'),
    ));

    expect(outputs.map((file) => file.path).toSet(), hasLength(48));
    expect(outputs.every((file) => file.existsSync()), isTrue);
    expect(outputs.every((file) => file.lengthSync() == 0), isTrue);
    expect(outputs.map((file) => file.parent.path).toSet(), hasLength(1));
  });

  test('overlapping same-name output directories remain isolated', () async {
    final outputs = await Future.wait(List.generate(
      24,
      (_) => service.createOutputDirectory('shared images'),
    ));

    expect(outputs.map((directory) => directory.path).toSet(), hasLength(24));
    expect(outputs.every((directory) => directory.existsSync()), isTrue);
  });
}
