// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

class PdfReader extends StatefulWidget {
  const PdfReader({required this.path, required this.pageCount, super.key});
  final String path;
  final int pageCount;

  @override
  State<PdfReader> createState() => _PdfReaderState();
}

class _PdfReaderState extends State<PdfReader> {
  final _controller = PdfViewerController();
  int _page = 1;

  @override
  Widget build(BuildContext context) => Column(children: [
        Expanded(
          child: PdfViewer.file(
            widget.path,
            controller: _controller,
            params: PdfViewerParams(
              backgroundColor:
                  Theme.of(context).colorScheme.surfaceContainerHighest,
              onPageChanged: (page) {
                if (page != null && mounted && page != _page) {
                  setState(() => _page = page);
                }
              },
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Previous page',
                onPressed: _page > 1
                    ? () => _controller.goToPage(pageNumber: _page - 1)
                    : null,
                icon: const Icon(Icons.chevron_left),
              ),
              Text('$_page / ${widget.pageCount}',
                  semanticsLabel: 'Page $_page of ${widget.pageCount}'),
              IconButton(
                tooltip: 'Next page',
                onPressed: _page < widget.pageCount
                    ? () => _controller.goToPage(pageNumber: _page + 1)
                    : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
      ]);
}
