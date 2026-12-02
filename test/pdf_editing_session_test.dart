import 'package:fileflow/features/processing/models/pdf_editing_session.dart';
import 'package:flutter_test/flutter_test.dart';

PdfSourceDocument source(String id, int count) {
  final path = '/tmp/$id.pdf';
  final pages = List.generate(
      count,
      (i) => PdfPageInstance(
          id: '$id:$i',
          sourceDocumentId: id,
          sourcePath: path,
          originalPageIndex: i,
          currentPosition: i,
          width: 595,
          height: 842,
          rotation: 0));
  return PdfSourceDocument(
      id: id, path: path, name: '$id.pdf', bytes: 10, pages: pages);
}

void main() {
  test('reorder and rotation are undoable and redoable', () {
    final input = source('a', 3);
    final session = PdfEditingSession(sources: [input], pages: input.pages);
    session.movePage(0, 2);
    expect(session.pages.map((page) => page.id), ['a:1', 'a:2', 'a:0']);
    session.setSelected('a:1', true);
    session.rotateSelected(90);
    expect(session.pages.first.rotation, 90);
    session.undo();
    expect(session.pages.first.rotation, 0);
    session.redo();
    expect(session.pages.first.rotation, 90);
    expect(input.pages.first.rotation, 0,
        reason: 'source metadata stays immutable');
  });

  test('duplicate, remove, insert and history preserve page identities', () {
    final a = source('a', 3);
    final b = source('b', 1);
    final session = PdfEditingSession(sources: [a, b], pages: a.pages);
    session.setSelected('a:1', true);
    session.duplicateSelected();
    expect(session.pages.map((page) => page.originalPageIndex), [0, 1, 1, 2]);
    expect(session.pages[2].id, isNot('a:1'));
    session.insertPages(2, b.pages);
    expect(session.pages[2].sourceDocumentId, 'b');
    session.setSelected('a:1', true);
    session.removeSelected();
    expect(session.pages.any((page) => page.id == 'a:1'), isFalse);
    session.undo();
    expect(session.pages.any((page) => page.id == 'a:1'), isTrue);
  });

  test('undo and redo stacks clear after a new edit', () {
    final input = source('a', 3);
    final session = PdfEditingSession(sources: [input], pages: input.pages);
    session.movePage(0, 2);
    session.undo();
    expect(session.canRedo, isTrue);
    session.movePage(0, 1);
    expect(session.canRedo, isFalse);
  });

  test('200-page reorder sequence remains undoable and redoable', () {
    final input = source('large', 200);
    final session = PdfEditingSession(sources: [input], pages: input.pages);
    session.movePage(0, 199);
    expect(session.pages.first.id, 'large:1');
    expect(session.pages.last.id, 'large:0');
    session.movePage(199, 0);
    expect(session.pages.first.id, 'large:0');
    session.undo();
    expect(session.pages.first.id, 'large:1');
    session.redo();
    expect(session.pages.first.id, 'large:0');
  });
}
