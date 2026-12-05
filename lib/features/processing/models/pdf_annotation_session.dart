import 'dart:collection';
import 'dart:ui' as ui;

import 'pdf_image_watermark.dart';
import 'pdf_text_watermark.dart';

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

  PdfTextObject copyWith({
    int? pageNumber,
    String? text,
    double? x,
    double? y,
    double? width,
    double? height,
    double? fontSize,
    ui.Color? color,
    double? opacity,
    double? rotation,
    bool? bold,
    bool? italic,
    PdfTextAlignment? alignment,
  }) =>
      PdfTextObject(
        id: id,
        pageNumber: pageNumber ?? this.pageNumber,
        text: text ?? this.text,
        x: x ?? this.x,
        y: y ?? this.y,
        width: width ?? this.width,
        height: height ?? this.height,
        fontSize: fontSize ?? this.fontSize,
        color: color ?? this.color,
        opacity: opacity ?? this.opacity,
        rotation: rotation ?? this.rotation,
        bold: bold ?? this.bold,
        italic: italic ?? this.italic,
        alignment: alignment ?? this.alignment,
      );
}

/// A pending image-backed PDF Stamp. [assetPath] points to a session-owned
/// temporary copy; snapshots retain only this path and small metadata.
class PdfImageObject {
  const PdfImageObject({
    required this.id,
    required this.pageNumber,
    required this.assetPath,
    required this.pixelWidth,
    required this.pixelHeight,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.opacity = 1,
    this.rotation = 0,
  });

  final String id;
  final int pageNumber;
  final String assetPath;
  final int pixelWidth, pixelHeight;
  final double x, y, width, height;
  final double opacity, rotation;
  double get aspectRatio => pixelWidth / pixelHeight;

  PdfImageObject copyWith(
          {double? x,
          double? y,
          double? width,
          double? height,
          double? opacity,
          double? rotation}) =>
      PdfImageObject(
        id: id,
        pageNumber: pageNumber,
        assetPath: assetPath,
        pixelWidth: pixelWidth,
        pixelHeight: pixelHeight,
        x: x ?? this.x,
        y: y ?? this.y,
        width: width ?? this.width,
        height: height ?? this.height,
        opacity: opacity ?? this.opacity,
        rotation: rotation ?? this.rotation,
      );
}

enum PdfTextAlignment { left, center, right }

class _AnnotationState {
  const _AnnotationState(this.strokes, this.textObjects, this.imageObjects,
      this.watermarks, this.imageWatermarks);
  final List<PdfFreehandStroke> strokes;
  final List<PdfTextObject> textObjects;
  final List<PdfImageObject> imageObjects;
  final List<PdfTextWatermark> watermarks;
  final List<PdfImageWatermark> imageWatermarks;
}

/// Per-document pending-object history. Undo and redo restore mixed edits.
class PdfAnnotationSession {
  PdfAnnotationSession({this.historyLimit = 100});

  final int historyLimit;
  final List<PdfFreehandStroke> _strokes = [];
  final List<PdfTextObject> _textObjects = [];
  final List<PdfImageObject> _imageObjects = [];
  final List<PdfTextWatermark> _watermarks = [];
  final List<PdfImageWatermark> _imageWatermarks = [];
  final Queue<_AnnotationState> _undo = Queue();
  final Queue<_AnnotationState> _redo = Queue();

  List<PdfFreehandStroke> get strokes => List.unmodifiable(_strokes);
  List<PdfTextObject> get textObjects => List.unmodifiable(_textObjects);
  List<PdfImageObject> get imageObjects => List.unmodifiable(_imageObjects);
  List<PdfTextWatermark> get watermarks => List.unmodifiable(_watermarks);
  List<PdfImageWatermark> get imageWatermarks =>
      List.unmodifiable(_imageWatermarks);
  List<PdfFreehandStroke> strokesOnPage(int pageNumber) => List.unmodifiable(
      _strokes.where((stroke) => stroke.pageNumber == pageNumber));
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  bool get hasPendingChanges =>
      _strokes.isNotEmpty ||
      _textObjects.isNotEmpty ||
      _imageObjects.isNotEmpty ||
      _watermarks.isNotEmpty ||
      _imageWatermarks.isNotEmpty;

  void discard() {
    _strokes.clear();
    _textObjects.clear();
    _imageObjects.clear();
    _watermarks.clear();
    _imageWatermarks.clear();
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

  bool addImage(PdfImageObject object) {
    if (_imageObjects.length >= 50 ||
        object.pixelWidth <= 0 ||
        object.pixelHeight <= 0 ||
        object.pageNumber < 1 ||
        object.x < 0 ||
        object.y < 0 ||
        object.width <= 0 ||
        object.height <= 0 ||
        object.x + object.width > 1 ||
        object.y + object.height > 1 ||
        object.opacity < 0 ||
        object.opacity > 1) {
      return false;
    }
    _recordUndo();
    _imageObjects.add(object);
    _redo.clear();
    return true;
  }

  PdfImageObject? imageById(String id) {
    for (final object in _imageObjects) {
      if (object.id == id) return object;
    }
    return null;
  }

  bool updateImage(PdfImageObject object, {bool recordUndo = true}) {
    final index = _imageObjects.indexWhere((item) => item.id == object.id);
    if (index < 0 ||
        object.pageNumber != _imageObjects[index].pageNumber ||
        object.x < 0 ||
        object.y < 0 ||
        object.width <= 0 ||
        object.height <= 0 ||
        object.x + object.width > 1 ||
        object.y + object.height > 1 ||
        object.opacity < 0 ||
        object.opacity > 1) {
      return false;
    }
    if (recordUndo) _recordUndo();
    _imageObjects[index] = object;
    if (recordUndo) _redo.clear();
    return true;
  }

  bool removeImage(String id) {
    final index = _imageObjects.indexWhere((item) => item.id == id);
    if (index < 0) return false;
    _recordUndo();
    _imageObjects.removeAt(index);
    _redo.clear();
    return true;
  }

  bool addWatermark(PdfTextWatermark watermark) {
    if (_watermarks.length >= 100 ||
        _watermarks.any((item) => item.id == watermark.id)) {
      return false;
    }
    _recordUndo();
    _watermarks.add(watermark);
    _redo.clear();
    return true;
  }

  bool updateWatermark(PdfTextWatermark watermark) {
    final index = _watermarks.indexWhere((item) => item.id == watermark.id);
    if (index < 0) return false;
    _recordUndo();
    _watermarks[index] = watermark;
    _redo.clear();
    return true;
  }

  bool removeWatermark(String id) {
    final index = _watermarks.indexWhere((item) => item.id == id);
    if (index < 0) return false;
    _recordUndo();
    _watermarks.removeAt(index);
    _redo.clear();
    return true;
  }

  bool addImageWatermark(PdfImageWatermark watermark) {
    if (_imageWatermarks.length >= 100 ||
        _imageWatermarks.any((item) => item.id == watermark.id)) {
      return false;
    }
    _recordUndo();
    _imageWatermarks.add(watermark);
    _redo.clear();
    return true;
  }

  bool updateImageWatermark(PdfImageWatermark watermark) {
    final index =
        _imageWatermarks.indexWhere((item) => item.id == watermark.id);
    if (index < 0) return false;
    _recordUndo();
    _imageWatermarks[index] = watermark;
    _redo.clear();
    return true;
  }

  bool removeImageWatermark(String id) {
    final index = _imageWatermarks.indexWhere((item) => item.id == id);
    if (index < 0) return false;
    _recordUndo();
    _imageWatermarks.removeAt(index);
    _redo.clear();
    return true;
  }

  PdfImageWatermark? imageWatermarkById(String id) {
    for (final item in _imageWatermarks) {
      if (item.id == id) return item;
    }
    return null;
  }

  String? hitTestImage(
      {required int pageNumber, required PdfNormalizedPoint point}) {
    for (var i = _imageObjects.length - 1; i >= 0; i--) {
      final o = _imageObjects[i];
      if (o.pageNumber == pageNumber &&
          point.x >= o.x &&
          point.x <= o.x + o.width &&
          point.y >= o.y &&
          point.y <= o.y + o.height) {
        return o.id;
      }
    }
    return null;
  }

  bool removeText(String id) {
    final index = _textObjects.indexWhere((object) => object.id == id);
    if (index < 0) return false;
    _recordUndo();
    _textObjects.removeAt(index);
    _redo.clear();
    return true;
  }

  bool updateText(PdfTextObject object, {bool recordUndo = true}) {
    final index = _textObjects.indexWhere((item) => item.id == object.id);
    if (index < 0 || object.pageNumber != _textObjects[index].pageNumber) {
      return false;
    }
    if (object.text.length > 500 ||
        object.x < 0 ||
        object.y < 0 ||
        object.width <= 0 ||
        object.height <= 0 ||
        object.x + object.width > 1 ||
        object.y + object.height > 1 ||
        object.fontSize < 8 ||
        object.fontSize > 72 ||
        object.opacity < 0.1 ||
        object.opacity > 1) {
      return false;
    }
    if (recordUndo) _recordUndo();
    _textObjects[index] = object;
    if (recordUndo) _redo.clear();
    return true;
  }

  /// Starts one logical gesture action; subsequent live updates stay in that
  /// snapshot and do not grow history per pointer event.
  void beginTextEdit() {
    _recordUndo();
    _redo.clear();
  }

  void beginImageEdit() {
    _recordUndo();
    _redo.clear();
  }

  PdfTextObject? textById(String id) {
    for (final object in _textObjects) {
      if (object.id == id) return object;
    }
    return null;
  }

  String? hitTestText({
    required int pageNumber,
    required PdfNormalizedPoint point,
  }) {
    for (var i = _textObjects.length - 1; i >= 0; i--) {
      final object = _textObjects[i];
      if (object.pageNumber == pageNumber &&
          point.x >= object.x &&
          point.x <= object.x + object.width &&
          point.y >= object.y &&
          point.y <= object.y + object.height) {
        return object.id;
      }
    }
    return null;
  }

  bool moveText(String id, double dx, double dy) {
    final object = textById(id);
    if (object == null) return false;
    return updateText(object.copyWith(
      x: (object.x + dx).clamp(0.0, 1 - object.width),
      y: (object.y + dy).clamp(0.0, 1 - object.height),
    ));
  }

  bool resizeText(String id, double width, double height) {
    final object = textById(id);
    if (object == null) return false;
    return updateText(object.copyWith(
      width: width.clamp(0.04, 1 - object.x),
      height: height.clamp(0.025, 1 - object.y),
    ));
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
        List.unmodifiable(_imageObjects),
        List.unmodifiable(_watermarks),
        List.unmodifiable(_imageWatermarks),
      );

  void _restore(_AnnotationState state) {
    _strokes
      ..clear()
      ..addAll(state.strokes);
    _textObjects
      ..clear()
      ..addAll(state.textObjects);
    _imageObjects
      ..clear()
      ..addAll(state.imageObjects);
    _watermarks
      ..clear()
      ..addAll(state.watermarks);
    _imageWatermarks
      ..clear()
      ..addAll(state.imageWatermarks);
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
