import 'package:pdfrx/pdfrx.dart';

/// Clipboard-only action. It has no PDF writer or history dependency, so text
/// copying cannot mutate a document or create a history record.
abstract final class PdfEditorSelectionActions {
  static Future<bool> copy(PdfTextSelectionDelegate selection) =>
      selection.copyTextSelection();
}
