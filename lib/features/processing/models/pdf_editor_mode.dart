enum PdfEditorMode {
  pen,
  eraser,
  pan,
  selectText,
  selectObject,
  placeText,
  placeImage
}

extension PdfEditorModeCapabilities on PdfEditorMode {
  bool get capturesDrawing => this == PdfEditorMode.pen;
  bool get erasesPendingStrokes => this == PdfEditorMode.eraser;
  bool get navigatesDocument => this == PdfEditorMode.pan;
  bool get selectsText => this == PdfEditorMode.selectText;
  bool get selectsObjects => this == PdfEditorMode.selectObject;
}
