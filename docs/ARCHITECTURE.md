# Architecture

FileFlow uses a feature-first Flutter structure. GoRouter hosts the five primary destinations and converter routes. Riverpod provides app-level state and SharedPreferences persists theme selection.

## Processing pipeline

Each converter has a screen, configuration model, and service. Services validate selected inputs, create unique outputs under app-private storage, process CPU-heavy image/PDF work in isolates where practical, report progress, support cancellation, and verify generated outputs before returning a processing result. The PDFium engine supplied by `pdfrx` reopens generated PDFs and renders PDF pages and previews. The `pdf` and `image` Dart packages generate and transform files.

Android File Picker invokes the system document picker. It is used for source selection and Storage Access Framework destinations for exports. `share_plus` hands local outputs to the Android sharesheet. `OutputFileService` manages private output and temporary workspaces. SQLite stores conversion metadata and paths; deleting a history record does not delete its output file.

The core processing model contains operation, input, progress, cancellation, failure, and result types shared by the tools. UI screens remain separate from service implementations. Conversion history is indexed by operation and date and supports filtering by search and operation.

`PdfOptimizationService` uses the existing Rust `pdf_manipulator` engine. It reads PDF info, page geometry, selectable text, signatures, form fields, annotations, and embedded image descriptors; applies image reduction with the engine's `PdfImagePolicy`; and writes a new file through a file sink. The engine's compressor also performs full-save stream deflation, object packing, duplicate-resource merging, resource pruning, and garbage collection. Outputs are reopened for page-count, dimensions, and text comparison before a result is returned. Engine operations are asynchronous and cancellable; output files are deleted on failure/cancel. History uses the existing SQLite repository. The engine matrix and current validation limits are in `PDF_ENGINE_CAPABILITIES.md`.

All conversion engines operate without network access. The app has no server-side processing path.
