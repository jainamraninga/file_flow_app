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
    this.opacity = 1,
  });

  final int pageNumber;
  final List<PdfNormalizedPoint> points;
  final ui.Color color;
  final double width;
  final double opacity;
}

/// Per-document stroke history. Undo and redo operate on whole strokes.
class PdfAnnotationSession {
  PdfAnnotationSession({this.historyLimit = 100});

  final int historyLimit;
  final List<PdfFreehandStroke> _strokes = [];
  final Queue<List<PdfFreehandStroke>> _undo = Queue();
  final Queue<List<PdfFreehandStroke>> _redo = Queue();

  List<PdfFreehandStroke> get strokes => List.unmodifiable(_strokes);
  List<PdfFreehandStroke> strokesOnPage(int pageNumber) => List.unmodifiable(
      _strokes.where((stroke) => stroke.pageNumber == pageNumber));
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  bool get hasPendingChanges => _strokes.isNotEmpty;

  void discard() {
    _strokes.clear();
    _undo.clear();
    _redo.clear();
  }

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

  bool removeAt(int index) {
    if (index < 0 || index >= _strokes.length) return false;
    _recordUndo();
    _strokes.removeAt(index);
    _redo.clear();
    return true;
  }

  int clearPage(int pageNumber) {
    final remaining =
        _strokes.where((s) => s.pageNumber != pageNumber).toList();
    final removed = _strokes.length - remaining.length;
    if (removed == 0) return 0;
    _recordUndo();
    _strokes
      ..clear()
      ..addAll(remaining);
    _redo.clear();
    return removed;
  }

  /// Returns the topmost pending stroke intersecting a point in PDF points.
  /// Page dimensions and tolerance are also in PDF points.
  int hitTest({
    required int pageNumber,
    required PdfNormalizedPoint point,
    required double pageWidth,
    required double pageHeight,
    double tolerance = 8,
  }) {
    final px = point.x * pageWidth;
    final py = point.y * pageHeight;
    for (var i = _strokes.length - 1; i >= 0; i--) {
      final stroke = _strokes[i];
      if (stroke.pageNumber != pageNumber || stroke.points.isEmpty) continue;
      final radius = tolerance + stroke.width / 2;
      if (stroke.points.length == 1) {
        if (_distance(px, py, stroke.points.single.x * pageWidth,
                stroke.points.single.y * pageHeight) <=
            radius * radius) {
          return i;
        }
        continue;
      }
      for (var j = 1; j < stroke.points.length; j++) {
        final a = stroke.points[j - 1];
        final b = stroke.points[j];
        if (_distanceToSegment(px, py, a.x * pageWidth, a.y * pageHeight,
                b.x * pageWidth, b.y * pageHeight) <=
            radius * radius) {
          return i;
        }
      }
    }
    return -1;
  }

  void _recordUndo() {
    _undo.addLast(List.of(_strokes));
    if (_undo.length > historyLimit) _undo.removeFirst();
  }

  double _distance(double x1, double y1, double x2, double y2) =>
      ((x1 - x2) * (x1 - x2) + (y1 - y2) * (y1 - y2));

  double _distanceToSegment(
      double px, double py, double x1, double y1, double x2, double y2) {
    final dx = x2 - x1;
    final dy = y2 - y1;
    final lengthSquared = dx * dx + dy * dy;
    if (lengthSquared == 0) return _distance(px, py, x1, y1);
    final t =
        (((px - x1) * dx + (py - y1) * dy) / lengthSquared).clamp(0.0, 1.0);
    return _distance(px, py, x1 + t * dx, y1 + t * dy);
  }
}
