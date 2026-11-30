# Development status

## Completed

- Flutter Android scaffold, five primary destinations, searchable tool catalogue, Material 3 themes, and persisted theme preference.
- Android system file picking and metadata display.
- Offline Image to PDF, PDF to JPG/PNG, Text to PDF, and PNG/JPG image format conversion.
- PDF and image previews, rename, collision-safe private outputs, SAF export, Android sharing, and cancellation/progress handling.
- SQLite conversion history with search, type filter, and history-only deletion.
- Android proof of concept for `pdf_manipulator` 6.0.0: ARM64 and x86_64 emulator build, offline structural reorder/duplicate/rotation, text extraction, mixed page dimensions, cancellation cleanup, and reopening/rendering through the existing pdfrx/PDFium viewer all passed.
- Phase 3 implemented: shared structural PDF service, undo/redo editing session, and catalogue screens for merge, split, extract, remove, rotate, reorder/visual organizer, duplicate, and insert.
- Phase 4 foundation implemented without adding dependencies: analysis, four compression policies, full-save structure/image optimization, supported metadata sanitization, flattening, compression result metrics, and offline history integration.
- Updated project architecture, feature, dependency, testing, roadmap, and limitation documentation.

## Validation

Validated locally with Flutter 3.50.1 / Dart 3.14.0 and Android SDK 37 / JDK 17:

- `dart format lib test`: passed.
- `flutter analyze`: passed with no issues.
- `flutter test --reporter expanded`: all 27 tests passed, including 8 structural-operation cases and 6 optimization cases (analysis, lossless compression, preset targets, metadata removal, flatten output, and cancellation/cleanup).
- `flutter build apk --debug`: passed; APK generated at `build/app/outputs/flutter-apk/app-debug.apk`.
- Android emulator with networking disconnected: Image to PDF, Text to PDF, PDF to JPG, PDF to PNG, PNG to JPG, and JPG to PNG were manually exercised. System picker selection, generated result previews, PDF reopening, SAF save, Android share sheets, history, and collision-safe naming were confirmed. Phase 1 file selection and metadata display were also manually verified.
- Android emulator `emulator-5554` (`sdk_gphone16k_arm64`): PDF engine proof passed in-app. `libpdf_oxide.so` packaged for `arm64-v8a`, `armeabi-v7a`, and `x86_64`; ARM64 library is 25,496,776 bytes. With Wi-Fi/mobile data disabled (`Active default network: none`), a four-page structural rewrite (3,017-byte input, four pages including a duplicate) took 14–34 ms and produced 2,127 bytes. A 200-page operation cancelled and cleaned its temporary output; handles closed and fixture files deleted. PDFium visibly rendered vector rectangles and selectable text after structural edits. Debug APK is 288 MiB versus the prior 228 MiB artifact before adding the engine (about +60 MiB). Final split release APKs: ARM64 54.2 MB, ARMv7 45.5 MB, x86_64 59.8 MB.
- Android emulator `emulator-5554` with `Active default network: none`: the in-app operation proof passed merge, split, extract, remove, rotate, reorder, duplicate, insert, and undo/redo individually. It confirmed structural content and metadata. The user-facing merge picker, preview, and SAF save flow was also manually exercised.
- `flutter build apk --release --split-per-abi`: passed for ARM64, ARMv7, and x86_64.

### Phase 4 current checks

- `flutter analyze`: passed with no issues.
- `flutter test --reporter expanded`: all 27 tests passed, including six PDF optimization tests.
- Offline ARM64 emulator: selected a local PDF through Android's system picker, ran recommended compression, reopened the output in the existing PDFium preview. The source was 2,127 bytes, output 2,124 bytes (3 bytes, 0.14% saved); elapsed time displayed as 0.1 s. This is a tiny vector/text fixture and is not representative of image-heavy or large PDFs.
- Compression checks compare page count, page dimensions and extracted selectable text. Output is written as a new file; original bytes were checked unchanged in automated testing.
- Additional offline emulator acceptance: PDF analysis displayed version/page count/encryption status; metadata removal and flatten outputs opened in PDFium; SAF export and Android sharing launched successfully. The source fixture lacked metadata, forms, annotations, and embedded images, so those content-specific behaviors are not proved by the UI run. Metadata stripping has a dedicated automated test with author/title fields.
- Final APK sizes: debug 288 MiB; ARM64 release 54.2 MB; ARMv7 release 45.6 MB; x86_64 release 59.8 MB. Phase 4 added no native library/dependency. These whole-app sizes are rounded; incremental Phase 4 APK delta versus a same-revision Phase 3 build was not separately measured.
- Remaining Phase 3 acceptance: individually click through the remaining page-management screens and run visual-organizer tests at 10/50/100/200 pages. Forms, annotations, bookmarks, links, attachments, accessibility, and digital-signature preservation remain unverified.
- Remaining Phase 4 work: image-heavy/scanned/mixed and already-compressed fixture benchmarks; 1/10/25/50/100 MB processing and peak-memory measurements; supported form/annotation fixtures; manual settings/cancellation checks on emulator; output compare/rename/compress-another UX; batch compression; and repair (not available through the current engine's public API). Phase 4 is partial, not complete. Phase 5 has not started.

### Phase 4C update (2026-11-30)

- Batch PDF compression has been implemented in `BatchPdfCompressionScreen` using the existing `PdfOptimizationService` Rust engine. It supports multiple PDF selection, one shared preset, serial work, per-file status and overall progress, cancel, partial success, retry/resume, history records, and output export. Automated batch tests pass; Android picker/export/history UI acceptance remains pending.
- After adding the feature, `flutter analyze` passed and `flutter test --reporter expanded --concurrency=1` passed all 29 tests. The default parallel suite encountered transient native-engine timeouts and temp-file races; serial test execution passed.
- qpdf Android POC hardening: six integration tests passed offline on ARM64 API 37 emulator with 16 KB pages. Damaged vector/font, image, and forms/annotations xref fixtures recovered and reopened in PDFium; missing/wrong passwords were distinguished; correct-password output retained encryption; malformed random 32 MiB input was rejected; cancellation removed partial output; existing output was not overwritten. Five repeated process PSS deltas were +5,872, +5,168, +6,464, +6,688, and +16 kB; this is noisy process-wide sampling, not native heap measurement.
- qpdf 12.4.2 and libjpeg-turbo 3.2.1 were rebuilt from pinned checksum-verified source for ARM64, ARMv7, and x86_64. ARM64 runtime on 16 KB pages passed. ARMv7 and x86_64 are compile/package-only; runtime remains unverified. No automated SBOM/vulnerability scan was completed.
- Compression benchmarks for representative text/image/scanned/vector/already-compressed files at 1, 10, 25, 50 and 100 MB remain outstanding. No result is extrapolated from the existing tiny vector/text fixture.
- All Phase 3 management UI flows and visual organizer/undo-redo stress sizes 10/50/100/200 pages are not manually accepted in this revision. The existing engine/service proof does not replace those UI checks.
- Final readiness and recommendation: `docs/PHASE_4_READINESS.md`. Phase 4 remains incomplete; qpdf recommendation remains REVISE; main is unchanged and Phase 5 has not started.
- Separate qpdf Android POC branch `experiment/qpdf-android-poc`: ARM64 emulator repair checks and three-ABI native/release builds are documented in `QPDF_ANDROID_POC.md`, `QPDF_REPAIR_TEST_RESULTS.md`, and `QPDF_SIZE_AND_MEMORY.md`. qpdf remains outside production dependencies and the Tools catalogue; the POC does not complete Phase 4.

APK output path: `build/app/outputs/flutter-apk/app-debug.apk`.

### Phase 4D stability and acceptance update (2026-11-30)

- Fixed same-name output allocation races by reserving output files exclusively and retrying collisions. Added concurrent output-file and output-directory reservation tests and an overlapping compression regression proving distinct outputs and unchanged input.
- Initial default-parallel test timeouts did not reproduce in six repeated post-fix suite runs. Final serial run passed all 32 tests; analyzer and formatting checks passed. The initial timeout cause remains uncertain; see `CONCURRENCY_AND_RESOURCE_MANAGEMENT.md`.
- Offline ARM64 emulator manual checks: merge, organizer duplicate/rotate/undo/redo, remove, extract, and batch partial success/retry/export/history. Final debug APK installed and launched. Split release APKs built for ARMv7, ARM64, and x86_64.
- The manual checks do not complete the requested all-tool acceptance or organizer stress matrix. 10/50/100/200-page UI stress and the 25-case compression benchmark corpus with memory/quality checks remain not run. qpdf risk review remains **REVISE** and isolated. Phase 4 remains open; Phase 5 has not started.

## Next

Phase 2 implementation and offline emulator validation are complete. Phase 3 engine operations pass native emulator proof, but remaining user-facing checks and organizer stress sizes are pending. Phase 4 has a tested initial optimization feature set; it is incomplete pending broader fixtures, large-file measurement, and remaining tool implementation/validation. Phase 5 has not started.
