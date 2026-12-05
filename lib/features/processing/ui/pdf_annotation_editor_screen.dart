import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:pdfrx/pdfrx.dart';

import '../data/conversion_history_repository.dart';
import '../models/pdf_editor_availability.dart';
import '../models/pdf_editor_error.dart';
import '../models/pdf_editor_mode.dart';
import '../models/pdf_annotation_session.dart';
import '../models/pdf_text_watermark.dart';
import '../models/pdf_image_watermark.dart';
import '../models/processing_models.dart';
import '../services/pdf_annotation_service.dart';
import '../services/pdf_editor_image_assets.dart';
import '../services/pdf_editor_selection_actions.dart';
import '../services/pdf_watermark_geometry.dart';
import '../services/pdf_image_watermark_geometry.dart';

class PdfAnnotationEditorScreen extends StatefulWidget {
  const PdfAnnotationEditorScreen({super.key, this.testController});

  /// Injected only by integration tests. Production routes leave this null;
  /// no test controls are rendered in the application UI.
  @visibleForTesting
  final PdfAnnotationEditorTestController? testController;

  @override
  State<PdfAnnotationEditorScreen> createState() =>
      _PdfAnnotationEditorScreenState();
}

@visibleForTesting
class PdfAnnotationEditorTestSnapshot {
  const PdfAnnotationEditorTestSnapshot({
    required this.inputPath,
    required this.currentPage,
    required this.images,
    required this.strokes,
    required this.textWatermarks,
    required this.imageWatermarks,
    required this.canUndo,
    required this.canRedo,
  });

  final String? inputPath;
  final int currentPage;
  final List<PdfImageObject> images;
  final List<PdfFreehandStroke> strokes;
  final List<PdfTextWatermark> textWatermarks;
  final List<PdfImageWatermark> imageWatermarks;
  final bool canUndo;
  final bool canRedo;
}

/// Deterministic controls used by the Android integration suite. The test
/// route injects this object; the production route never creates one.
@visibleForTesting
class PdfAnnotationEditorTestController {
  Future<void> Function(String path)? _openPdf;
  Future<void> Function(String path)? _stageImage;
  Future<void> Function(PdfImageWatermark watermark)? _addImageWatermark;
  Future<void> Function(String path,
      {required List<int> pageNumbers,
      double opacity,
      double relativeSize,
      PdfImageWatermarkPosition position})? _stageImageWatermark;
  Future<void> Function({
    required int pageNumber,
    required double centerX,
    required double centerY,
  })? _placeImage;
  Future<void> Function(String id, {double? x, double? y, double? width})?
      _updateImageGeometry;
  void Function(String id, double opacity)? _setImageOpacity;
  void Function(String id)? _deleteImage;
  void Function(int pageNumber, List<PdfNormalizedPoint> points)? _addStroke;
  void Function()? _undo;
  void Function()? _redo;
  Future<void> Function()? _save;
  PdfAnnotationEditorTestSnapshot Function()? _snapshot;

  PdfAnnotationEditorTestSnapshot get snapshot =>
      _snapshot?.call() ??
      const PdfAnnotationEditorTestSnapshot(
        inputPath: null,
        currentPage: 1,
        images: [],
        strokes: [],
        textWatermarks: [],
        imageWatermarks: [],
        canUndo: false,
        canRedo: false,
      );

  Future<void> openPdf(String path) async => _openPdf!(path);
  Future<void> stageImage(String path) async => _stageImage!(path);
  Future<void> addImageWatermark(PdfImageWatermark watermark) async =>
      _addImageWatermark!(watermark);
  Future<void> stageImageWatermark(String path,
          {required List<int> pageNumbers,
          double opacity = .45,
          double relativeSize = .24,
          PdfImageWatermarkPosition position =
              PdfImageWatermarkPosition.center}) async =>
      _stageImageWatermark!(path,
          pageNumbers: pageNumbers,
          opacity: opacity,
          relativeSize: relativeSize,
          position: position);
  Future<void> placeImage({
    required int pageNumber,
    required double centerX,
    required double centerY,
  }) async =>
      _placeImage!(
        pageNumber: pageNumber,
        centerX: centerX,
        centerY: centerY,
      );
  Future<void> updateImageGeometry(String id,
          {double? x, double? y, double? width}) async =>
      _updateImageGeometry!(id, x: x, y: y, width: width);
  void setImageOpacity(String id, double opacity) =>
      _setImageOpacity!(id, opacity);
  void deleteImage(String id) => _deleteImage!(id);
  void addStroke(int pageNumber, List<PdfNormalizedPoint> points) =>
      _addStroke!(pageNumber, points);
  void undo() => _undo!();
  void redo() => _redo!();
  Future<void> save() async => _save!();

  void _attach({
    required Future<void> Function(String path) openPdf,
    required Future<void> Function(String path) stageImage,
    required Future<void> Function(PdfImageWatermark watermark)
        addImageWatermark,
    required Future<void> Function(String path,
            {required List<int> pageNumbers,
            double opacity,
            double relativeSize,
            PdfImageWatermarkPosition position})
        stageImageWatermark,
    required Future<void> Function({
      required int pageNumber,
      required double centerX,
      required double centerY,
    }) placeImage,
    required Future<void> Function(String id,
            {double? x, double? y, double? width})
        updateImageGeometry,
    required void Function(String id, double opacity) setImageOpacity,
    required void Function(String id) deleteImage,
    required void Function(int pageNumber, List<PdfNormalizedPoint> points)
        addStroke,
    required void Function() undo,
    required void Function() redo,
    required Future<void> Function() save,
    required PdfAnnotationEditorTestSnapshot Function() snapshot,
  }) {
    _openPdf = openPdf;
    _stageImage = stageImage;
    _addImageWatermark = addImageWatermark;
    _stageImageWatermark = stageImageWatermark;
    _placeImage = placeImage;
    _updateImageGeometry = updateImageGeometry;
    _setImageOpacity = setImageOpacity;
    _deleteImage = deleteImage;
    _addStroke = addStroke;
    _undo = undo;
    _redo = redo;
    _save = save;
    _snapshot = snapshot;
  }

  void _detach() {
    _openPdf = null;
    _stageImage = null;
    _addImageWatermark = null;
    _stageImageWatermark = null;
    _placeImage = null;
    _updateImageGeometry = null;
    _setImageOpacity = null;
    _deleteImage = null;
    _addStroke = null;
    _undo = null;
    _redo = null;
    _save = null;
    _snapshot = null;
  }
}

class _PdfAnnotationEditorScreenState extends State<PdfAnnotationEditorScreen> {
  final _session = PdfAnnotationSession();
  final _viewerController = PdfViewerController();
  late final PdfTextSearchSession _textSearch =
      PdfTextSearchSession(_viewerController);
  final _service = PdfAnnotationService();
  final _imageAssets = PdfEditorImageAssets();
  final _history = ConversionHistoryRepository();
  DocumentInput? _input;
  PdfFreehandStroke? _draft;
  String? _textToPlace;
  PdfNormalizedPoint? _lastEraserPoint;
  PdfEditorMode _tool = PdfEditorMode.pen;
  Color _penColor = Colors.red;
  double _penWidth = 2;
  double _penOpacity = 1;
  int _currentPage = 1;
  int _zoomPercent = 100;
  int _viewerRetry = 0;
  int _selectionRequest = 0;
  int _signatureCount = 0;
  bool _busy = false;
  bool _openingInput = false;
  bool _viewerFailed = false;
  bool _checkingPageText = false;
  int? _textStatusPage;
  String? _inputError;
  String? _viewerError;
  String? _selectedText;
  String? _selectedTextObjectId;
  String? _selectedImageObjectId;
  PdfImageObject? _imageToPlace;
  String? _selectedWatermarkId;
  String? _selectedImageWatermarkId;
  bool _resizingTextObject = false;
  String? _error;
  CancellationToken? _cancelToken;
  ProcessingProgress? _exportProgress;

  @override
  void initState() {
    super.initState();
    _viewerController.addListener(_updateZoomPercent);
    widget.testController?._attach(
      openPdf: _openPdfForAcceptance,
      stageImage: _stageImageForAcceptance,
      addImageWatermark: (watermark) async {
        setState(() => _session.addImageWatermark(watermark));
      },
      stageImageWatermark: (path,
          {required pageNumbers,
          double opacity = .45,
          double relativeSize = .24,
          PdfImageWatermarkPosition position =
              PdfImageWatermarkPosition.center}) async {
        final input = _input;
        if (input == null) throw StateError('Open a PDF before adding marks.');
        final imported = await _imageAssets.importFile(path);
        final watermark = PdfImageWatermark(
          id: 'image-watermark-${DateTime.now().microsecondsSinceEpoch}',
          assetPath: imported.path,
          pixelWidth: imported.width,
          pixelHeight: imported.height,
          pageNumbers: pageNumbers,
          opacity: opacity,
          relativeSize: relativeSize,
          position: position,
        );
        setState(() => _session.addImageWatermark(watermark));
      },
      placeImage: _placeImageForAcceptance,
      updateImageGeometry: _updateImageGeometryForAcceptance,
      setImageOpacity: _setImageOpacityForAcceptance,
      deleteImage: (id) {
        setState(() {
          _session.removeImage(id);
          _selectedImageObjectId = null;
        });
      },
      addStroke: (pageNumber, points) {
        setState(() => _session.add(PdfFreehandStroke(
              pageNumber: pageNumber,
              points: List.unmodifiable(points),
            )));
      },
      undo: () => setState(_undoEdit),
      redo: () => setState(_redoEdit),
      save: _save,
      snapshot: () => PdfAnnotationEditorTestSnapshot(
        inputPath: _input?.path,
        currentPage: _currentPage,
        images: _session.imageObjects,
        strokes: _session.strokes,
        textWatermarks: _session.watermarks,
        imageWatermarks: _session.imageWatermarks,
        canUndo: _session.canUndo,
        canRedo: _session.canRedo,
      ),
    );
  }

  void _updateZoomPercent() {
    if (!mounted || !_viewerController.isReady) return;
    final next = (_viewerController.currentZoom * 100).round();
    if (next != _zoomPercent) setState(() => _zoomPercent = next);
  }

  bool get _hasChanges => _session.hasPendingChanges;
  bool get _canExport => PdfEditorAvailability.canExport(
        hasValidDocument: _input != null,
        hasPendingMarks: _hasChanges,
        viewerFailed: _viewerFailed,
      );

  Future<void> _pick() async {
    if (_busy || _openingInput) return;

    late final List<PlatformFile> picker;
    try {
      picker = await FilePicker.pickFiles(
          type: FileType.custom, allowedExtensions: const ['pdf']);
    } catch (error) {
      _showPickerFailure(PdfEditorError.from(error));
      return;
    }
    if (picker.isEmpty) return;
    final file = picker.first;
    final path = file.path;
    if (path == null) {
      _showPickerFailure(const PdfEditorError(
        PdfEditorErrorKind.access,
        'FileFlow could not access the selected file. Choose another PDF.',
      ));
      return;
    }
    if (_hasChanges && !await _confirmDiscard()) return;

    await _openInput(path, file.name);
  }

  Future<void> _openPdfForAcceptance(String path) async {
    if (widget.testController == null || _busy || _openingInput) return;
    if (_hasChanges && !await _confirmDiscard()) return;
    final file = File(path);
    await _openInput(path, file.uri.pathSegments.last);
  }

  Future<void> _openInput(String path, String name) async {
    // A failed replacement must not leave the previous document editable.
    setState(() {
      _input = null;
      _openingInput = true;
      _viewerFailed = false;
      _viewerError = null;
      _inputError = null;
      _error = null;
      _signatureCount = 0;
      _selectedText = null;
      _selectedImageObjectId = null;
      _selectedWatermarkId = null;
      _selectedImageWatermarkId = null;
      _imageToPlace = null;
      _session.discard();
    });
    await _imageAssets.dispose();
    try {
      final source = File(path);
      final nextInput =
          DocumentInput(path: path, name: name, size: await source.length());
      await _service.validateForEditing(nextInput);
      var signatureCount = 0;
      try {
        signatureCount = await _service.signatureCount(nextInput);
      } catch (error) {
        if (mounted) {
          debugPrint('PDF signature inspection failed (${error.runtimeType}).');
        }
      }
      if (!mounted) return;
      setState(() {
        _input = nextInput;
        _openingInput = false;
        _tool = PdfEditorMode.pan;
        _currentPage = 1;
        _signatureCount = signatureCount;
      });
    } catch (error) {
      if (!mounted) return;
      _showInputFailure(PdfEditorError.from(error));
    }
  }

  void _showPickerFailure(PdfEditorError failure) {
    if (!mounted) return;
    if (_input == null) {
      _showInputFailure(failure);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(failure.message)),
    );
  }

  void _showInputFailure(PdfEditorError failure) {
    if (!mounted) return;
    setState(() {
      _input = null;
      _openingInput = false;
      _viewerFailed = true;
      _viewerError = failure.message;
      _inputError = failure.message;
      _session.discard();
      _draft = null;
      _selectedImageObjectId = null;
      _imageToPlace = null;
      _selectedImageWatermarkId = null;
    });
    _imageAssets.dispose();
  }

  void _retryViewer() {
    if (_input == null || _busy) return;
    setState(() {
      _viewerRetry++;
      _viewerFailed = false;
      _viewerError = null;
      _selectedText = null;
    });
  }

  Future<void> _closeDocument() async {
    if (_hasChanges && !await _confirmDiscard()) return;
    if (!mounted) return;
    setState(() {
      _input = null;
      _session.discard();
      _draft = null;
      _selectedText = null;
      _viewerFailed = false;
      _viewerError = null;
      _inputError = null;
      _selectedImageObjectId = null;
      _imageToPlace = null;
    });
    _imageAssets.dispose();
  }

  Widget _documentFailure(PdfEditorError failure, {required bool viewer}) =>
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.picture_as_pdf_outlined,
                    size: 44, color: Theme.of(context).colorScheme.error),
                const SizedBox(height: 12),
                Text(failure.message, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: _busy ? null : _pick,
                      icon: const Icon(Icons.folder_open_outlined),
                      label: const Text('Choose another PDF'),
                    ),
                    if (viewer && failure.canRetry)
                      OutlinedButton.icon(
                        onPressed: _retryViewer,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry'),
                      ),
                    TextButton(
                      onPressed: viewer ? _closeDocument : () => context.pop(),
                      child: Text(viewer ? 'Close document' : 'Close'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );

  Widget _viewerErrorBanner(
    BuildContext context,
    Object error,
    StackTrace? stackTrace,
    PdfDocumentRef documentRef,
  ) {
    final mapped = PdfEditorError.from(error);
    if (mounted && !_viewerFailed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _viewerFailed) return;
        setState(() {
          _viewerFailed = true;
          _viewerError = mapped.message;
          _selectedText = null;
        });
      });
    }
    return _documentFailure(mapped, viewer: true);
  }

  Future<void> _setTool(PdfEditorMode tool) async {
    if (_busy) return;
    if (tool == _tool) {
      if (tool == PdfEditorMode.selectObject &&
          (_selectedTextObjectId != null || _selectedImageObjectId != null)) {
        setState(() {
          _selectedTextObjectId = null;
          _selectedImageObjectId = null;
        });
      }
      return;
    }
    if (tool != PdfEditorMode.selectText &&
        _tool == PdfEditorMode.selectText &&
        _viewerController.isReady) {
      await _viewerController.textSelectionDelegate.clearTextSelection();
    }
    if (!mounted) return;
    setState(() {
      if (tool == PdfEditorMode.selectObject && _tool == tool) {
        _selectedTextObjectId = null;
        _selectedImageObjectId = null;
      }
      if (_tool == PdfEditorMode.selectObject &&
          tool != PdfEditorMode.selectObject) {
        _selectedTextObjectId = null;
        _selectedImageObjectId = null;
      }
      _tool = tool;
      _draft = null;
      if (tool != PdfEditorMode.placeText) _textToPlace = null;
      if (tool != PdfEditorMode.placeImage) _imageToPlace = null;
      _lastEraserPoint = null;
      _selectedText = null;
      _textStatusPage = null;
    });
    if (tool == PdfEditorMode.selectText) _checkCurrentPageText();
  }

  Future<void> _insertImage() async {
    if (_busy || _input == null) return;
    try {
      final selection = await FilePicker.pickFiles(type: FileType.image);
      if (selection.isEmpty || !mounted) return;
      final path = selection.first.path;
      if (path == null) {
        throw const FormatException(
            'FileFlow cannot access this image. Choose a local PNG or JPEG file.');
      }
      final image = await _imageAssets.importFile(path);
      if (!mounted) {
        await _imageAssets.release(image.path);
        return;
      }
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Insert image'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            ConstrainedBox(
                constraints:
                    const BoxConstraints(maxWidth: 280, maxHeight: 240),
                child: Image.file(File(image.path), fit: BoxFit.contain)),
            const SizedBox(height: 8),
            Text(
                '${image.format} • ${image.width} × ${image.height} • ${(image.bytes / 1024).ceil()} KB'),
            const Text('Exported as a visual PDF Stamp annotation.'),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Place on page')),
          ],
        ),
      );
      if (accepted != true || !mounted) {
        await _imageAssets.release(image.path);
        return;
      }
      setState(() {
        _imageToPlace = PdfImageObject(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          pageNumber: 1,
          assetPath: image.path,
          pixelWidth: image.width,
          pixelHeight: image.height,
          x: 0,
          y: 0,
          width: 0.3,
          height: 0.3 / image.aspectRatio,
        );
        _tool = PdfEditorMode.placeImage;
        _selectedImageObjectId = null;
        _selectedTextObjectId = null;
      });
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(error is FormatException
                ? error.message
                : 'Could not open or validate this image.')));
      }
    }
  }

  Future<void> _stageImageForAcceptance(String path) async {
    if (widget.testController == null || _busy || _input == null) return;
    final image = await _imageAssets.importFile(path);
    if (!mounted) {
      await _imageAssets.release(image.path);
      return;
    }
    setState(() {
      _imageToPlace = PdfImageObject(
        id: 'acceptance-${DateTime.now().microsecondsSinceEpoch}',
        pageNumber: _currentPage,
        assetPath: image.path,
        pixelWidth: image.width,
        pixelHeight: image.height,
        x: 0,
        y: 0,
        width: .3,
        height: .3 / image.aspectRatio,
      );
      _tool = PdfEditorMode.placeImage;
      _selectedImageObjectId = null;
      _selectedTextObjectId = null;
    });
  }

  Future<void> _placeImageForAcceptance({
    required int pageNumber,
    required double centerX,
    required double centerY,
  }) async {
    if (widget.testController == null || _busy || _input == null) return;
    final image = _imageToPlace;
    if (image == null) throw StateError('No test image is staged.');
    final pages = await _service.pageInfo(_input!);
    if (pageNumber < 1 || pageNumber > pages.length) {
      throw RangeError.range(pageNumber, 1, pages.length, 'pageNumber');
    }
    final page = pages[pageNumber - 1];
    var width = .3;
    var height = width * page.width / (page.height * image.aspectRatio);
    if (height > .3) {
      height = .3;
      width = height * page.height * image.aspectRatio / page.width;
    }
    final x = (centerX - width / 2).clamp(0.0, 1 - width).toDouble();
    final y = (centerY - height / 2).clamp(0.0, 1 - height).toDouble();
    if (!_session.addImage(PdfImageObject(
      id: image.id,
      pageNumber: pageNumber,
      assetPath: image.assetPath,
      pixelWidth: image.pixelWidth,
      pixelHeight: image.pixelHeight,
      x: x,
      y: y,
      width: width,
      height: height,
      opacity: 1,
    ))) {
      throw StateError('Test image placement violated editor bounds.');
    }
    if (!mounted) return;
    setState(() {
      _currentPage = pageNumber;
      _imageToPlace = null;
      _tool = PdfEditorMode.selectObject;
      _selectedImageObjectId = image.id;
    });
  }

  Future<void> _updateImageGeometryForAcceptance(
    String id, {
    double? x,
    double? y,
    double? width,
  }) async {
    if (widget.testController == null || _busy || _input == null) return;
    final image = _session.imageById(id);
    if (image == null) throw StateError('Test image $id no longer exists.');
    final pages = await _service.pageInfo(_input!);
    final page = pages[image.pageNumber - 1];
    var nextX = (x ?? image.x).clamp(0.0, 1.0).toDouble();
    var nextY = (y ?? image.y).clamp(0.0, 1.0).toDouble();
    var nextWidth = (width ?? image.width).clamp(.02, 1.0).toDouble();
    var nextHeight = nextWidth * page.width / (page.height * image.aspectRatio);
    if (nextWidth + nextX > 1) nextX = 1 - nextWidth;
    if (nextHeight + nextY > 1) {
      nextY = 1 - nextHeight;
    }
    if (nextHeight > 1) {
      nextHeight = 1;
      nextWidth = nextHeight * page.height * image.aspectRatio / page.width;
      nextX = nextX.clamp(0.0, 1 - nextWidth).toDouble();
    }
    _session.beginImageEdit();
    final updated = _session.updateImage(
      image.copyWith(
        x: nextX,
        y: nextY,
        width: nextWidth,
        height: nextHeight,
      ),
      recordUndo: false,
    );
    if (!updated) throw StateError('Test image geometry was rejected.');
    if (mounted) setState(() => _selectedImageObjectId = id);
  }

  void _setImageOpacityForAcceptance(String id, double opacity) {
    if (widget.testController == null || _busy) return;
    final image = _session.imageById(id);
    if (image == null) throw StateError('Test image $id no longer exists.');
    _session.beginImageEdit();
    final updated = _session.updateImage(
      image.copyWith(opacity: opacity),
      recordUndo: false,
    );
    if (!updated) throw StateError('Test image opacity was rejected.');
    if (mounted) setState(() => _selectedImageObjectId = id);
  }

  void _placeImage(Offset local, PdfPage page, Size pageSize) {
    final image = _imageToPlace;
    if (image == null) return;
    var displayWidth = (page.width * 0.36).clamp(1.0, 260.0).toDouble();
    final heightConstrainedWidth = page.height * 0.36 * image.aspectRatio;
    if (heightConstrainedWidth < displayWidth) {
      displayWidth = heightConstrainedWidth;
    }
    final displayHeight = displayWidth / image.aspectRatio;
    final width = displayWidth / page.width;
    final height = displayHeight / page.height;
    final point = _point(local, page, pageSize);
    final x = (point.x - width / 2).clamp(0.0, 1 - width).toDouble();
    final y = (point.y - height / 2).clamp(0.0, 1 - height).toDouble();
    if (!_session.addImage(
        image.copyWith(x: x, y: y, width: width, height: height, opacity: 1))) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'This editing session can contain up to 50 image objects.')));
      return;
    }
    setState(() {
      _currentPage = page.pageNumber;
      _imageToPlace = null;
      _tool = PdfEditorMode.selectObject;
      _selectedImageObjectId = image.id;
    });
  }

  void _moveImageObject(String id, Offset delta, PdfPage page, Size pageSize,
      {bool resize = false}) {
    final object = _session.imageById(id);
    if (object == null) return;
    final zero = _point(Offset.zero, page, pageSize);
    final moved = _point(delta, page, pageSize);
    final dx = moved.x - zero.x;
    final dy = moved.y - zero.y;
    final next = resize
        ? (() {
            final pageMaxWidth =
                (1 - object.y) * page.height * object.aspectRatio / page.width;
            final maxWidth =
                pageMaxWidth < 1 - object.x ? pageMaxWidth : 1 - object.x;
            final minWidth = maxWidth < 0.02 ? maxWidth : 0.02;
            final w = (object.width + dx).clamp(minWidth, maxWidth).toDouble();
            final h = (w * page.width / object.aspectRatio) / page.height;
            return object.copyWith(width: w, height: h);
          })()
        : object.copyWith(
            x: (object.x + dx).clamp(0.0, 1 - object.width).toDouble(),
            y: (object.y + dy).clamp(0.0, 1 - object.height).toDouble());
    setState(() => _session.updateImage(next, recordUndo: false));
  }

  void _deleteSelectedImage() {
    final id = _selectedImageObjectId;
    if (id == null) return;
    setState(() {
      _session.removeImage(id);
      _selectedImageObjectId = null;
    });
  }

  void _undoEdit() {
    if (!_session.undo()) return;
    if (_selectedImageObjectId != null &&
        _session.imageById(_selectedImageObjectId!) == null) {
      _selectedImageObjectId = null;
    }
    if (_selectedTextObjectId != null &&
        _session.textById(_selectedTextObjectId!) == null) {
      _selectedTextObjectId = null;
    }
    if (_selectedWatermarkId != null &&
        !_session.watermarks.any((item) => item.id == _selectedWatermarkId)) {
      _selectedWatermarkId = null;
    }
    if (_selectedImageWatermarkId != null &&
        _session.imageWatermarkById(_selectedImageWatermarkId!) == null) {
      _selectedImageWatermarkId = null;
    }
  }

  void _redoEdit() {
    if (!_session.redo()) return;
    if (_selectedImageObjectId != null &&
        _session.imageById(_selectedImageObjectId!) == null) {
      _selectedImageObjectId = null;
    }
    if (_selectedTextObjectId != null &&
        _session.textById(_selectedTextObjectId!) == null) {
      _selectedTextObjectId = null;
    }
    if (_selectedWatermarkId != null &&
        !_session.watermarks.any((item) => item.id == _selectedWatermarkId)) {
      _selectedWatermarkId = null;
    }
    if (_selectedImageWatermarkId != null &&
        _session.imageWatermarkById(_selectedImageWatermarkId!) == null) {
      _selectedImageWatermarkId = null;
    }
  }

  Future<void> _editSelectedWatermark() async {
    final id = _selectedWatermarkId;
    if (id == null) return;
    final initial =
        _session.watermarks.where((item) => item.id == id).firstOrNull;
    if (initial == null) return;
    final edited = await _watermarkDialog(initial: initial);
    if (edited != null && mounted) {
      setState(() => _session.updateWatermark(edited));
    }
  }

  void _removeSelectedWatermark() {
    final id = _selectedWatermarkId;
    if (id == null) return;
    setState(() {
      _session.removeWatermark(id);
      _selectedWatermarkId = null;
    });
  }

  Future<void> _addImageWatermark() async {
    if (_busy || _input == null) return;
    final watermark = await _imageWatermarkDialog();
    if (watermark == null || !mounted) return;
    if (!_session.addImageWatermark(watermark)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content:
                Text('The editing session cannot hold another watermark.')),
      );
      return;
    }
    setState(() => _selectedImageWatermarkId = watermark.id);
  }

  Future<void> _editSelectedImageWatermark() async {
    final id = _selectedImageWatermarkId;
    final initial = id == null ? null : _session.imageWatermarkById(id);
    if (initial == null) return;
    final watermark = await _imageWatermarkDialog(initial: initial);
    if (watermark != null && mounted) {
      setState(() => _session.updateImageWatermark(watermark));
    }
  }

  void _removeSelectedImageWatermark() {
    final id = _selectedImageWatermarkId;
    if (id == null) return;
    setState(() {
      _session.removeImageWatermark(id);
      _selectedImageWatermarkId = null;
    });
  }

  Future<PdfImageWatermark?> _imageWatermarkDialog(
      {PdfImageWatermark? initial}) async {
    final input = _input;
    if (input == null) return null;
    final pageCount = await _service.pageCount(input);
    if (!mounted) return null;
    final navigator = Navigator.of(context, rootNavigator: true);
    final rangeController = TextEditingController(
        text: initial?.pageNumbers.join(',') ?? '$_currentPage');
    final previewPageController = TextEditingController(text: '$_currentPage');
    ValidatedEditorImage? image;
    if (initial != null) {
      final file = File(initial.assetPath);
      if (await file.exists()) {
        image = ValidatedEditorImage(
          path: initial.assetPath,
          width: initial.pixelWidth,
          height: initial.pixelHeight,
          bytes: await file.length(),
          format: file.path.toLowerCase().endsWith('.png') ? 'png' : 'jpeg',
        );
      }
    }
    if (!mounted) {
      rangeController.dispose();
      previewPageController.dispose();
      return null;
    }
    var size = initial?.relativeSize ?? .24;
    var opacity = initial?.opacity ?? .35;
    var position = initial?.position ?? PdfImageWatermarkPosition.center;
    var margin = initial?.marginX ?? 24.0;
    var scope = initial == null
        ? 'current'
        : initial.pageNumbers.length == pageCount
            ? 'all'
            : initial.pageNumbers.length == 1 &&
                    initial.pageNumbers.single == _currentPage
                ? 'current'
                : 'custom';
    var pages = initial?.pageNumbers ?? [_currentPage];
    String? error;

    void refreshPages() {
      try {
        pages = switch (scope) {
          'current' => [_currentPage],
          'all' => List.generate(pageCount, (index) => index + 1),
          _ => PdfWatermarkPageRange.parse(rangeController.text, pageCount),
        };
        error = null;
      } on FormatException catch (exception) {
        pages = [];
        error = exception.message.toString();
      }
    }

    PdfImageWatermark? buildConfig() {
      refreshPages();
      if (image == null) {
        error = 'Choose a PNG or JPEG image.';
        return null;
      }
      final config = PdfImageWatermark(
        id: initial?.id ??
            'image-watermark-${DateTime.now().microsecondsSinceEpoch}',
        assetPath: image!.path,
        pixelWidth: image!.width,
        pixelHeight: image!.height,
        pageNumbers: pages,
        relativeSize: size,
        opacity: opacity,
        position: position,
        marginX: margin,
        marginY: margin,
      );
      error = validatePdfImageWatermark(config, pageCount);
      return error == null ? config : null;
    }

    final route = DialogRoute<PdfImageWatermark>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, dialogSetState) => AlertDialog(
          title: Text(
              initial == null ? 'Image watermark' : 'Edit image watermark'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OutlinedButton.icon(
                      key: const Key('pdf-image-watermark-pick'),
                      onPressed: () async {
                        final selection = await FilePicker.pickFiles(
                          type: FileType.custom,
                          allowedExtensions: const ['png', 'jpg', 'jpeg'],
                        );
                        if (selection.isEmpty) return;
                        final path = selection.first.path;
                        if (path == null) return;
                        try {
                          final imported = await _imageAssets.importFile(path);
                          if (!dialogContext.mounted) return;
                          dialogSetState(() {
                            image = imported;
                            error = null;
                          });
                        } on FormatException catch (exception) {
                          if (!dialogContext.mounted) return;
                          dialogSetState(
                              () => error = exception.message.toString());
                        }
                      },
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: Text(image == null
                          ? 'Select PNG or JPEG'
                          : 'Replace image'),
                    ),
                    if (image != null) ...[
                      const SizedBox(height: 12),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 150),
                        child:
                            Image.file(File(image!.path), fit: BoxFit.contain),
                      ),
                      Text(
                          '${image!.width} × ${image!.height} • ${_formatImageBytes(image!.bytes)}'),
                    ],
                    const SizedBox(height: 12),
                    Text('Size ${(size * 100).round()}%'),
                    Slider(
                        key: const Key('pdf-image-watermark-size'),
                        value: size,
                        min: .05,
                        max: .8,
                        onChanged: (value) =>
                            dialogSetState(() => size = value)),
                    Text('Opacity ${(opacity * 100).round()}%'),
                    Slider(
                        key: const Key('pdf-image-watermark-opacity'),
                        value: opacity,
                        min: .1,
                        max: 1,
                        onChanged: (value) =>
                            dialogSetState(() => opacity = value)),
                    DropdownButtonFormField<PdfImageWatermarkPosition>(
                      key: const Key('pdf-image-watermark-position'),
                      initialValue: position,
                      decoration: const InputDecoration(labelText: 'Placement'),
                      items: PdfImageWatermarkPosition.values
                          .map((item) => DropdownMenuItem(
                              value: item,
                              child: Text(_imageWatermarkPositionLabel(item))))
                          .toList(),
                      onChanged: (value) {
                        if (value != null) {
                          dialogSetState(() => position = value);
                        }
                      },
                    ),
                    Text('Safe margin ${margin.round()} pt'),
                    Slider(
                        key: const Key('pdf-image-watermark-margin'),
                        value: margin,
                        min: 0,
                        max: 72,
                        onChanged: (value) =>
                            dialogSetState(() => margin = value)),
                    DropdownButtonFormField<String>(
                      key: const Key('pdf-image-watermark-scope'),
                      initialValue: scope,
                      decoration: const InputDecoration(labelText: 'Apply to'),
                      items: const [
                        DropdownMenuItem(
                            value: 'current', child: Text('Current page')),
                        DropdownMenuItem(
                            value: 'all', child: Text('All pages')),
                        DropdownMenuItem(
                            value: 'custom', child: Text('Custom range'))
                      ],
                      onChanged: (value) => dialogSetState(() {
                        scope = value ?? 'current';
                        refreshPages();
                      }),
                    ),
                    if (scope == 'custom')
                      TextField(
                          key: const Key('pdf-image-watermark-range'),
                          controller: rangeController,
                          decoration: const InputDecoration(
                              labelText: 'Pages', hintText: '1-3,7,9-12'),
                          onChanged: (_) => dialogSetState(refreshPages)),
                    Text(
                        '${pages.length} page${pages.length == 1 ? '' : 's'} selected'),
                    TextField(
                        key: const Key('pdf-image-watermark-preview-page'),
                        controller: previewPageController,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Preview page')),
                    const SizedBox(height: 8),
                    const Text(
                        'Image watermarks are removable visual PDF Stamp annotations, not permanent security marks.'),
                    if (error != null)
                      Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(error!,
                              style: TextStyle(
                                  color: Theme.of(dialogContext)
                                      .colorScheme
                                      .error))),
                  ]),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel')),
            TextButton(
              key: const Key('pdf-image-watermark-preview'),
              onPressed: () {
                final config = buildConfig();
                final previewPage =
                    int.tryParse(previewPageController.text) ?? -1;
                if (config == null ||
                    !config.pageNumbers.contains(previewPage)) {
                  error ??= 'Preview page must be in the selected page range.';
                  dialogSetState(() {});
                  return;
                }
                _showImageWatermarkPreview(config, previewPage);
              },
              child: const Text('Preview'),
            ),
            FilledButton(
              key: const Key('pdf-image-watermark-apply'),
              onPressed: () {
                final config = buildConfig();
                if (config == null) {
                  dialogSetState(() {});
                  return;
                }
                Navigator.pop(dialogContext, config);
              },
              child: Text(initial == null ? 'Apply' : 'Save changes'),
            ),
          ],
        ),
      ),
    );
    final result = await navigator.push<PdfImageWatermark>(route);
    await route.completed;
    rangeController.dispose();
    previewPageController.dispose();
    return result;
  }

  String _imageWatermarkPositionLabel(PdfImageWatermarkPosition position) =>
      switch (position) {
        PdfImageWatermarkPosition.center => 'Center',
        PdfImageWatermarkPosition.topLeft => 'Top-left',
        PdfImageWatermarkPosition.topCenter => 'Top-center',
        PdfImageWatermarkPosition.topRight => 'Top-right',
        PdfImageWatermarkPosition.centerLeft => 'Center-left',
        PdfImageWatermarkPosition.centerRight => 'Center-right',
        PdfImageWatermarkPosition.bottomLeft => 'Bottom-left',
        PdfImageWatermarkPosition.bottomCenter => 'Bottom-center',
        PdfImageWatermarkPosition.bottomRight => 'Bottom-right',
      };

  String _formatImageBytes(int bytes) =>
      bytes < 1024 ? '$bytes B' : '${(bytes / 1024).toStringAsFixed(1)} KB';

  Future<void> _showImageWatermarkPreview(
      PdfImageWatermark watermark, int pageNumber) async {
    final input = _input;
    if (input == null) return;
    File? preview;
    try {
      preview = await _service.createImageWatermarkPreview(
          input: input, watermark: watermark, pageNumber: pageNumber);
      if (!mounted) return;
      await showDialog<void>(
          context: context,
          builder: (context) => Dialog.fullscreen(
                  child: SafeArea(
                      child: Column(children: [
                AppBar(
                    title: Text('Image watermark preview • page $pageNumber'),
                    leading: IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close))),
                Expanded(child: PdfViewer.file(preview!.path)),
              ]))));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not preview watermark: $error')));
      }
    } finally {
      final file = preview;
      if (file != null && await file.parent.exists()) {
        await file.parent.delete(recursive: true);
      }
    }
  }

  Future<void> _addTextWatermark() async {
    if (_busy || _input == null) return;
    final watermark = await _watermarkDialog();
    if (watermark == null || !mounted) return;
    if (!_session.addWatermark(watermark)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content:
                Text('The editing session cannot hold another watermark.')),
      );
      return;
    }
    setState(() {
      _selectedWatermarkId = watermark.id;
    });
  }

  Future<PdfTextWatermark?> _watermarkDialog(
      {PdfTextWatermark? initial}) async {
    final input = _input;
    if (input == null) return null;
    final pageCount = await _service.pageCount(input);
    if (!mounted) return null;
    final textController = TextEditingController(text: initial?.text ?? '');
    final rangeController =
        TextEditingController(text: initial?.pageNumbers.join(',') ?? '');
    final previewPageController = TextEditingController(text: '$_currentPage');
    var fontSize = initial?.fontSize ?? 48.0;
    var color = initial?.color ?? const Color(0xff808080);
    var opacity = initial?.opacity ?? .3;
    var angle = initial?.angleDegrees ?? 0.0;
    var position = initial?.position ?? PdfWatermarkPositionPreset.center;
    var scope = initial == null
        ? 'current'
        : initial.pageNumbers.length == pageCount
            ? 'all'
            : initial.pageNumbers.length == 1 &&
                    initial.pageNumbers.single == _currentPage
                ? 'current'
                : 'custom';
    String? error;
    List<int> selectedPages = initial?.pageNumbers ?? [_currentPage];

    void refreshSelectedPages() {
      try {
        selectedPages = switch (scope) {
          'current' => [_currentPage],
          'all' => List.generate(pageCount, (index) => index + 1),
          _ => PdfWatermarkPageRange.parse(rangeController.text, pageCount),
        };
        error = null;
      } on FormatException catch (exception) {
        error = exception.message;
      }
    }

    PdfTextWatermark? buildConfig() {
      refreshSelectedPages();
      if (error != null) return null;
      final watermark = PdfTextWatermark(
        id: initial?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
        text: textController.text.trim(),
        pageNumbers: selectedPages,
        fontSize: fontSize,
        color: color,
        opacity: opacity,
        angleDegrees: angle,
        position: position,
      );
      error = validatePdfTextWatermark(watermark, pageCount);
      return error == null ? watermark : null;
    }

    final route = DialogRoute<PdfTextWatermark>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(initial == null ? 'Text watermark' : 'Edit watermark'),
          content: SizedBox(
            width: 400,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                  key: const Key('pdf-watermark-text'),
                  controller: textController,
                  autofocus: true,
                  maxLength: 80,
                  maxLines: 1,
                  onChanged: (_) => update(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Watermark text',
                    helperText:
                        'Basic Latin, single line, up to 80 characters.',
                  ),
                ),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Font'),
                  subtitle: Text('Helvetica (supported by the PDF engine)'),
                ),
                Row(children: [
                  const Text('Size'),
                  Expanded(
                    child: Slider(
                      key: const Key('pdf-watermark-size'),
                      min: 8,
                      max: 96,
                      divisions: 88,
                      value: fontSize,
                      label: '${fontSize.round()} pt',
                      onChanged: (value) => update(() => fontSize = value),
                    ),
                  ),
                  Text('${fontSize.round()} pt'),
                ]),
                Wrap(spacing: 8, children: [
                  for (final preset in const [
                    Colors.black,
                    Colors.red,
                    Colors.blue,
                    Colors.green,
                    Colors.orange,
                    Colors.purple,
                    Color(0xff808080),
                  ])
                    InkWell(
                      onTap: () => update(() => color = preset),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: preset,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: color == preset
                                ? Theme.of(context).colorScheme.primary
                                : Colors.grey,
                            width: color == preset ? 3 : 1,
                          ),
                        ),
                      ),
                    ),
                  IconButton(
                    tooltip: 'Custom color',
                    onPressed: () async {
                      final chosen = await _pickColor(color);
                      if (chosen != null && context.mounted) {
                        update(() => color = chosen);
                      }
                    },
                    icon: Icon(Icons.color_lens_outlined, color: color),
                  ),
                ]),
                Row(children: [
                  const Text('Opacity'),
                  Expanded(
                    child: Slider(
                      key: const Key('pdf-watermark-opacity'),
                      min: .1,
                      max: 1,
                      divisions: 9,
                      value: opacity,
                      label: '${(opacity * 100).round()}%',
                      onChanged: (value) => update(() => opacity = value),
                    ),
                  ),
                  Text('${(opacity * 100).round()}%'),
                ]),
                Row(children: [
                  const Text('Angle'),
                  Expanded(
                    child: Slider(
                      key: const Key('pdf-watermark-angle'),
                      min: -90,
                      max: 90,
                      divisions: 180,
                      value: angle,
                      label: '${angle.round()}°',
                      onChanged: (value) => update(() => angle = value),
                    ),
                  ),
                  Text('${angle.round()}°'),
                ]),
                DropdownButtonFormField<PdfWatermarkPositionPreset>(
                  key: const Key('pdf-watermark-position'),
                  initialValue: position,
                  decoration: const InputDecoration(labelText: 'Position'),
                  items: const [
                    (PdfWatermarkPositionPreset.center, 'Center'),
                    (
                      PdfWatermarkPositionPreset.diagonalCenter,
                      'Diagonal center'
                    ),
                    (PdfWatermarkPositionPreset.topLeft, 'Top left'),
                    (PdfWatermarkPositionPreset.topCenter, 'Top center'),
                    (PdfWatermarkPositionPreset.topRight, 'Top right'),
                    (PdfWatermarkPositionPreset.bottomLeft, 'Bottom left'),
                    (PdfWatermarkPositionPreset.bottomCenter, 'Bottom center'),
                    (PdfWatermarkPositionPreset.bottomRight, 'Bottom right'),
                  ]
                      .map((item) => DropdownMenuItem(
                          value: item.$1, child: Text(item.$2)))
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      update(() {
                        position = value;
                        if (value ==
                            PdfWatermarkPositionPreset.diagonalCenter) {
                          angle = 45;
                        }
                      });
                    }
                  },
                ),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Layer'),
                  subtitle: Text('Foreground • above existing page content'),
                ),
                const Align(
                    alignment: Alignment.centerLeft, child: Text('Apply to')),
                SegmentedButton<String>(
                  key: const Key('pdf-watermark-scope'),
                  segments: const [
                    ButtonSegment(value: 'current', label: Text('Current')),
                    ButtonSegment(value: 'all', label: Text('All pages')),
                    ButtonSegment(value: 'custom', label: Text('Range')),
                  ],
                  selected: {scope},
                  onSelectionChanged: (value) => update(() {
                    scope = value.single;
                    refreshSelectedPages();
                  }),
                ),
                if (scope == 'custom')
                  TextField(
                    key: const Key('pdf-watermark-range'),
                    controller: rangeController,
                    decoration: InputDecoration(
                        labelText: 'Page range',
                        hintText: '1-3,7,9-12 (1–$pageCount)'),
                    onChanged: (_) => update(refreshSelectedPages),
                  ),
                const SizedBox(height: 8),
                if (scope == 'current')
                  Text('Current page: $_currentPage of $pageCount'),
                Text('Will affect ${selectedPages.length} page(s).'),
                TextField(
                  key: const Key('pdf-watermark-preview-page'),
                  controller: previewPageController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'Page to preview',
                      helperText: 'Preview renders the real PDF output.'),
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                  ),
              ]),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel')),
            TextButton(
              key: const Key('pdf-watermark-preview'),
              onPressed: () async {
                final watermark = buildConfig();
                final previewPage = int.tryParse(previewPageController.text);
                if (watermark == null ||
                    previewPage == null ||
                    !watermark.pageNumbers.contains(previewPage)) {
                  error ??= 'Choose a preview page included in this range.';
                  update(() {});
                  return;
                }
                update(() => error = null);
                await _showTextWatermarkPreview(watermark, previewPage);
              },
              child: const Text('Preview'),
            ),
            FilledButton(
              key: const Key('pdf-watermark-apply'),
              onPressed: () {
                final watermark = buildConfig();
                if (watermark == null) {
                  update(() {});
                  return;
                }
                Navigator.pop(dialogContext, watermark);
              },
              child: Text(initial == null ? 'Apply' : 'Save changes'),
            ),
          ],
        ),
      ),
    );
    final result = await Navigator.of(context, rootNavigator: true)
        .push<PdfTextWatermark>(route);
    // Navigator.push resolves as soon as the route is popped, before its
    // reverse transition removes the TextFields. Keep their controllers alive
    // until the dialog subtree has actually been disposed.
    await route.completed;
    textController.dispose();
    rangeController.dispose();
    previewPageController.dispose();
    return result;
  }

  Future<void> _showTextWatermarkPreview(
      PdfTextWatermark watermark, int pageNumber) async {
    final input = _input;
    if (input == null) return;
    File? preview;
    try {
      preview = await _service.createWatermarkPreview(
          input: input, watermark: watermark, pageNumber: pageNumber);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => Dialog.fullscreen(
          child: SafeArea(
            child: Column(children: [
              AppBar(
                title: Text(
                  'Watermark preview • page $pageNumber',
                  key: const Key('pdf-watermark-preview-title'),
                ),
                leading: IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close)),
              ),
              Expanded(child: PdfViewer.file(preview!.path)),
            ]),
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not preview watermark: $error')));
      }
    } finally {
      final file = preview;
      if (file != null) {
        final directory = file.parent;
        if (await directory.exists()) await directory.delete(recursive: true);
      }
    }
  }

  Widget _watermarkOverlay(
      PdfTextWatermark watermark, PdfPage page, Size scaledPageSize) {
    final bounds =
        PdfWatermarkGeometry.rectFor(watermark, page.width, page.height);
    final topLeft = PdfPoint(bounds.x, bounds.y + bounds.height)
        .toOffset(page: page, scaledPageSize: scaledPageSize);
    final bottomRight = PdfPoint(bounds.x + bounds.width, bounds.y)
        .toOffset(page: page, scaledPageSize: scaledPageSize);
    final left = math.min(topLeft.dx, bottomRight.dx);
    final top = math.min(topLeft.dy, bottomRight.dy);
    final width = (topLeft.dx - bottomRight.dx).abs();
    final height = (topLeft.dy - bottomRight.dy).abs();
    final selected = _selectedWatermarkId == watermark.id;
    final angle =
        (watermark.position == PdfWatermarkPositionPreset.diagonalCenter
                ? 45.0
                : watermark.angleDegrees) *
            math.pi /
            180;
    return Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: IgnorePointer(
        ignoring: !_tool.selectsObjects,
        child: GestureDetector(
          key: const Key('pdf-editor-watermark-object'),
          behavior: HitTestBehavior.translucent,
          onTap: _tool.selectsObjects
              ? () => setState(() => _selectedWatermarkId = watermark.id)
              : null,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: selected
                  ? Border.all(
                      color: Theme.of(context).colorScheme.primary, width: 1.5)
                  : null,
            ),
            child: Opacity(
              opacity: watermark.opacity,
              child: ClipRect(
                child: Transform.rotate(
                  angle: angle,
                  child: Center(
                    child: Text(
                      watermark.text,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.clip,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: watermark.color,
                        fontSize: watermark.fontSize *
                            scaledPageSize.width /
                            page.width,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _imageWatermarkOverlay(
      PdfImageWatermark watermark, PdfPage page, Size scaledPageSize) {
    final bounds =
        PdfImageWatermarkGeometry.rectFor(watermark, page.width, page.height);
    final topLeft = PdfPoint(bounds.x, bounds.y + bounds.height)
        .toOffset(page: page, scaledPageSize: scaledPageSize);
    final bottomRight = PdfPoint(bounds.x + bounds.width, bounds.y)
        .toOffset(page: page, scaledPageSize: scaledPageSize);
    final left = math.min(topLeft.dx, bottomRight.dx);
    final top = math.min(topLeft.dy, bottomRight.dy);
    final width = (topLeft.dx - bottomRight.dx).abs();
    final height = (topLeft.dy - bottomRight.dy).abs();
    final selected = _selectedImageWatermarkId == watermark.id;
    return Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: IgnorePointer(
        ignoring: !_tool.selectsObjects,
        child: GestureDetector(
          key: ValueKey('pdf-editor-image-watermark-${watermark.id}'),
          behavior: HitTestBehavior.translucent,
          onTap: _tool.selectsObjects
              ? () => setState(() => _selectedImageWatermarkId = watermark.id)
              : null,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: selected
                  ? Border.all(
                      color: Theme.of(context).colorScheme.primary, width: 1.5)
                  : null,
            ),
            child: Opacity(
              opacity: watermark.opacity,
              child: Image.file(File(watermark.assetPath), fit: BoxFit.fill),
            ),
          ),
        ),
      ),
    );
  }

  Future<PdfTextObject?> _editTextDialog({PdfTextObject? initial}) async {
    final controller = TextEditingController(text: initial?.text ?? '');
    var fontSize = initial?.fontSize ?? 18.0;
    var color = initial?.color ?? const Color(0xff202124);
    var opacity = initial?.opacity ?? 1.0;
    var bold = initial?.bold ?? false;
    var italic = initial?.italic ?? false;
    var alignment = initial?.alignment ?? PdfTextAlignment.left;
    final edited = await showDialog<PdfTextObject>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(initial == null ? 'Add visual text' : 'Edit text'),
          content: SizedBox(
            width: 360,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                  controller: controller,
                  autofocus: true,
                  minLines: 1,
                  maxLines: 5,
                  maxLength: 500,
                  onChanged: (_) => update(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Text',
                    helperText:
                        'Exported text is a visual stamp, not searchable or selectable PDF text.',
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  constraints: const BoxConstraints(minHeight: 54),
                  width: double.infinity,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: Theme.of(context).dividerColor),
                  ),
                  child: Text(
                    controller.text.isEmpty ? 'Preview' : controller.text,
                    textAlign: switch (alignment) {
                      PdfTextAlignment.left => TextAlign.left,
                      PdfTextAlignment.center => TextAlign.center,
                      PdfTextAlignment.right => TextAlign.right,
                    },
                    style: TextStyle(
                      color: color.withValues(alpha: opacity),
                      fontSize: fontSize,
                      fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                      fontStyle: italic ? FontStyle.italic : FontStyle.normal,
                    ),
                  ),
                ),
                Row(children: [
                  const Text('Size'),
                  Expanded(
                    child: Slider(
                      min: 8,
                      max: 72,
                      divisions: 64,
                      value: fontSize,
                      label: '${fontSize.round()} pt',
                      onChanged: (value) => update(() => fontSize = value),
                    ),
                  ),
                  Text('${fontSize.round()}'),
                ]),
                Wrap(spacing: 4, children: [
                  for (final preset in const [
                    Color(0xff202124),
                    Colors.black,
                    Colors.red,
                    Colors.blue,
                    Colors.green,
                    Colors.orange,
                    Colors.purple,
                    Colors.white,
                  ])
                    InkWell(
                      onTap: () => update(() => color = preset),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: preset,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: color == preset
                                ? Theme.of(context).colorScheme.primary
                                : Colors.grey,
                            width: color == preset ? 3 : 1,
                          ),
                        ),
                      ),
                    ),
                  IconButton(
                    tooltip: 'Custom color',
                    onPressed: () async {
                      final chosen = await _pickColor(color);
                      if (chosen != null) update(() => color = chosen);
                    },
                    icon: Icon(Icons.color_lens_outlined, color: color),
                  ),
                ]),
                Row(children: [
                  const Text('Opacity'),
                  Expanded(
                    child: Slider(
                      min: 0.1,
                      max: 1,
                      divisions: 9,
                      value: opacity,
                      label: '${(opacity * 100).round()}%',
                      onChanged: (value) => update(() => opacity = value),
                    ),
                  ),
                  Text('${(opacity * 100).round()}%'),
                ]),
                Wrap(alignment: WrapAlignment.center, children: [
                  FilterChip(
                    label: const Text('Bold'),
                    selected: bold,
                    onSelected: (value) => update(() => bold = value),
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    label: const Text('Italic'),
                    selected: italic,
                    onSelected: (value) => update(() => italic = value),
                  ),
                ]),
                SegmentedButton<PdfTextAlignment>(
                  segments: const [
                    ButtonSegment(
                        value: PdfTextAlignment.left, label: Text('Left')),
                    ButtonSegment(
                        value: PdfTextAlignment.center, label: Text('Center')),
                    ButtonSegment(
                        value: PdfTextAlignment.right, label: Text('Right')),
                  ],
                  selected: {alignment},
                  onSelectionChanged: (value) =>
                      update(() => alignment = value.single),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                final text = controller.text.trim();
                if (text.isEmpty) return;
                Navigator.pop(
                  dialogContext,
                  (initial ??
                          PdfTextObject(
                            id: DateTime.now()
                                .microsecondsSinceEpoch
                                .toString(),
                            pageNumber: 1,
                            text: text,
                            x: 0,
                            y: 0,
                            width: 0.45,
                            height: 0.12,
                          ))
                      .copyWith(
                    text: text,
                    fontSize: fontSize,
                    color: color,
                    opacity: opacity,
                    bold: bold,
                    italic: italic,
                    alignment: alignment,
                  ),
                );
              },
              child: Text(initial == null ? 'Place text' : 'Save changes'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    return edited;
  }

  Future<Color?> _pickColor(Color initial) async {
    final hsv = HSVColor.fromColor(initial);
    var hue = hsv.hue;
    var saturation = hsv.saturation;
    var brightness = hsv.value;
    return showDialog<Color>(
      context: context,
      builder: (context) => StatefulBuilder(builder: (context, update) {
        final color = HSVColor.fromAHSV(1, hue.clamp(0, 360),
                saturation.clamp(0, 1), brightness.clamp(0, 1))
            .toColor();
        return AlertDialog(
          title: const Text('Custom text color'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            CircleAvatar(backgroundColor: color),
            _colorSettingSlider(
                label: 'Hue',
                value: hue,
                max: 360,
                onChanged: (value) => update(() => hue = value)),
            _colorSettingSlider(
                label: 'Saturation',
                value: saturation,
                max: 1,
                onChanged: (value) => update(() => saturation = value)),
            _colorSettingSlider(
                label: 'Brightness',
                value: brightness,
                max: 1,
                onChanged: (value) => update(() => brightness = value)),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(context, color),
                child: const Text('Use color')),
          ],
        );
      }),
    );
  }

  Future<void> _beginTextPlacement() async {
    if (_busy) return;
    final value = await _editTextDialog();
    if (value == null || !mounted) return;
    setState(() {
      _textToPlace = value.text;
      _pendingTextStyle = value;
      _tool = PdfEditorMode.placeText;
      _draft = null;
      _selectedText = null;
    });
  }

  PdfTextObject? _pendingTextStyle;

  Future<void> _editSelectedText() async {
    final id = _selectedTextObjectId;
    final object = id == null ? null : _session.textById(id);
    if (object == null || _busy) return;
    final edited = await _editTextDialog(initial: object);
    if (edited == null || !mounted) return;
    setState(() => _session.updateText(edited));
  }

  void _deleteSelectedText() {
    final id = _selectedTextObjectId;
    if (id == null) return;
    setState(() {
      _session.removeText(id);
      _selectedTextObjectId = null;
    });
  }

  void _moveTextObject(String id, Offset delta, PdfPage page, Size pageSize,
      {bool resize = false}) {
    final object = _session.textById(id);
    if (object == null) return;
    final zero = _point(Offset.zero, page, pageSize);
    final moved = _point(delta, page, pageSize);
    final dx = moved.x - zero.x;
    final dy = moved.y - zero.y;
    final top = object.y + object.height;
    final nextBottom = (object.y + dy).clamp(0.0, top - 0.025);
    final next = resize
        ? object.copyWith(
            width: (object.width + dx).clamp(0.04, 1 - object.x),
            y: nextBottom,
            height: top - nextBottom,
          )
        : object.copyWith(
            x: (object.x + dx).clamp(0.0, 1 - object.width),
            y: (object.y + dy).clamp(0.0, 1 - object.height),
          );
    setState(() => _session.updateText(next, recordUndo: false));
  }

  void _placeText(Offset local, PdfPage page, Size pageSize) {
    final text = _textToPlace;
    if (text == null) return;
    final point = _point(local, page, pageSize);
    final x = point.x.clamp(0.0, 0.98).toDouble();
    final y = (point.y - 0.12).clamp(0.0, 0.98).toDouble();
    final maxWidth = (1 - x).clamp(0.02, 0.55).toDouble();
    final height = 0.12.clamp(0.02, 1 - y).toDouble();
    final style = _pendingTextStyle ??
        PdfTextObject(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          pageNumber: page.pageNumber,
          text: text,
          x: x,
          y: y,
          width: maxWidth,
          height: height,
        );
    final added = _session.addText(style.copyWith(
      pageNumber: page.pageNumber,
      x: x,
      y: y,
      width: maxWidth,
      height: height,
    ));
    if (!added) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:
              Text('A document can contain up to 100 pending text objects.')));
      return;
    }
    setState(() {
      _currentPage = page.pageNumber;
      _textToPlace = null;
      _pendingTextStyle = null;
      _tool = PdfEditorMode.pan;
    });
  }

  void _onTextSelectionChanged(PdfTextSelection selection) {
    final request = ++_selectionRequest;
    if (_tool != PdfEditorMode.selectText || !selection.hasSelectedText) {
      if (_selectedText != null && mounted) {
        setState(() => _selectedText = null);
      }
      return;
    }
    selection.getSelectedText().then((text) {
      if (!mounted ||
          request != _selectionRequest ||
          _tool != PdfEditorMode.selectText) {
        return;
      }
      setState(() => _selectedText = text.trim().isEmpty ? null : text);
    }).catchError((Object error) {
      debugPrint('PDF text selection read failed (${error.runtimeType}).');
    });
  }

  Future<void> _copySelectedText() async {
    if (_tool != PdfEditorMode.selectText ||
        !_viewerController.isReady ||
        !_viewerController.textSelectionDelegate.hasSelectedText) {
      return;
    }
    final copied = await PdfEditorSelectionActions.copy(
        _viewerController.textSelectionDelegate);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(copied ? 'Text copied' : 'Text could not be copied'),
    ));
  }

  Future<void> _clearTextSelection() async {
    if (!_viewerController.isReady) return;
    await _viewerController.textSelectionDelegate.clearTextSelection();
    if (mounted) setState(() => _selectedText = null);
  }

  Future<void> _checkCurrentPageText() async {
    if (_tool != PdfEditorMode.selectText ||
        !_viewerController.isReady ||
        _currentPage < 1) {
      return;
    }
    final page = _currentPage;
    setState(() {
      _checkingPageText = true;
      _textStatusPage = page;
    });
    try {
      final text = await _textSearch.loadText(pageNumber: page);
      if (!mounted ||
          _tool != PdfEditorMode.selectText ||
          _currentPage != page) {
        return;
      }
      setState(() {
        _checkingPageText = false;
        _textStatusPage =
            text != null && text.fullText.trim().isNotEmpty ? null : page;
      });
    } catch (error) {
      debugPrint('PDF page text check failed (${error.runtimeType}).');
      if (mounted && _currentPage == page) {
        setState(() {
          _checkingPageText = false;
          _textStatusPage = null;
        });
      }
    }
  }

  Future<bool> _confirmDiscard() async {
    if (!_hasChanges) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard pending edits?'),
        content: const Text(
            'Your unsaved drawing and text additions will be discarded. The original PDF remains unchanged.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep editing')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Discard')),
        ],
      ),
    );
    return discard ?? false;
  }

  Future<void> _handleBack() async {
    if (_busy || !mounted) return;
    if (await _confirmDiscard() && mounted) context.pop();
  }

  PdfNormalizedPoint _point(Offset local, PdfPage page, Size pageSize) {
    final point = local.toPdfPoint(page: page, scaledPageSize: pageSize);
    return PdfNormalizedPoint(point.x / page.width, point.y / page.height);
  }

  void _start(Offset local, PdfPage page, Size pageSize) {
    final point = _point(local, page, pageSize);
    if (_currentPage != page.pageNumber) {
      setState(() => _currentPage = page.pageNumber);
    }
    if (_tool.erasesPendingStrokes) {
      _lastEraserPoint = point;
      _eraseAt(point, page);
    } else if (_tool.capturesDrawing) {
      setState(() => _draft = PdfFreehandStroke(
          pageNumber: page.pageNumber,
          points: [point],
          color: _penColor,
          width: _penWidth,
          opacity: _penOpacity));
    }
  }

  void _update(Offset local, PdfPage page, Size pageSize) {
    final point = _point(local, page, pageSize);
    if (_tool.erasesPendingStrokes) {
      final previous = _lastEraserPoint;
      _lastEraserPoint = point;
      _eraseAlong(previous, point, page);
      return;
    }
    final draft = _draft;
    if (draft == null || draft.pageNumber != page.pageNumber) return;
    setState(() => _draft = PdfFreehandStroke(
        pageNumber: draft.pageNumber,
        points: [...draft.points, point],
        color: draft.color,
        width: draft.width,
        opacity: draft.opacity));
  }

  void _eraseAt(PdfNormalizedPoint point, PdfPage page) {
    final index = _session.hitTest(
        pageNumber: page.pageNumber,
        point: point,
        pageWidth: page.width,
        pageHeight: page.height);
    if (index >= 0) setState(() => _session.removeAt(index));
  }

  void _eraseAlong(
      PdfNormalizedPoint? previous, PdfNormalizedPoint current, PdfPage page) {
    if (previous == null) {
      _eraseAt(current, page);
      return;
    }
    final dx = (current.x - previous.x) * page.width;
    final dy = (current.y - previous.y) * page.height;
    final steps = (Offset(dx, dy).distance / 6).ceil().clamp(1, 256);
    var changed = false;
    for (var step = 1; step <= steps; step++) {
      final t = step / steps;
      final point = PdfNormalizedPoint(
          previous.x + (current.x - previous.x) * t,
          previous.y + (current.y - previous.y) * t);
      final index = _session.hitTest(
          pageNumber: page.pageNumber,
          point: point,
          pageWidth: page.width,
          pageHeight: page.height);
      if (index >= 0) {
        _session.removeAt(index);
        changed = true;
      }
    }
    if (changed && mounted) setState(() {});
  }

  void _finish() {
    final stroke = _draft;
    if (stroke != null) _session.add(stroke);
    setState(() => _draft = null);
    _lastEraserPoint = null;
  }

  Future<void> _clearPage() async {
    if (_session.strokesOnPage(_currentPage).isEmpty) return;
    final clear = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Clear page $_currentPage?'),
        content: const Text(
            'This removes only pending drawing strokes from this page. Original PDF content and annotations are not erased.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Clear page')),
        ],
      ),
    );
    if (clear == true && mounted) {
      setState(() => _session.clearPage(_currentPage));
    }
  }

  Future<void> _zoomBy(double factor) async {
    if (!_viewerController.isReady) return;
    final zoom = (_viewerController.currentZoom * factor)
        .clamp(_viewerController.minScale, _viewerController.maxScale)
        .toDouble();
    if ((zoom - _viewerController.currentZoom).abs() < 0.001) return;
    final center = _viewerController.visibleRect.center;
    final view = _viewerController.viewSize;
    await _viewerController.goToPosition(
      documentOffset: Offset(center.dx - view.width / (2 * zoom),
          center.dy - view.height / (2 * zoom)),
      zoom: zoom,
    );
    _updateZoomPercent();
  }

  Future<void> _chooseCustomColor() async {
    final initial = HSVColor.fromColor(_penColor);
    var hue = initial.hue;
    var saturation = initial.saturation;
    var brightness = initial.value;
    final chosen = await showDialog<Color>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final preview = HSVColor.fromColor(_penColor)
              .withHue(hue.clamp(0.0, 360.0))
              .withSaturation(saturation.clamp(0.0, 1.0))
              .withValue(brightness.clamp(0.0, 1.0));
          return AlertDialog(
            title: const Text('Choose a custom color'),
            content: SizedBox(
              width: 320,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                CircleAvatar(radius: 24, backgroundColor: preview.toColor()),
                _colorSettingSlider(
                    label: 'Hue',
                    value: hue.clamp(0.0, 360.0),
                    max: 360,
                    onChanged: (value) => setDialogState(() => hue = value)),
                _colorSettingSlider(
                    label: 'Saturation',
                    value: saturation.clamp(0.0, 1.0),
                    max: 1,
                    onChanged: (value) =>
                        setDialogState(() => saturation = value)),
                _colorSettingSlider(
                    label: 'Brightness',
                    value: brightness.clamp(0.0, 1.0),
                    max: 1,
                    onChanged: (value) =>
                        setDialogState(() => brightness = value)),
              ]),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel')),
              FilledButton(
                  onPressed: () => Navigator.pop(context, preview.toColor()),
                  child: const Text('Use color')),
            ],
          );
        },
      ),
    );
    if (chosen != null && mounted) setState(() => _penColor = chosen);
  }

  Widget _colorSettingSlider({
    required String label,
    required double value,
    required double max,
    required ValueChanged<double> onChanged,
  }) =>
      Row(children: [
        SizedBox(width: 82, child: Text(label)),
        Expanded(
          child: Slider(
            min: 0,
            max: max,
            value: value,
            onChanged: onChanged,
          ),
        ),
      ]);

  Future<void> _save() async {
    final input = _input;
    if (input == null || !_canExport) return;
    setState(() {
      _busy = true;
      _error = null;
      _exportProgress = null;
      _cancelToken = CancellationToken();
    });
    try {
      final result = await _service.export(
        input: input,
        session: _session,
        operationId: DateTime.now().microsecondsSinceEpoch.toString(),
        cancellation: _cancelToken,
        onProgress: (progress) {
          if (mounted) setState(() => _exportProgress = progress);
        },
      );
      await _history.add(result);
      _session.discard();
      await _imageAssets.dispose();
      if (mounted) context.push('/pdf-result', extra: result);
    } catch (error) {
      if (mounted) {
        final message = error is ProcessingFailure
            ? error.message
            : PdfEditorError.from(error).message;
        setState(() => _error = message);
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _cancelToken = null;
          _exportProgress = null;
        });
      }
    }
  }

  @override
  void dispose() {
    widget.testController?._detach();
    _viewerController.removeListener(_updateZoomPercent);
    _textSearch.dispose();
    _history.close();
    _service.dispose();
    _imageAssets.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_hasChanges && !_busy,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _handleBack();
        },
        child: Scaffold(
          appBar: AppBar(
            leading: IconButton(
                tooltip: 'Back',
                onPressed: _busy ? null : _handleBack,
                icon: const Icon(Icons.arrow_back)),
            title: const Text('Draw on PDF'),
            actions: [
              if (_busy)
                IconButton(
                    tooltip: 'Cancel export',
                    onPressed: () => _cancelToken?.cancel(),
                    icon: const Icon(Icons.close)),
              IconButton(
                  tooltip: 'Choose PDF',
                  onPressed: _busy ? null : _pick,
                  icon: const Icon(Icons.folder_open_outlined)),
            ],
          ),
          body: _input == null
              ? _openingInput
                  ? const Center(child: CircularProgressIndicator())
                  : _inputError != null
                      ? _documentFailure(PdfEditorError.from(_inputError!),
                          viewer: false)
                      : Center(
                          child: FilledButton.icon(
                              onPressed: _pick,
                              icon: const Icon(Icons.picture_as_pdf_outlined),
                              label: const Text('Open PDF')))
              : _viewerFailed
                  ? _documentFailure(PdfEditorError.from(_viewerError ?? ''),
                      viewer: true)
                  : Column(children: [
                      _toolbar(context),
                      if (_busy && _exportProgress != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 4),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              LinearProgressIndicator(
                                  value: _exportProgress!.fraction),
                              Text(_exportProgress!.message,
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.bodySmall),
                            ],
                          ),
                        ),
                      if (_signatureCount > 0)
                        MaterialBanner(
                          leading: const Icon(Icons.warning_amber_outlined),
                          content: Text(
                              'This PDF has $_signatureCount digital signature(s). Rewriting it may invalidate them; verify signatures independently after export.'),
                          actions: const [SizedBox.shrink()],
                        ),
                      Expanded(
                        child: PdfViewer.file(
                          _input!.path,
                          key: ValueKey('${_input!.path}:$_viewerRetry'),
                          controller: _viewerController,
                          params: PdfViewerParams(
                            annotationRenderingMode:
                                PdfAnnotationRenderingMode.annotationAndForms,
                            panEnabled: _tool.navigatesDocument,
                            scaleEnabled: _tool.navigatesDocument,
                            textSelectionParams: PdfTextSelectionParams(
                              enabled: _tool.selectsText,
                              enableSelectionHandles: true,
                              onTextSelectionChange: _onTextSelectionChanged,
                            ),
                            errorBannerBuilder: _viewerErrorBanner,
                            onViewerReady: (_, __) {
                              _updateZoomPercent();
                              _checkCurrentPageText();
                            },
                            onPageChanged: (page) {
                              setState(() => _currentPage = page ?? 1);
                              if (_tool.selectsText) _checkCurrentPageText();
                            },
                            pageOverlaysBuilder: (context, pageRect, page) {
                              final pageStrokes = [
                                ..._session.strokes.where((stroke) =>
                                    stroke.pageNumber == page.pageNumber),
                                if (_draft?.pageNumber == page.pageNumber)
                                  _draft!,
                              ];
                              final interactive = (_tool.capturesDrawing ||
                                      _tool.erasesPendingStrokes) &&
                                  !_busy &&
                                  !_viewerFailed;
                              final textObjects = _session.textObjects
                                  .where((object) =>
                                      object.pageNumber == page.pageNumber)
                                  .toList();
                              final imageObjects = _session.imageObjects
                                  .where((object) =>
                                      object.pageNumber == page.pageNumber)
                                  .toList();
                              return [
                                for (final object in textObjects)
                                  Positioned(
                                    left: PdfPoint(
                                            object.x * page.width,
                                            (object.y + object.height) *
                                                page.height)
                                        .toOffset(
                                            page: page,
                                            scaledPageSize: pageRect.size)
                                        .dx,
                                    top: PdfPoint(
                                            object.x * page.width,
                                            (object.y + object.height) *
                                                page.height)
                                        .toOffset(
                                            page: page,
                                            scaledPageSize: pageRect.size)
                                        .dy,
                                    width: object.width * pageRect.width,
                                    height: object.height * pageRect.height,
                                    child: GestureDetector(
                                      key: const Key('pdf-editor-text-object'),
                                      behavior: HitTestBehavior.translucent,
                                      onTap: _tool.selectsObjects
                                          ? () => setState(() {
                                                _selectedTextObjectId =
                                                    object.id;
                                                _currentPage =
                                                    object.pageNumber;
                                              })
                                          : null,
                                      onPanStart: _tool.selectsObjects && !_busy
                                          ? (_) {
                                              setState(() {
                                                _selectedTextObjectId =
                                                    object.id;
                                                _resizingTextObject = false;
                                                _session.beginTextEdit();
                                              });
                                            }
                                          : null,
                                      onPanUpdate:
                                          _tool.selectsObjects && !_busy
                                              ? (details) => _moveTextObject(
                                                    object.id,
                                                    details.delta,
                                                    page,
                                                    pageRect.size,
                                                    resize: _resizingTextObject,
                                                  )
                                              : null,
                                      onPanEnd: _tool.selectsObjects
                                          ? (_) => setState(() {
                                                _resizingTextObject = false;
                                              })
                                          : null,
                                      child: Stack(
                                        clipBehavior: Clip.none,
                                        children: [
                                          Positioned.fill(
                                            child: Opacity(
                                              opacity: object.opacity,
                                              child: Text(
                                                object.text,
                                                maxLines: null,
                                                textAlign: switch (
                                                    object.alignment) {
                                                  PdfTextAlignment.left =>
                                                    TextAlign.left,
                                                  PdfTextAlignment.center =>
                                                    TextAlign.center,
                                                  PdfTextAlignment.right =>
                                                    TextAlign.right,
                                                },
                                                style: TextStyle(
                                                  color: Color(
                                                      object.color.toARGB32()),
                                                  fontSize: object.fontSize *
                                                      pageRect.height /
                                                      page.height,
                                                  fontWeight: object.bold
                                                      ? FontWeight.bold
                                                      : FontWeight.normal,
                                                  fontStyle: object.italic
                                                      ? FontStyle.italic
                                                      : FontStyle.normal,
                                                ),
                                              ),
                                            ),
                                          ),
                                          if (_tool.selectsObjects &&
                                              _selectedTextObjectId ==
                                                  object.id)
                                            Positioned.fill(
                                              child: DecoratedBox(
                                                decoration: BoxDecoration(
                                                  border: Border.all(
                                                    color: Theme.of(context)
                                                        .colorScheme
                                                        .primary,
                                                    width: 1.5,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          if (_tool.selectsObjects &&
                                              _selectedTextObjectId ==
                                                  object.id)
                                            Positioned(
                                              right: 2,
                                              bottom: 2,
                                              child: GestureDetector(
                                                behavior:
                                                    HitTestBehavior.opaque,
                                                onPanStart: _busy
                                                    ? null
                                                    : (_) {
                                                        _resizingTextObject =
                                                            true;
                                                        _session
                                                            .beginTextEdit();
                                                      },
                                                onPanUpdate: _busy
                                                    ? null
                                                    : (details) =>
                                                        _moveTextObject(
                                                          object.id,
                                                          details.delta,
                                                          page,
                                                          pageRect.size,
                                                          resize: true,
                                                        ),
                                                onPanEnd: (_) => setState(() {
                                                  _resizingTextObject = false;
                                                }),
                                                child: Container(
                                                  width: 20,
                                                  height: 20,
                                                  decoration: BoxDecoration(
                                                    color: Theme.of(context)
                                                        .colorScheme
                                                        .primary,
                                                    shape: BoxShape.circle,
                                                  ),
                                                  child: const Icon(
                                                    Icons.open_in_full,
                                                    size: 12,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                for (final object in imageObjects)
                                  Positioned(
                                    left: PdfPoint(
                                            object.x * page.width,
                                            (object.y + object.height) *
                                                page.height)
                                        .toOffset(
                                            page: page,
                                            scaledPageSize: pageRect.size)
                                        .dx,
                                    top: PdfPoint(
                                            object.x * page.width,
                                            (object.y + object.height) *
                                                page.height)
                                        .toOffset(
                                            page: page,
                                            scaledPageSize: pageRect.size)
                                        .dy,
                                    width: object.width * pageRect.width,
                                    height: object.height * pageRect.height,
                                    child: GestureDetector(
                                      key: const Key('pdf-editor-image-object'),
                                      behavior: HitTestBehavior.translucent,
                                      onTap: _tool.selectsObjects
                                          ? () => setState(() {
                                                _selectedImageObjectId =
                                                    object.id;
                                                _selectedTextObjectId = null;
                                                _currentPage =
                                                    object.pageNumber;
                                              })
                                          : null,
                                      onPanStart: _tool.selectsObjects && !_busy
                                          ? (_) {
                                              setState(() {
                                                _selectedImageObjectId =
                                                    object.id;
                                                _selectedTextObjectId = null;
                                                _resizingTextObject = false;
                                                _session.beginImageEdit();
                                              });
                                            }
                                          : null,
                                      onPanUpdate:
                                          _tool.selectsObjects && !_busy
                                              ? (details) => _moveImageObject(
                                                  object.id,
                                                  details.delta,
                                                  page,
                                                  pageRect.size,
                                                  resize: _resizingTextObject)
                                              : null,
                                      onPanEnd: _tool.selectsObjects
                                          ? (_) => setState(
                                              () => _resizingTextObject = false)
                                          : null,
                                      child: Stack(
                                          clipBehavior: Clip.none,
                                          children: [
                                            Positioned.fill(
                                                child: Opacity(
                                                    opacity: object.opacity,
                                                    child: Image.file(
                                                        File(object.assetPath),
                                                        fit: BoxFit.fill,
                                                        errorBuilder: (_, __,
                                                                ___) =>
                                                            const Icon(Icons
                                                                .broken_image_outlined)))),
                                            if (_tool.selectsObjects &&
                                                _selectedImageObjectId ==
                                                    object.id)
                                              Positioned.fill(
                                                  child: DecoratedBox(
                                                      decoration: BoxDecoration(
                                                          border: Border.all(
                                                              color: Theme.of(
                                                                      context)
                                                                  .colorScheme
                                                                  .primary,
                                                              width: 1.5)))),
                                            if (_tool.selectsObjects &&
                                                _selectedImageObjectId ==
                                                    object.id)
                                              Positioned(
                                                  right: 2,
                                                  bottom: 2,
                                                  child: GestureDetector(
                                                    key: const Key(
                                                        'pdf-editor-image-resize-handle'),
                                                    behavior:
                                                        HitTestBehavior.opaque,
                                                    onPanStart: _busy
                                                        ? null
                                                        : (_) {
                                                            _resizingTextObject =
                                                                true;
                                                            _session
                                                                .beginImageEdit();
                                                          },
                                                    onPanUpdate: _busy
                                                        ? null
                                                        : (details) =>
                                                            _moveImageObject(
                                                                object.id,
                                                                details.delta,
                                                                page,
                                                                pageRect.size,
                                                                resize: true),
                                                    onPanEnd: (_) => setState(
                                                        () =>
                                                            _resizingTextObject =
                                                                false),
                                                    child: Container(
                                                        width: 20,
                                                        height: 20,
                                                        decoration:
                                                            BoxDecoration(
                                                                color: Theme.of(
                                                                        context)
                                                                    .colorScheme
                                                                    .primary,
                                                                shape: BoxShape
                                                                    .circle),
                                                        child: const Icon(
                                                            Icons.open_in_full,
                                                            size: 12,
                                                            color:
                                                                Colors.white)),
                                                  )),
                                          ]),
                                    ),
                                  ),
                                for (final watermark in _session.watermarks
                                    .where((item) => item.pageNumbers
                                        .contains(page.pageNumber)))
                                  _watermarkOverlay(
                                      watermark, page, pageRect.size),
                                for (final watermark in _session.imageWatermarks
                                    .where((item) =>
                                        item.enabled &&
                                        item.pageNumbers
                                            .contains(page.pageNumber)))
                                  _imageWatermarkOverlay(
                                      watermark, page, pageRect.size),
                                Positioned.fill(
                                  child: GestureDetector(
                                    key: ValueKey(
                                        'pdf-editor-page-overlay-${page.pageNumber}'),
                                    behavior: HitTestBehavior.translucent,
                                    onTapDown: _tool == PdfEditorMode.placeText
                                        ? (details) => _placeText(
                                            details.localPosition,
                                            page,
                                            pageRect.size)
                                        : _tool == PdfEditorMode.placeImage
                                            ? (details) => _placeImage(
                                                details.localPosition,
                                                page,
                                                pageRect.size)
                                            : null,
                                    onPanStart: !interactive
                                        ? null
                                        : (details) => _start(
                                            details.localPosition,
                                            page,
                                            pageRect.size),
                                    onPanUpdate: !interactive
                                        ? null
                                        : (details) => _update(
                                            details.localPosition,
                                            page,
                                            pageRect.size),
                                    onPanEnd: !interactive
                                        ? null
                                        : (_) {
                                            if (_tool.capturesDrawing) {
                                              _finish();
                                            } else {
                                              _lastEraserPoint = null;
                                            }
                                          },
                                    onPanCancel: !interactive
                                        ? null
                                        : _tool.capturesDrawing
                                            ? () =>
                                                setState(() => _draft = null)
                                            : () => _lastEraserPoint = null,
                                    child: IgnorePointer(
                                      ignoring: true,
                                      child: CustomPaint(
                                          painter: _StrokePainter(page,
                                              pageRect.size, pageStrokes)),
                                    ),
                                  ),
                                ),
                              ];
                            },
                          ),
                        ),
                      ),
                      if (_tool.selectsText) _selectionPanel(context),
                      if (_textStatusPage == _currentPage && _tool.selectsText)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          child: Text(
                            _checkingPageText
                                ? 'Checking page text…'
                                : 'No selectable text found on this page. This page may contain scanned images.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      if (_error != null)
                        Padding(
                            padding: const EdgeInsets.all(8),
                            child: Text(_error!,
                                style: TextStyle(
                                    color:
                                        Theme.of(context).colorScheme.error))),
                      SafeArea(
                        top: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                          child: SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              key: const Key('pdf-editor-save-copy'),
                              onPressed: _busy || !_canExport ? null : _save,
                              icon: _busy
                                  ? const SizedBox.square(
                                      dimension: 18,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2))
                                  : const Icon(Icons.save_outlined),
                              label: Text(
                                  _busy ? 'Saving copy…' : 'Save as new PDF'),
                            ),
                          ),
                        ),
                      ),
                    ]),
        ),
      );

  Widget _toolbar(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child:
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                _toolButton(PdfEditorMode.pen, Icons.edit_outlined, 'Pen'),
                _toolButton(
                    PdfEditorMode.eraser, Icons.backspace_outlined, 'Eraser'),
                _toolButton(PdfEditorMode.pan, Icons.pan_tool_alt_outlined,
                    'Pan and zoom'),
                _toolButton(
                    PdfEditorMode.selectText, Icons.text_fields, 'Select text'),
                _toolButton(PdfEditorMode.selectObject, Icons.select_all,
                    'Select object'),
                IconButton(
                    tooltip: 'Add text',
                    onPressed:
                        _busy || _input == null ? null : _beginTextPlacement,
                    icon: const Icon(Icons.add_comment_outlined)),
                IconButton(
                    key: const Key('pdf-editor-insert-image'),
                    tooltip: 'Insert image',
                    onPressed: _busy || _input == null ? null : _insertImage,
                    icon: const Icon(Icons.add_photo_alternate_outlined)),
                IconButton(
                    key: const Key('pdf-editor-add-text-watermark'),
                    tooltip: 'Text watermark',
                    onPressed:
                        _busy || _input == null ? null : _addTextWatermark,
                    icon: const Icon(Icons.branding_watermark_outlined)),
                IconButton(
                    key: const Key('pdf-editor-add-image-watermark'),
                    tooltip: 'Image watermark',
                    onPressed:
                        _busy || _input == null ? null : _addImageWatermark,
                    icon: const Icon(Icons.image_outlined)),
                if (_selectedWatermarkId != null)
                  IconButton(
                    tooltip: 'Edit selected watermark',
                    onPressed: _busy ? null : _editSelectedWatermark,
                    icon: const Icon(Icons.edit_note_outlined),
                  ),
                if (_selectedWatermarkId != null)
                  IconButton(
                    tooltip: 'Remove selected watermark',
                    onPressed: _busy ? null : _removeSelectedWatermark,
                    icon: const Icon(Icons.delete_outline),
                  ),
                if (_selectedImageWatermarkId != null)
                  IconButton(
                    tooltip: 'Edit selected image watermark',
                    onPressed: _busy ? null : _editSelectedImageWatermark,
                    icon: const Icon(Icons.edit_note_outlined),
                  ),
                if (_selectedImageWatermarkId != null)
                  IconButton(
                    tooltip: 'Remove selected image watermark',
                    onPressed: _busy ? null : _removeSelectedImageWatermark,
                    icon: const Icon(Icons.delete_outline),
                  ),
                if (_selectedTextObjectId != null)
                  IconButton(
                    tooltip: 'Edit selected text',
                    onPressed: _busy ? null : _editSelectedText,
                    icon: const Icon(Icons.edit_note_outlined),
                  ),
                if (_selectedTextObjectId != null)
                  IconButton(
                    tooltip: 'Delete selected text',
                    onPressed: _busy ? null : _deleteSelectedText,
                    icon: const Icon(Icons.delete_outline),
                  ),
                if (_selectedImageObjectId != null)
                  IconButton(
                    tooltip: 'Delete selected image',
                    onPressed: _busy ? null : _deleteSelectedImage,
                    icon: const Icon(Icons.delete_outline),
                  ),
                if (_session.textObjects
                    .any((object) => object.pageNumber == _currentPage))
                  IconButton(
                    tooltip: 'Delete last text on page',
                    onPressed: _busy
                        ? null
                        : () {
                            final objects = _session.textObjects
                                .where((object) =>
                                    object.pageNumber == _currentPage)
                                .toList();
                            if (objects.isNotEmpty) {
                              setState(
                                  () => _session.removeText(objects.last.id));
                            }
                          },
                    icon: const Icon(Icons.delete_outline),
                  ),
                IconButton(
                    key: const Key('pdf-editor-undo'),
                    tooltip: 'Undo',
                    onPressed: _busy || !_session.canUndo
                        ? null
                        : () => setState(_undoEdit),
                    icon: const Icon(Icons.undo)),
                IconButton(
                    key: const Key('pdf-editor-redo'),
                    tooltip: 'Redo',
                    onPressed: _busy || !_session.canRedo
                        ? null
                        : () => setState(_redoEdit),
                    icon: const Icon(Icons.redo)),
                IconButton(
                    tooltip: 'Clear current page',
                    onPressed:
                        _busy || _session.strokesOnPage(_currentPage).isEmpty
                            ? null
                            : _clearPage,
                    icon: const Icon(Icons.delete_sweep_outlined)),
              ])),
          if (_tool.navigatesDocument)
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(
                  tooltip: 'Zoom out',
                  onPressed: _busy ? null : () => _zoomBy(1 / 1.25),
                  icon: const Icon(Icons.zoom_out)),
              Text('$_zoomPercent%'),
              IconButton(
                  tooltip: 'Zoom in',
                  onPressed: _busy ? null : () => _zoomBy(1.25),
                  icon: const Icon(Icons.zoom_in)),
            ]),
          if (_selectedImageObjectId != null)
            Builder(builder: (context) {
              final image = _session.imageById(_selectedImageObjectId!);
              if (image == null) return const SizedBox.shrink();
              return Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 4,
                  alignment: WrapAlignment.center,
                  children: [
                    const Icon(Icons.aspect_ratio, size: 18),
                    const SizedBox(width: 4),
                    Text(
                        'Aspect locked • ${image.aspectRatio.toStringAsFixed(2)}'),
                    const SizedBox(width: 12),
                    const Text('Opacity'),
                    SizedBox(
                        width: 150,
                        child: Slider(
                          key: const Key('pdf-editor-image-opacity'),
                          min: 0.1,
                          max: 1,
                          divisions: 9,
                          value: image.opacity,
                          label: '${(image.opacity * 100).round()}%',
                          onChangeStart:
                              _busy ? null : (_) => _session.beginImageEdit(),
                          onChanged: _busy
                              ? null
                              : (value) => setState(() => _session.updateImage(
                                  image.copyWith(opacity: value),
                                  recordUndo: false)),
                        )),
                    Text('${(image.opacity * 100).round()}%'),
                  ]);
            }),
          if (_tool == PdfEditorMode.placeImage)
            const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('Tap a page to place the image.')),
          if (_tool.capturesDrawing)
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 2,
              runSpacing: 0,
              children: [
                for (final entry in const <(String, Color)>[
                  ('Black', Colors.black),
                  ('Red', Colors.red),
                  ('Blue', Colors.blue),
                  ('Green', Colors.green),
                  ('Yellow', Colors.yellow),
                  ('White', Colors.white),
                ])
                  _colorButton(entry.$1, entry.$2),
                IconButton(
                    tooltip: 'Custom color',
                    onPressed: _busy ? null : _chooseCustomColor,
                    icon: Icon(Icons.colorize,
                        color: _penColor, semanticLabel: 'Custom color')),
                Semantics(
                  label: 'Stroke width in PDF points',
                  child: DropdownButton<double>(
                    value: _penWidth,
                    items: const [1.0, 2.0, 4.0, 6.0, 10.0]
                        .map((width) => DropdownMenuItem(
                            value: width, child: Text('${width.toInt()} pt')))
                        .toList(),
                    onChanged: _busy
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() => _penWidth = value);
                            }
                          },
                  ),
                ),
                SizedBox(
                  width: 132,
                  child: Semantics(
                    label: 'Pen opacity ${(_penOpacity * 100).round()} percent',
                    child: Slider(
                      min: 0.1,
                      max: 1,
                      divisions: 9,
                      value: _penOpacity,
                      label: '${(_penOpacity * 100).round()}%',
                      onChanged: _busy
                          ? null
                          : (value) => setState(() => _penOpacity = value),
                    ),
                  ),
                ),
                Text('${(_penOpacity * 100).round()}%'),
              ],
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                  'Page $_currentPage  •  $_pendingObjectCount pending '
                  '${_pendingObjectCount == 1 ? 'object' : 'objects'}',
                  style: Theme.of(context).textTheme.labelMedium),
              const SizedBox(width: 8),
              Icon(Icons.info_outline,
                  size: 16, color: colors.onSurfaceVariant),
              const Flexible(
                child: Text(
                  ' Eraser removes pending strokes only; PDF annotations stay untouched.',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11),
                ),
              ),
            ],
          ),
        ]),
      ),
    );
  }

  Widget _colorButton(String label, Color color) => IconButton(
        tooltip: label,
        onPressed: _busy ? null : () => setState(() => _penColor = color),
        icon: CircleAvatar(
          radius: 11,
          backgroundColor: color,
          child: _penColor == color
              ? const Icon(Icons.check, size: 14, color: Colors.white)
              : null,
        ),
      );

  int get _pendingObjectCount =>
      _session.strokes.length +
      _session.textObjects.length +
      _session.imageObjects.length +
      _session.watermarks.length +
      _session.imageWatermarks.length;

  Widget _selectionPanel(BuildContext context) {
    if (_selectedText == null || _selectedText!.isEmpty) {
      return const SizedBox.shrink();
    }
    final delegate = _viewerController.textSelectionDelegate;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 2, 12, 6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: Text(
                _selectedText!,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            IconButton(
              tooltip: 'Copy selected text',
              onPressed:
                  _busy || !delegate.isCopyAllowed ? null : _copySelectedText,
              icon: const Icon(Icons.copy_outlined),
            ),
            IconButton(
              tooltip: 'Clear text selection',
              onPressed: _busy ? null : _clearTextSelection,
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    );
  }

  Widget _toolButton(PdfEditorMode tool, IconData icon, String label) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      key: ValueKey('pdf-editor-tool-$label'),
      tooltip: label,
      onPressed: _busy ? null : () => _setTool(tool),
      style: IconButton.styleFrom(
          backgroundColor:
              _tool == tool ? scheme.secondaryContainer : scheme.surface),
      icon: Icon(icon),
    );
  }
}

class _StrokePainter extends CustomPainter {
  const _StrokePainter(this.page, this.pageSize, this.strokes);

  final PdfPage page;
  final Size pageSize;
  final List<PdfFreehandStroke> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    for (final stroke in strokes) {
      final points = stroke.points
          .map((point) => PdfPoint(point.x * page.width, point.y * page.height)
              .toOffset(page: page, scaledPageSize: pageSize))
          .toList();
      final paint = Paint()
        ..color = stroke.color.withValues(alpha: stroke.opacity)
        ..strokeWidth = stroke.width * pageSize.height / page.height
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      if (points.length == 1) {
        canvas.drawCircle(points.single, paint.strokeWidth / 2, paint);
      } else if (points.isNotEmpty) {
        final path = Path()..moveTo(points.first.dx, points.first.dy);
        for (final point in points.skip(1)) {
          path.lineTo(point.dx, point.dy);
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _StrokePainter oldDelegate) =>
      oldDelegate.strokes != strokes;
}
