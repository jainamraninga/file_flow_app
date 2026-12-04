abstract final class PdfEditorAvailability {
  static bool canExport({
    required bool hasValidDocument,
    required bool hasPendingMarks,
    required bool viewerFailed,
  }) =>
      hasValidDocument && hasPendingMarks && !viewerFailed;
}
