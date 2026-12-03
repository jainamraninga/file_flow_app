import 'dart:collection';
import 'dart:ui' as ui;

/// A page coordinate normalized to the unit square: x/y are in [0, 1].
class PdfNormalizedPoint {
  const PdfNormalizedPoint(this.x, this.y);

  final double x;
  final double y;
}

/// A freehand stroke in normalized, unrotated PDF page coordinates.
class PdfFreehandStroke {
  const PdfFreehandStroke({
    required this.pageNumber,
    required this.points,
    this.color = const ui.Color(0xffd32f2f),
    this.width = 2.5,
  });

  final int pageNumber;
  final List<PdfNormalizedPoint> points;
  final ui.Color color;
  final double width;
}

/// Per-document stroke history. Undo and redo operate on whole strokes.
class PdfAnnotationSession {
  PdfAnnotationSession({this.historyLimit = 100});

  final int historyLimit;
  final List<PdfFreehandStroke> _strokes = [];
  final Queue<List<PdfFreehandStroke>> _undo = Queue();
  final Queue<List<PdfFreehandStroke>> _redo = Queue();

  List<PdfFreehandStroke> get strokes => List.unmodifiable(_strokes);
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  void add(PdfFreehandStroke stroke) {
    _undo.addLast(List.of(_strokes));
    if (_undo.length > historyLimit) _undo.removeFirst();
    _strokes.add(stroke);
    _redo.clear();
  }

  bool undo() {
    if (!canUndo) return false;
    _redo.addLast(List.of(_strokes));
    _strokes
      ..clear()
      ..addAll(_undo.removeLast());
    return true;
  }

  bool redo() {
    if (!canRedo) return false;
    _undo.addLast(List.of(_strokes));
    if (_undo.length > historyLimit) _undo.removeFirst();
    _strokes
      ..clear()
      ..addAll(_redo.removeLast());
    return true;
  }
}
