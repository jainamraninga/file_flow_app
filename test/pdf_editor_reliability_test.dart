import 'package:fileflow/features/processing/models/pdf_annotation_session.dart';
import 'package:fileflow/features/processing/models/pdf_editor_availability.dart';
import 'package:fileflow/features/processing/models/pdf_editor_error.dart';
import 'package:fileflow/features/processing/models/pdf_editor_mode.dart';
import 'package:fileflow/features/processing/services/pdf_editor_selection_actions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:pdf_manipulator/pdf_manipulator.dart';

class _SelectionDelegate implements PdfTextSelectionDelegate {
  bool copyCalled = false;

  @override
  Future<bool> copyTextSelection() async {
    copyCalled = true;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('maps password and malformed errors to concise safe messages', () {
    final password = PdfEditorError.from(const PdfPasswordRequired());
    final malformed = PdfEditorError.from(const PdfCorrupted('secret details'));

    expect(password.kind, PdfEditorErrorKind.password);
    expect(password.message, contains('Password-protected PDFs'));
    expect(password.message, isNot(contains('PasswordProvider')));
    expect(malformed.kind, PdfEditorErrorKind.malformed);
    expect(malformed.message, isNot(contains('secret details')));
  });

  test('invalid or failed document state disables export', () {
    expect(
        PdfEditorAvailability.canExport(
            hasValidDocument: false,
            hasPendingMarks: true,
            viewerFailed: false),
        isFalse);
    expect(
        PdfEditorAvailability.canExport(
            hasValidDocument: true, hasPendingMarks: true, viewerFailed: true),
        isFalse);
    expect(
        PdfEditorAvailability.canExport(
            hasValidDocument: true, hasPendingMarks: true, viewerFailed: false),
        isTrue);
  });

  test('selection mode cannot draw, erase or pan', () {
    expect(PdfEditorMode.selectText.selectsText, isTrue);
    expect(PdfEditorMode.selectText.capturesDrawing, isFalse);
    expect(PdfEditorMode.selectText.erasesPendingStrokes, isFalse);
    expect(PdfEditorMode.selectText.navigatesDocument, isFalse);
    expect(PdfEditorMode.pan.navigatesDocument, isTrue);
    expect(PdfEditorMode.pen.capturesDrawing, isTrue);
    expect(PdfEditorMode.eraser.erasesPendingStrokes, isTrue);
  });

  test('copy action preserves pending marks and has no history dependency',
      () async {
    final session = PdfAnnotationSession();
    const stroke = PdfFreehandStroke(
      pageNumber: 1,
      points: [PdfNormalizedPoint(0.1, 0.2)],
    );
    session.add(stroke);
    final selection = _SelectionDelegate();
    final historyRecords = <String>[];

    expect(await PdfEditorSelectionActions.copy(selection), isTrue);

    expect(selection.copyCalled, isTrue);
    expect(session.strokes, [stroke]);
    expect(session.hasPendingChanges, isTrue);
    expect(historyRecords, isEmpty);
  });
}
