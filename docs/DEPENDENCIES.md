# Dependencies

Core and processing packages declared in `pubspec.yaml`:

- `flutter_riverpod`: app state and dependency injection.
- `go_router`: primary and converter navigation.
- `shared_preferences`: persisted theme preference.
- `file_picker`: Android system picker for source files and SAF export destinations.
- `path_provider` and `path`: private directories and safe path handling.
- `pdf`: PDF generation for image and text conversion.
- `image`: decode, orient, resize, and encode image files.
- `pdfrx`: PDFium-backed PDF opening, page rendering, and validation.
- `share_plus`: Android sharing integration.
- `sqflite`: persistent conversion history.
- `pdf_manipulator` 6.0.0: offline structural PDF editing backed by the Rust `pdf_oxide` native engine. The Dart package is MIT licensed; the vendored `pdf_oxide` core is dual licensed MIT OR Apache-2.0. Include required license notices in distributions and audit transitive native crate notices before publishing. Android builds use the package's prebuilt native binaries; the current build uses the default full engine, including capabilities this app does not call. A trimmed build needs Rust installed; this environment does not have `rustc`, so trimming was not attempted.
- No new PDF/native dependency was added for Phase 4. The existing engine provides image reduction, lossless image repacking, full-save stream compression, object streams, duplicate merging, resource pruning, garbage collection, metadata sanitization, and flattening. It has no public repair result/report API; its parser's internal xref reconstruction is not exposed as a repair workflow. See `PDF_ENGINE_CAPABILITIES.md`.
- Evaluated qpdf in an isolated, non-production Android proof of concept. qpdf 12.4.2 and libjpeg-turbo 3.2.1 are built from checksum-pinned source with NDK/CMake. The POC uses a small JNI/platform-channel bridge and bundles neither qpdf nor JPEG into the production application. The tested release APK delta was about 2.07 MB ARMv7, 3.09 MB ARM64, and 3.25 MB x86_64. Only ARM64 was run on an emulator; ARMv7 and x86_64 were compile/package verified. qpdf remains absent from production dependencies and the Tools catalogue. Its licensing, build, fixture results, and limitations are in `QPDF_ANDROID_POC.md`, `QPDF_REPAIR_TEST_RESULTS.md`, and `QPDF_SIZE_AND_MEMORY.md`.
- `sqflite_common_ffi`: SQLite test support.
- `cupertino_icons`: icon compatibility with Flutter templates.

Resolved versions are recorded in `pubspec.lock`. Processing is local and does not require an account or network connection.
