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

/// A pending visual text object in normalized, unrotated page coordinates.
/// It is raster-backed when exported and will not be selectable PDF text.
class PdfTextObject {
  const PdfTextObject({
    required this.id,
    required this.pageNumber,
    required this.text,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.fontSize = 18,
    this.color = const ui.Color(0xff202124),
    this.opacity = 1,
    this.rotation = 0,
    this.bold = false,
    this.italic = false,
    this.alignment = PdfTextAlignment.left,
  });

  final String id;
  final int pageNumber;
  final String text;
  final double x, y, width, height;
  final double fontSize, opacity;
  final ui.Color color;
  final double rotation;
  final bool bold, italic;
  final PdfTextAlignment alignment;
}

enum PdfTextAlignment { left, center, right }

class _AnnotationState {
  const _AnnotationState(this.strokes, this.textObjects);
  final List<PdfFreehandStroke> strokes;
  final List<PdfTextObject> textObjects;
}

/// Per-document pending-object history. Undo and redo restore mixed edits.
class PdfAnnotationSession {
  PdfAnnotationSession({this.historyLimit = 100});

  final int historyLimit;
  final List<PdfFreehandStroke> _strokes = [];
  final List<PdfTextObject> _textObjects = [];
  final Queue<_AnnotationState> _undo = Queue();
  final Queue<_AnnotationState> _redo = Queue();

  List<PdfFreehandStroke> get strokes => List.unmodifiable(_strokes);
  List<PdfTextObject> get textObjects => List.unmodifiable(_textObjects);
  List<PdfFreehandStroke> strokesOnPage(int pageNumber) => List.unmodifiable(
      _strokes.where((stroke) => stroke.pageNumber == pageNumber));
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  bool get hasPendingChanges => _strokes.isNotEmpty || _textObjects.isNotEmpty;

  void discard() {
    _strokes.clear();
    _textObjects.clear();
    _undo.clear();
    _redo.clear();
  }

  void add(PdfFreehandStroke stroke) {
    _recordUndo();
    _strokes.add(stroke);
    _redo.clear();
  }

  bool addText(PdfTextObject object) {
    if (_textObjects.length >= 100) return false;
    _recordUndo();
    _textObjects.add(object);
    _redo.clear();
    return true;
  }

  bool removeText(String id) {
    final index = _textObjects.indexWhere((object) => object.id == id);
    if (index < 0) return false;
    _recordUndo();
    _textObjects.removeAt(index);
    _redo.clear();
    return true;
  }

  bool undo() {
    if (!canUndo) return false;
    _redo.addLast(_snapshot());
    _restore(_undo.removeLast());
    return true;
  }

  bool redo() {
    if (!canRedo) return false;
    _undo.addLast(_snapshot());
    if (_undo.length > historyLimit) _undo.removeFirst();
    _restore(_redo.removeLast());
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
    _undo.addLast(_snapshot());
    if (_undo.length > historyLimit) _undo.removeFirst();
  }

  _AnnotationState _snapshot() => _AnnotationState(
        List.unmodifiable(_strokes),
        List.unmodifiable(_textObjects),
      );

  void _restore(_AnnotationState state) {
    _strokes
      ..clear()
      ..addAll(state.strokes);
    _textObjects
      ..clear()
      ..addAll(state.textObjects);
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
