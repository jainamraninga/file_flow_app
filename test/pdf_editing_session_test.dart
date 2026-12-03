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

  test('insert and remove edits undo and redo as one combined sequence', () {
    final base = source('base', 5);
    final appendix = source('appendix', 2);
    final session = PdfEditingSession(
      sources: [base, appendix],
      pages: base.pages,
    );
    session.insertPages(2, appendix.pages);
    expect(session.pages.map((page) => page.id), [
      'base:0',
      'base:1',
      'appendix:0',
      'appendix:1',
      'base:2',
      'base:3',
      'base:4',
    ]);

    session.setSelected('appendix:0', true);
    session.setSelected('base:3', true);
    session.removeSelected();
    final afterRemoval = [
      'base:0',
      'base:1',
      'appendix:1',
      'base:2',
      'base:4',
    ];
    expect(session.pages.map((page) => page.id), afterRemoval);

    session.undo();
    expect(session.pages.map((page) => page.id), [
      'base:0',
      'base:1',
      'appendix:0',
      'appendix:1',
      'base:2',
      'base:3',
      'base:4',
    ]);
    session.undo();
    expect(session.pages.map((page) => page.id),
        base.pages.map((page) => page.id));

    session.redo();
    expect(session.pages.map((page) => page.id), [
      'base:0',
      'base:1',
      'appendix:0',
      'appendix:1',
      'base:2',
      'base:3',
      'base:4',
    ]);
    session.redo();
    expect(session.pages.map((page) => page.id), afterRemoval);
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
    session.movePage(199, 0);
    expect(session.pages.first.id, 'large:199');
    expect(session.pages.last.id, 'large:198');
    session.movePage(0, 199);
    expect(session.pages.first.id, 'large:0');
    expect(session.pages.last.id, 'large:199');
    session.undo();
    expect(session.pages.first.id, 'large:199');
    expect(session.pages.last.id, 'large:198');
    session.redo();
    expect(session.pages.first.id, 'large:0');
    expect(session.pages.last.id, 'large:199');
  });

  test('move page supports exact beginning and ending positions', () {
    final input = source('large', 200);
    final session = PdfEditingSession(sources: [input], pages: input.pages);

    session.movePage(199, 0); // Position 200 -> position 1.
    expect(session.pages.first.id, 'large:199');
    session.movePage(0, 199); // Position 1 -> position 200.
    expect(session.pages.last.id, 'large:199');
  });

  test('move rejects an index outside the last valid page position', () {
    final input = source('a', 3);
    final session = PdfEditingSession(sources: [input], pages: input.pages);
    final originalIds = session.pages.map((page) => page.id).toList();

    session.movePage(0, 3);
    session.movePage(0, -1);
    session.movePage(3, 0);

    expect(session.pages.map((page) => page.id), originalIds);
    expect(session.canUndo, isFalse);
  });

  test('middle moves preserve stable page data and undo across edits', () {
    final base = source('a', 6);
    final appendix = source('b', 2);
    final session = PdfEditingSession(sources: [
      base,
      appendix
    ], pages: [
      ...base.pages,
    ]);
    session.insertPages(3, appendix.pages);
    session.setSelected('b:0', true);
    session.movePage(3, 1);
    session.movePage(6, 2);

    expect(session.pages.map((page) => page.id), [
      'a:0',
      'b:0',
      'a:4',
      'a:1',
      'a:2',
      'b:1',
      'a:3',
      'a:5',
    ]);
    expect(session.pages[1].isSelected, isTrue);
    expect(session.pages[1].width, appendix.pages.first.width);
    expect(session.pages[1].sourcePath, appendix.path);

    session.undo();
    expect(session.pages[1].id, 'b:0');
    expect(session.pages[2].id, 'a:1');
    session.undo();
    expect(session.pages[3].id, 'b:0');
    session.redo();
    session.redo();
    expect(session.pages[1].id, 'b:0');
    expect(session.pages[2].id, 'a:4');

    session.setSelected('b:0', false);
    session.setSelected('a:2', true);
    session.removeSelected();
    expect(session.pages.length, 7);
    expect(session.pages.map((page) => page.currentPosition),
        List.generate(7, (index) => index));
    session.movePage(6, 0);
    expect(session.pages.first.id, 'a:5');
  });
}
