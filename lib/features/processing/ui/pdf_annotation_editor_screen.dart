import 'dart:io';

import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:pdfrx/pdfrx.dart';

import '../data/conversion_history_repository.dart';
import '../models/pdf_annotation_session.dart';
import '../models/processing_models.dart';
import '../services/pdf_annotation_service.dart';

enum _EditorTool { pen, eraser, pan }

class PdfAnnotationEditorScreen extends StatefulWidget {
  const PdfAnnotationEditorScreen({super.key});

  @override
  State<PdfAnnotationEditorScreen> createState() =>
      _PdfAnnotationEditorScreenState();
}

class _PdfAnnotationEditorScreenState extends State<PdfAnnotationEditorScreen> {
  final _session = PdfAnnotationSession();
  final _viewerController = PdfViewerController();
  final _service = PdfAnnotationService();
  final _history = ConversionHistoryRepository();
  DocumentInput? _input;
  PdfFreehandStroke? _draft;
  PdfNormalizedPoint? _lastEraserPoint;
  _EditorTool _tool = _EditorTool.pen;
  Color _penColor = Colors.red;
  double _penWidth = 2;
  double _penOpacity = 1;
  int _currentPage = 1;
  int _zoomPercent = 100;
  int _signatureCount = 0;
  bool _busy = false;
  String? _error;
  CancellationToken? _cancelToken;

  @override
  void initState() {
    super.initState();
    _viewerController.addListener(_updateZoomPercent);
  }

  void _updateZoomPercent() {
    if (!mounted || !_viewerController.isReady) return;
    final next = (_viewerController.currentZoom * 100).round();
    if (next != _zoomPercent) setState(() => _zoomPercent = next);
  }

  bool get _hasChanges => _session.hasPendingChanges;

  Future<void> _pick() async {
    final picker = await FilePicker.pickFiles(
        type: FileType.custom, allowedExtensions: const ['pdf']);
    if (picker.isEmpty || picker.first.path == null) return;
    if (_hasChanges && !await _confirmDiscard()) return;
    final file = picker.first;
    final nextInput = DocumentInput(
        path: file.path!, name: file.name, size: File(file.path!).lengthSync());
    var signatureCount = 0;
    try {
      signatureCount = await _service.signatureCount(nextInput);
    } catch (_) {
      // The regular viewer/export reports detailed open errors. Do not block
      // selection solely because signature inspection is unavailable.
    }
    setState(() {
      _input = nextInput;
      _draft = null;
      _error = null;
      _tool = _EditorTool.pan;
      _currentPage = 1;
      _signatureCount = signatureCount;
      // A picked PDF starts a fresh editing session.
      _session.discard();
    });
  }

  Future<bool> _confirmDiscard() async {
    if (!_hasChanges) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard pending marks?'),
        content: const Text(
            'Your unsaved drawing changes will be discarded. The original PDF remains unchanged.'),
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
    if (_tool == _EditorTool.eraser) {
      _lastEraserPoint = point;
      _eraseAt(point, page);
    } else if (_tool == _EditorTool.pen) {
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
    if (_tool == _EditorTool.eraser) {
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
    if (input == null || !_hasChanges) return;
    setState(() {
      _busy = true;
      _error = null;
      _cancelToken = CancellationToken();
    });
    try {
      final result = await _service.export(
        input: input,
        session: _session,
        operationId: DateTime.now().microsecondsSinceEpoch.toString(),
        cancellation: _cancelToken,
      );
      await _history.add(result);
      _session.discard();
      if (mounted) context.push('/pdf-result', extra: result);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _cancelToken = null;
        });
      }
    }
  }

  @override
  void dispose() {
    _viewerController.removeListener(_updateZoomPercent);
    _history.close();
    _service.dispose();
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
              ? Center(
                  child: FilledButton.icon(
                      onPressed: _pick,
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      label: const Text('Open PDF')))
              : Column(children: [
                  _toolbar(context),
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
                      controller: _viewerController,
                      params: PdfViewerParams(
                        annotationRenderingMode:
                            PdfAnnotationRenderingMode.annotationAndForms,
                        panEnabled: _tool == _EditorTool.pan,
                        scaleEnabled: _tool == _EditorTool.pan,
                        onViewerReady: (_, __) => _updateZoomPercent(),
                        onPageChanged: (page) =>
                            setState(() => _currentPage = page ?? 1),
                        pageOverlaysBuilder: (context, pageRect, page) {
                          final pageStrokes = [
                            ..._session.strokes.where((stroke) =>
                                stroke.pageNumber == page.pageNumber),
                            if (_draft?.pageNumber == page.pageNumber) _draft!,
                          ];
                          final interactive =
                              _tool != _EditorTool.pan && !_busy;
                          return [
                            Positioned.fill(
                              child: GestureDetector(
                                behavior: HitTestBehavior.translucent,
                                onPanStart: !interactive
                                    ? null
                                    : (details) => _start(details.localPosition,
                                        page, pageRect.size),
                                onPanUpdate: !interactive
                                    ? null
                                    : (details) => _update(
                                        details.localPosition,
                                        page,
                                        pageRect.size),
                                onPanEnd: !interactive
                                    ? null
                                    : (_) {
                                        if (_tool == _EditorTool.pen) {
                                          _finish();
                                        } else {
                                          _lastEraserPoint = null;
                                        }
                                      },
                                onPanCancel: !interactive
                                    ? null
                                    : _tool == _EditorTool.pen
                                        ? () => setState(() => _draft = null)
                                        : () => _lastEraserPoint = null,
                                child: IgnorePointer(
                                  ignoring: true,
                                  child: CustomPaint(
                                      painter: _StrokePainter(
                                          page, pageRect.size, pageStrokes)),
                                ),
                              ),
                            ),
                          ];
                        },
                      ),
                    ),
                  ),
                  if (_error != null)
                    Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(_error!,
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error))),
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _busy || !_hasChanges ? null : _save,
                          icon: _busy
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.save_outlined),
                          label:
                              Text(_busy ? 'Saving copy…' : 'Save as new PDF'),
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
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _toolButton(_EditorTool.pen, Icons.edit_outlined, 'Pen'),
            _toolButton(_EditorTool.eraser, Icons.backspace_outlined, 'Eraser'),
            _toolButton(
                _EditorTool.pan, Icons.pan_tool_alt_outlined, 'Pan and zoom'),
            IconButton(
                tooltip: 'Undo',
                onPressed: _busy || !_session.canUndo
                    ? null
                    : () => setState(() => _session.undo()),
                icon: const Icon(Icons.undo)),
            IconButton(
                tooltip: 'Redo',
                onPressed: _busy || !_session.canRedo
                    ? null
                    : () => setState(() => _session.redo()),
                icon: const Icon(Icons.redo)),
            IconButton(
                tooltip: 'Clear current page',
                onPressed: _busy || _session.strokesOnPage(_currentPage).isEmpty
                    ? null
                    : _clearPage,
                icon: const Icon(Icons.delete_sweep_outlined)),
          ]),
          if (_tool == _EditorTool.pan)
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
          if (_tool == _EditorTool.pen)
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
                  'Page $_currentPage  •  ${_session.strokes.length} pending marks',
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

  Widget _toolButton(_EditorTool tool, IconData icon, String label) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: label,
      onPressed: _busy ? null : () => setState(() => _tool = tool),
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
