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
  bool _drawing = false;
  bool _busy = false;
  String? _error;
  CancellationToken? _cancelToken;

  Future<void> _pick() async {
    final result = await FilePicker.pickFiles(
        type: FileType.custom, allowedExtensions: const ['pdf']);
    if (result.isEmpty || result.first.path == null) return;
    final file = result.first;
    setState(() {
      _input = DocumentInput(
          path: file.path!,
          name: file.name,
          size: File(file.path!).lengthSync());
      _draft = null;
      _error = null;
      _drawing = false;
    });
  }

  PdfNormalizedPoint _point(Offset local, PdfPage page, Size pageSize) {
    final point = local.toPdfPoint(page: page, scaledPageSize: pageSize);
    return PdfNormalizedPoint(point.x / page.width, point.y / page.height);
  }

  void _startStroke(Offset local, PdfPage page, Size pageSize) {
    final point = _point(local, page, pageSize);
    setState(() => _draft =
        PdfFreehandStroke(pageNumber: page.pageNumber, points: [point]));
  }

  void _extendStroke(Offset local, PdfPage page, Size pageSize) {
    final draft = _draft;
    if (draft == null || draft.pageNumber != page.pageNumber) return;
    setState(() => _draft = PdfFreehandStroke(
        pageNumber: draft.pageNumber,
        points: [...draft.points, _point(local, page, pageSize)],
        color: draft.color,
        width: draft.width));
  }

  void _finishStroke() {
    final stroke = _draft;
    if (stroke != null) _session.add(stroke);
    setState(() => _draft = null);
  }

  Future<void> _save() async {
    final input = _input;
    if (input == null || _session.strokes.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
      _drawing = false;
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
    _history.close();
    _service.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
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
              icon: const Icon(Icons.folder_open_outlined),
            ),
            IconButton(
              tooltip: 'Undo stroke',
              onPressed: !_session.canUndo || _busy
                  ? null
                  : () => setState(() => _session.undo()),
              icon: const Icon(Icons.undo),
            ),
            IconButton(
              tooltip: 'Redo stroke',
              onPressed: !_session.canRedo || _busy
                  ? null
                  : () => setState(() => _session.redo()),
              icon: const Icon(Icons.redo),
            ),
          ],
        ),
        body: Column(children: [
          if (_input == null)
            Expanded(
                child: Center(
                    child: FilledButton.icon(
                        onPressed: _pick,
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        label: const Text('Open PDF'))))
          else ...[
            MaterialBanner(
              content: Text(_drawing
                  ? 'Draw with one finger. Pinch zoom is paused while drawing.'
                  : '${_input!.name} • ${_session.strokes.length} stroke(s) • marks export as raster-backed Stamp annotations.'),
              leading: const Icon(Icons.draw_outlined),
              actions: [
                TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() => _drawing = !_drawing),
                    child: Text(_drawing ? 'Done drawing' : 'Draw')),
              ],
            ),
            Expanded(
              child: PdfViewer.file(
                _input!.path,
                controller: _viewerController,
                params: PdfViewerParams(
                  annotationRenderingMode:
                      PdfAnnotationRenderingMode.annotationAndForms,
                  panEnabled: !_drawing,
                  scaleEnabled: !_drawing,
                  pageOverlaysBuilder: (context, pageRect, page) {
                    final pageStrokes = [
                      ..._session.strokes.where(
                          (stroke) => stroke.pageNumber == page.pageNumber),
                      if (_draft?.pageNumber == page.pageNumber) _draft!,
                    ];
                    return [
                      Positioned.fill(
                        child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onPanStart: !_drawing
                              ? null
                              : (details) => _startStroke(
                                  details.localPosition, page, pageRect.size),
                          onPanUpdate: !_drawing
                              ? null
                              : (details) => _extendStroke(
                                  details.localPosition, page, pageRect.size),
                          onPanEnd: !_drawing ? null : (_) => _finishStroke(),
                          child: IgnorePointer(
                            ignoring: true,
                            child: CustomPaint(
                              painter: _StrokePainter(
                                  page, pageRect.size, pageStrokes, _drawing),
                            ),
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
                  padding: const EdgeInsets.all(12),
                  child: Text(_error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error))),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _busy || _session.strokes.isEmpty ? null : _save,
                    icon: _busy
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.save_outlined),
                    label: Text(_busy ? 'Saving copy…' : 'Save as new PDF'),
                  ),
                ),
              ),
            ),
          ]
        ]),
      );
}

class _StrokePainter extends CustomPainter {
  const _StrokePainter(this.page, this.pageSize, this.strokes, this.drawing);

  final PdfPage page;
  final Size pageSize;
  final List<PdfFreehandStroke> strokes;
  final bool drawing;

  @override
  void paint(Canvas canvas, Size size) {
    for (final stroke in strokes) {
      final points = stroke.points
          .map((point) => PdfPoint(point.x * page.width, point.y * page.height)
              .toOffset(page: page, scaledPageSize: pageSize))
          .toList();
      final paint = Paint()
        ..color = stroke.color
        ..strokeWidth = stroke.width * pageSize.height / page.height
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      if (points.length == 1) {
        canvas.drawCircle(points.single, paint.strokeWidth / 2, paint);
      } else {
        final path = Path()..moveTo(points.first.dx, points.first.dy);
        for (final point in points.skip(1)) {
          path.lineTo(point.dx, point.dy);
        }
        canvas.drawPath(path, paint);
      }
    }
    if (drawing) {
      canvas.drawRect(
          Offset.zero & size,
          Paint()
            ..color = Colors.transparent
            ..style = PaintingStyle.fill);
    }
  }

  @override
  bool shouldRepaint(covariant _StrokePainter oldDelegate) =>
      oldDelegate.strokes != strokes || oldDelegate.drawing != drawing;
}
