import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'processing_models.dart';

@immutable
class PdfSourceDocument {
  const PdfSourceDocument({
    required this.id,
    required this.path,
    required this.name,
    required this.bytes,
    required this.pages,
  });

  final String id;
  final String path;
  final String name;
  final int bytes;
  final List<PdfPageInstance> pages;
}

@immutable
class PdfPageInstance {
  const PdfPageInstance({
    required this.id,
    required this.sourceDocumentId,
    required this.sourcePath,
    required this.originalPageIndex,
    required this.currentPosition,
    required this.width,
    required this.height,
    required this.rotation,
    this.thumbnailPath,
    this.isSelected = false,
    this.isModified = false,
  });

  final String id;
  final String sourceDocumentId;
  final String sourcePath;
  final int originalPageIndex;
  final int currentPosition;
  final double width;
  final double height;
  final int rotation;
  final String? thumbnailPath;
  final bool isSelected;
  final bool isModified;

  PdfPageInstance copyWith({
    String? id,
    int? currentPosition,
    int? rotation,
    String? thumbnailPath,
    bool? isSelected,
    bool? isModified,
  }) =>
      PdfPageInstance(
        id: id ?? this.id,
        sourceDocumentId: sourceDocumentId,
        sourcePath: sourcePath,
        originalPageIndex: originalPageIndex,
        currentPosition: currentPosition ?? this.currentPosition,
        width: width,
        height: height,
        rotation: rotation ?? this.rotation,
        thumbnailPath: thumbnailPath ?? this.thumbnailPath,
        isSelected: isSelected ?? this.isSelected,
        isModified: isModified ?? this.isModified,
      );
}

/// In-memory page edits are command-sized snapshots, never whole PDF copies.
class PdfEditingSession extends ChangeNotifier {
  PdfEditingSession(
      {required this.sources, required List<PdfPageInstance> pages})
      : _original = List.unmodifiable(pages),
        _pages = List.of(pages);

  final List<PdfSourceDocument> sources;
  final List<PdfPageInstance> _original;
  List<PdfPageInstance> _pages;
  final List<List<PdfPageInstance>> _undo = [];
  final List<List<PdfPageInstance>> _redo = [];
  static const _maxHistory = 50;

  List<PdfPageInstance> get pages => List.unmodifiable(_pages);
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  bool get isModified =>
      _pages.length != _original.length ||
      !listEquals(_pages.map((page) => page.id).toList(),
          _original.map((page) => page.id).toList()) ||
      _pages.any((page) => page.isModified);
  int get selectedCount => _pages.where((page) => page.isSelected).length;

  void _commit(List<PdfPageInstance> updated) {
    _undo.add(List.unmodifiable(_pages));
    if (_undo.length > _maxHistory) _undo.removeAt(0);
    _redo.clear();
    _pages = _renumber(updated);
    notifyListeners();
  }

  static List<PdfPageInstance> _renumber(List<PdfPageInstance> pages) =>
      List.generate(pages.length,
          (index) => pages[index].copyWith(currentPosition: index));

  void toggleSelected(String id) {
    _pages = _pages
        .map((page) =>
            page.id == id ? page.copyWith(isSelected: !page.isSelected) : page)
        .toList();
    notifyListeners();
  }

  void setSelected(String id, bool selected) {
    _pages = _pages
        .map((page) =>
            page.id == id ? page.copyWith(isSelected: selected) : page)
        .toList();
    notifyListeners();
  }

  void selectAll([bool selected = true]) {
    _pages = _pages.map((page) => page.copyWith(isSelected: selected)).toList();
    notifyListeners();
  }

  void rotateSelected(int degrees) {
    if (selectedCount == 0) return;
    _commit(_pages
        .map((page) => page.isSelected
            ? page.copyWith(
                rotation: (page.rotation + degrees) % 360,
                isModified: true,
              )
            : page)
        .toList());
  }

  void removeSelected() {
    if (selectedCount == 0 || selectedCount == _pages.length) return;
    _commit(_pages.where((page) => !page.isSelected).toList());
  }

  void duplicateSelected({int copies = 1}) {
    if (selectedCount == 0 || copies < 1 || copies > 20) return;
    final updated = <PdfPageInstance>[];
    for (final page in _pages) {
      updated.add(page.copyWith(isSelected: false));
      if (page.isSelected) {
        for (var copy = 0; copy < copies; copy++) {
          updated.add(page.copyWith(
            id: '${page.id}-copy-${DateTime.now().microsecondsSinceEpoch}-${math.Random().nextInt(1 << 32)}',
            isSelected: false,
            isModified: true,
          ));
        }
      }
    }
    _commit(updated);
  }

  void movePage(int oldIndex, int newIndex) {
    if (oldIndex < 0 ||
        oldIndex >= _pages.length ||
        newIndex < 0 ||
        newIndex >= _pages.length) {
      return;
    }
    final updated = List<PdfPageInstance>.of(_pages);
    final page = updated.removeAt(oldIndex);
    updated.insert(newIndex, page.copyWith(isModified: true));
    _commit(updated);
  }

  void insertPages(int position, List<PdfPageInstance> pages) {
    if (position < 0 || position > _pages.length || pages.isEmpty) return;
    _commit([..._pages.take(position), ...pages, ..._pages.skip(position)]);
  }

  void undo() {
    if (!canUndo) return;
    _redo.add(List.unmodifiable(_pages));
    _pages = List.of(_undo.removeLast());
    notifyListeners();
  }

  void redo() {
    if (!canRedo) return;
    _undo.add(List.unmodifiable(_pages));
    _pages = List.of(_redo.removeLast());
    notifyListeners();
  }

  void reset() {
    if (!isModified) return;
    _undo.add(List.unmodifiable(_pages));
    _redo.clear();
    _pages = List.of(_original);
    notifyListeners();
  }
}

class PdfManagementFailure implements Exception {
  const PdfManagementFailure(this.message, [this.cause]);
  final String message;
  final Object? cause;
  @override
  String toString() => message;
}

class PdfSplitOutput {
  const PdfSplitOutput({required this.file, required this.pageCount});
  final DocumentInput file;
  final int pageCount;
}
