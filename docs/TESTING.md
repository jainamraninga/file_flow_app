# Testing and validation

Run from the project root:

```sh
flutter pub get
dart format lib test
flutter analyze
flutter test --reporter expanded
flutter build apk --debug
flutter build apk --release --split-per-abi
flutter devices
flutter run
```

Current checks: formatting passed, analyzer reports no issues, and all tests pass. Eight structural service tests cover merge, split, extract, remove, rotate, reorder, duplicate, and insert; three session tests cover undo/redo and editing behavior. Existing service tests generate and reopen PDFs with PDFium, inspect rendered output, exercise image conversions and text pagination, and cover missing input and collision behavior. Other tests cover persistent history, tool availability, navigation/search, and theme persistence.

Manual emulator coverage with networking disconnected is complete for all six Phase 2 conversions: Image to PDF, Text to PDF, PDF to JPG, PDF to PNG, PNG to JPG, and JPG to PNG. The runs exercised the Android system picker, generated output preview/reopening, SAF save, Android sharesheet, and history. Phase 1 picker and selected-file metadata display were also confirmed.

The Android ARM64 emulator proof for `pdf_manipulator` passed with Wi-Fi and mobile data disabled. It exercised merge, split, extract, remove, rotate, reorder, duplicate, insert, and undo/redo individually; verified page order, rotation and mixed page dimensions; reopened and visibly rendered text and vector artwork through pdfrx/PDFium; and cancelled a 200-page operation with partial-output cleanup and native-handle disposal. The user-facing merge flow was previously exercised; individual management screen controls and 10/50/100/200-page organizer performance still need acceptance.

Phase 4 automated tests cover info/page/text/signature analysis, all four policy presets, lossless compression output validity, selectable-text and page-size preservation, metadata removal using a metadata-bearing fixture, flatten output validity, original-file preservation, and cancellation/cleanup. The offline emulator was used to select and compress the existing four-page 2,127-byte vector/text fixture; output opened in the app's PDFium viewer. Analysis, metadata removal, flattening of the available vector-only document, SAF save, and Android share sheet were also manually exercised. The fixture had no images, forms, annotations, or metadata, so no image transformation or appearance/field-preservation claim was made from that Android run. Actual input/output bytes and elapsed duration are in `COMPRESSION_BENCHMARKS.md`. No large-file or real scan/image-heavy benchmark has been completed.

## Phase 4D final acceptance update (2026-11-30)

Final checks on this branch: `dart format --output=none --set-exit-if-changed .` passed (65 files, no changes); `flutter analyze` passed; `flutter test --concurrency=1` passed all 32 tests; `flutter build apk --debug` passed; `flutter build apk --release --split-per-abi` passed (ARMv7 45.6 MB, ARM64 54.3 MB, x86_64 59.9 MB). The final debug APK was installed and launched on the offline ARM64 API 37 emulator.

Manual acceptance completed for merge, basic organizer duplicate/rotate/undo/redo, remove, extract, and batch partial-success/retry/export/history flows. Split, insert, standalone rotate screen, drag reorder, batch cancellation, and organizer UI stress remain pending. See `MANUAL_ACCEPTANCE_REPORT.md` and `PDF_ORGANIZER_STRESS_TESTS.md`. Compression class/size benchmarks and peak memory profiling remain pending; see `COMPRESSION_BENCHMARKS.md`.

## Phase 4E test status

The experiment branch was revalidated on 2026-12-01: `flutter pub get` completed; formatting check, analyzer, serial test suite, three consecutive default parallel test suites, debug APK, and split release APK builds passed. The `release/phase-4-stable` integration branch was also fully validated: formatting (55 Dart files unchanged), analyzer, serial 32-test suite, three consecutive parallel 32-test suites, debug and split release builds passed. Its debug APK installed and launched on the offline emulator. Manual Android results and blockers are in `MANUAL_ACCEPTANCE_REPORT.md`; stress measurements are in `PDF_ORGANIZER_STRESS_TESTS.md`.

Integration-branch whole-app APK sizes: debug 302,028,825 B; ARMv7 45,597,210 B; ARM64 54,315,152 B; x86_64 59,901,995 B. Do not mark Phase 4 accepted from automated tests/builds alone.

## Phase 4E test status

The experiment branch was revalidated on 2026-12-01: `flutter pub get` completed; formatting check, analyzer, serial test suite, three consecutive default parallel test suites, debug APK, and split release APK builds passed. Full validation must be repeated on `release/phase-4-stable` before production review. Manual Android results and blockers are in `MANUAL_ACCEPTANCE_REPORT.md`; stress measurements are in `PDF_ORGANIZER_STRESS_TESTS.md`.

The experiment-branch release APKs were approximately 45.6 MB ARMv7, 54.3 MB ARM64, and 59.9 MB x86_64. These are whole-app artifacts. Do not mark Phase 4 accepted from automated tests/builds alone.

## Phase 4F targeted regression (2026-12-02)

Automated tests added for insertion at the beginning/middle/end, multi-page source ordering, a 50-page image/text/vector appendix with mixed A4/A5 dimensions, image rendering, and 200-page session reorder plus undo/redo. The exact 10+50-page emulator fixture was also exported on the offline ARM64 API 37 emulator. The 60-page output took 2.8 s, reopened in PDFium, and an independent existing-engine check matched every extracted text page and dimension to the two input PDFs. The originals remained unchanged.

The Android organizer drag handle is now explicit. A first-to-seventh drag produced a PDF whose first text page was source page 2 and whose seventh text page was source page 1. Device undo/redo restored and reapplied the first-page dimensions. Last-to-first, middle repeated drag, and 200-page device reorder are not yet accepted.

Compression duration fields now use monotonic stopwatches. Debug logs expose queue wait, input preparation, native compression, output validation, export publication, history persistence, per-document total, and batch total. One repeated Android batch run was captured, but three-run timing and synchronized memory sampling remain outstanding; the historical 524,477 ms duration remains in the benchmark report and is not explained by the code correction alone.

The ARM64 release emulator completed one eight-file 200-page Recommended run in 5.61 s and two 32.61 MB image-heavy single-file runs in 1,079 ms and 1,173 ms. All completed before an active cancellation could be verified. No concurrent memory sample or image-quality comparison was captured; these limited runs do not complete the benchmark acceptance matrix.

## Phase 4G test and benchmark tools

The deterministic batch cancellation/retry cases are in `test/batch_compression_test.dart` and service cleanup cases in `test/pdf_optimization_service_test.dart`. They use completers/injected processors and synchronous callbacks; production code has no artificial delay hook. One service cancellation check runs after output analysis, ensuring cancellation there rejects and cleans up the output.

`test/compression_benchmark_harness_test.dart` is opt-in using `FILEFLOW_BENCHMARK_MANIFEST` and `FILEFLOW_BENCHMARK_RESULTS`; the manifest schema and command are documented in `COMPRESSION_BENCHMARKS.md`. Store manifests, fixtures, and result JSON outside Git. The test returns successfully without running when those environment variables are absent. It does not compare rendered visual quality.

`tool/generate_phase4g_fixtures.dart [output-directory]` generates synthetic numbered 10/50/100/200-page mixed text/vector PDFs. Default output is under the system temp directory. These fixtures support organizer acceptance only and are not a representative compression corpus.

## Phase 4I release verification

The release ARM64/API 37/16 KB emulator ran with Wi-Fi and mobile data disabled. Manual checks covered the 100-page drag cutoff, three middle exact-position moves with three undos/redos on a numbered 50-page fixture, export plus complete page-marker verification for both redone and restored sequences, 10+50-page insertion, two-file batch compression, batch Save All and History, and cancellation of a queued 100 MB item at the next document boundary. A separate debug target (`tool/phase4h_retry_app.dart`) exercised one injected transient retry; that injector is excluded from production release. Details are in `MANUAL_ACCEPTANCE_REPORT.md` and `PDF_ORGANIZER_STRESS_TESTS.md`.

The existing compression harness ran 24 operations: two Library of Congress sourced one-page raster PDFs × four production presets × three repeats. It compared before/after PDFium renders and checked output reopening, page count, dimensions/rotation, extracted-text equivalence, and absence of errors. Inputs and results were outside Git under `/tmp/fileflow-phase4i`. The process RSS samples are from the host macOS test process, not Android memory. The corpus contains no forms or annotations and does not cover large-file size tiers; see `COMPRESSION_BENCHMARKS.md`.

Automated regression additions include a combined insert/remove session undo/redo sequence with exact page identities. Temporary test scripts used to inspect exported Android PDFs were removed after the check.

## Post-merge verification on `main` (2026-12-03)

Verified at squash merge `9f085b288d162ce0a9c19940ba6bea4131162fad` using Flutter 3.50.1 / Dart 3.14.0, Android SDK 37, JDK 17, and the ARM64 Android 17/API 37 emulator.

- `flutter pub get`: passed; dependency lockfile unchanged.
- `dart format --output=none --set-exit-if-changed .`: passed; 59 files, no changes.
- `flutter analyze`: passed.
- `flutter test`: 49 passed.
- `flutter test --concurrency=1`: 49 passed.
- `flutter build apk --debug`: passed, 276,540,701 bytes.
- `flutter build apk --release --split-per-abi`: passed; ARMv7 45,630,038 bytes, ARM64 54,315,212 bytes, x86_64 59,902,055 bytes.
- `flutter devices`: Android 17 ARM64 emulator, macOS, and Chrome detected.
- Offline release UI smoke: Text to PDF, recommended compression with preview/save/History, split of a 10-page source, exact-position move 1→10 with Undo/Redo and numbered output preview, Insert Pages (10-page base plus two one-page insertions, 12-page preview), and sequential two-document batch compression with Save All passed.
- Retry was rechecked using only `tool/phase4h_retry_app.dart`: an injected transient error moved from 1 failed to 1 complete after Retry. The release APK was reinstalled afterward; production contains no failure injector.

The 100 MB boundary-cancellation and exact three-middle-move 50-page sequence tests were run on the same `4d2e24b` source before merge and remain documented in the Phase 4I report; they were not repeated post-merge. Android peak memory, the large-file benchmark matrix, broad forms/annotation preservation, and full organizer stress matrix remain unverified.
