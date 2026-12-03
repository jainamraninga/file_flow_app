import 'package:flutter_test/flutter_test.dart';
import 'package:fileflow/shared/models/tool_item.dart';

void main() {
  test(
      'catalogue covers the announced categories and only enables implemented tools',
      () {
    expect(toolCatalogue, isNotEmpty);
    expect(
        toolCatalogue
            .singleWhere((tool) => tool.name == 'Image to PDF')
            .available,
        isTrue);
    expect(
        toolCatalogue
            .where((tool) => !{
                  'Image to PDF',
                  'PDF to JPG',
                  'PDF to PNG',
                  'Text to PDF',
                  'PNG to JPG',
                  'JPG to PNG',
                  'Merge PDF',
                  'Split PDF',
                  'Visual PDF Page Organizer',
                  'Extract Pages',
                  'Insert Pages',
                  'Duplicate Pages',
                  'Remove Pages',
                  'Rotate PDF',
                  'Reorder Pages',
                  'Compress PDF',
                  'Optimize embedded images',
                  'Optimize PDF structure',
                  'Analyze PDF',
                  'Flatten PDF',
                  'Remove metadata',
                  'Batch PDF compression',
                  'Annotate PDF',
                }.contains(tool.name))
            .every((tool) => !tool.available),
        isTrue);
    expect(
        toolCatalogue.map((tool) => tool.category).toSet(),
        containsAll([
          'Convert to PDF',
          'Convert from PDF',
          'Organize PDF',
          'Optimize PDF',
          'Edit PDF',
          'Protect PDF',
          'Scan and OCR',
          'AI tools',
          'Image tools',
        ]));
    expect(
        toolCatalogue
            .singleWhere((tool) => tool.name == 'Batch PDF compression')
            .available,
        isTrue);
    expect(
        toolCatalogue
            .singleWhere((tool) => tool.name == 'Annotate PDF')
            .available,
        isTrue);
  });
}
