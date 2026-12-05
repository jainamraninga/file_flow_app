# Phase 6D.4.3 — Image Watermarks

**Recommendation: ACCEPT the bounded image-watermark implementation, with the release checks marked NOT TESTED below kept visible.** Work is on `feature/phase-6a-pdf-editor`; `main` was not changed. Production source accepted on device is commit `c890ad3380abed8c0b1c3cdc1e3fbbdf171c2824`. Documentation/evidence follows in a separate commit.

## Implementation

- Added immutable `PdfImageWatermark` operations with stable identity, one shared imported asset path, original pixel dimensions, selected page indices, relative size, opacity, placement, margins, and enabled state. Undo snapshots keep the same file reference and do not duplicate decoded image buffers. Applying to several pages is one session action; pending operations can be edited, removed, undone, and redone.
- Added a Material 3 image-watermark dialog to the existing PDF editor. It uses Android's local document picker, can replace the selected asset, previews the image, locks its aspect ratio, supports 10–100% opacity, nine placement presets, safe margin control, and current/all/custom page ranges. The range parser accepts forms such as `2,4,6` and `1-3,7,9-12`; affected-page count is shown. The dialog labels the result as a removable visual PDF Stamp annotation, not a security mark.
- Reuses the existing image importer and its 12 MiB/file, 8 MP/image, 48 MiB/session and estimated 64 MiB decoded-pixel limits, including EXIF orientation normalization for JPEG. PNG alpha is passed through.
- Uses `pdf_manipulator 6.0.0 addImageStamp`. Stamps are foreground annotations. Placement is calculated per page in PDF points, preserving aspect ratio, respecting safe bounds, and accounting for page rotation. Pages with identical stamp rectangles are submitted together; rotated or differently sized pages can require separate native calls. Preview uses the same writer and geometry on a bounded temporary PDF.
- Export validation checks expected stamp count/bounds, page count, dimensions, rotations, text, annotations, forms and signatures as supported by the engine. Failed outputs and preview files are cleaned up; the source is opened read-only. No complete PDF page is rasterized. No production dependency was added.

## Evidence and status

| Check | Result | Evidence |
|---|---|---|
| Focused image-watermark unit tests | **PASS** | 6 focused cases: config validation, nine positions, shared-session undo/redo, selected-page export/source text/page preservation, missing-asset cleanup, preview geometry/temp cleanup. |
| Full Flutter tests, parallel | **PASS** | `flutter test`: 97/97. |
| Full Flutter tests, serial | **PASS** | `flutter test --concurrency=1`: 97/97. |
| Formatting and static analysis | **PASS** | `dart format --output=none --set-exit-if-changed .`; `flutter analyze`. |
| Phase 6D.4.3 Android integration | **PASS** | 3/3 scenarios on `emulator-5554`: custom pages/undo-redo/PDFium pixels/transparency, rotated-page pixel alignment, and 1/20/100-page processing. |
| Prior editor acceptance regression | **PASS** | `phase6d4_2_editor_acceptance_test.dart`: 2/2 on the emulator. |
| Debug and split release builds | **PASS** | Debug plus ARMv7, ARM64 and x86_64 split APK builds, build number 8019. |
| 16 KB Android runtime | **PASS** | Emulator reports 16,384-byte page size, ARM64/API 37; app installed and launched. |
| Offline final release picker and setup | **PASS** | Airplane mode on; Wi-Fi/mobile data off. Final release opened a local PDF and imported a transparent PNG through Android's picker. |
| Final release configuration/preview/export | **PASS** | Release app showed 48×32, 158-byte image, size 26%, opacity 72%, bottom-right, custom pages `2,4` (2 selected), and preview page 2. PDFium preview showed the stamp on page 2. Export completed as a new 20-page PDF, reopened in PDFium, and saved via Android document provider. |
| Independent output structure | **PASS** | Pulled saved output was 10,368 bytes; `pdfinfo` reports 20 pages and A4 (595.276 × 841.89 pt). Rendered page 2 shows the foreground PNG stamp at bottom-right. Integration tests additionally compare selected and unselected rendered pixels, transparency, stamp bounds/counts and selectable text. |
| Original source preservation | **PASS** | Fixture and file pulled back from emulator both SHA-256 `dc5998c169a49d6fa3810e9ba8d44bc93b36a8c527f224937ae50c19d602c02d`. |
| History | **PASS** | Exactly one new History row for the release export; opening it displayed the 20-page document in the in-app PDFium viewer. |
| Final release manual undo then redo | **NOT TESTED** | The automated Android integration scenario verifies undo/redo; this final production release smoke did not manually execute both controls. |
| Android share sheet | **NOT TESTED** | Save through Android document storage passed; share-sheet interaction was not exercised in the final release smoke. |
| Cancellation and background execution | **NOT TESTED** | Export retains existing cooperative cancellation and cleanup paths; no cancellation boundary or background/large-image interruption was induced in this final release run. |
| PDF-level embedded image deduplication | **NOT TESTED** | The Dart/session model shares one asset reference and groups equal-bounds page requests. The native writer's PDF object/resource table was not inspected, so PDF-level deduplication is not claimed. |
| JPEG on final release picker | **NOT TESTED** | JPEG EXIF normalization is covered by the reused importer and earlier editor validation; final 8019 watermark picker run used a transparent PNG. |
| Forms, signatures and complex existing annotations | **DEFERRED** | Existing engine preservation checks remain in place; this release smoke used a generated text fixture, not representative complex forms/signatures. No signature-preservation claim is made. |

Runtime screenshots: [settings](screenshots/phase-6d4-3/image-watermark-settings.png), [PDFium preview page 2](screenshots/phase-6d4-3/pdfium-preview-page-2.png), [export result](screenshots/phase-6d4-3/export-complete.png), [exported page 2](screenshots/phase-6d4-3/exported-page-2.png), and [History record](screenshots/phase-6d4-3/history-record.png).

## Performance and memory

Measurements use generated numbered text PDFs and a small generated transparent PNG (158 bytes, 48×32); these are correctness/performance fixtures, not a representative photograph corpus. Durations vary with emulator load.

| PDF pages | Input PDF | Image | Output PDF | Affected pages | App-reported duration | Independent end-to-end duration |
|---:|---:|---:|---:|---:|---:|---:|
| 1 | 2,404 B | 158 B | 2,393 B | 1 | 14 ms | 298 ms |
| 20 | 13,394 B | 158 B | 11,158 B | 3 (pages 2 and 4 semi-transparent; page 5 fully transparent) | 53 ms | 394 ms |
| 100 | 61,046 B | 158 B | 45,844 B | 100 | 177 ms | 461 ms |

An 8-sample Android process PSS run recorded 88,344–450,494 KiB (about 86.3–439.9 MiB). These are periodic samples, **not peak-memory measurements**. The largest observed values are high enough to warrant testing with real larger images and PDFs before raising limits. No cancellation was triggered during these measurements. The 20-page release UI rounded duration to 0.1 s; its saved file was 10,368 bytes (the export summary and provider-reported size formatting differ slightly because the summary uses abbreviated/rounded units).

Output sizes do not prove resource deduplication: stamp annotations and image resources add document overhead, and the fully transparent fixture was assigned to a selected page but PDFium rendered no changed pixels there. Do not infer compression ratios or image-quality results from these synthetic fixtures.

## Build identity and APK sizes

Final release source commit: `c890ad3380abed8c0b1c3cdc1e3fbbdf171c2824` (clean tree at build). Flutter build number **8019**; Android version code **10019**, version name `1.0.0`; package `com.jaranis.fileflow`. The existing identity script verified the installed package matches and launched on `emulator-5554` (ARM64, Android 17/API 37). Airplane mode was 1; Wi-Fi and mobile data were 0.

- ARM64 APK: 54,775,132 bytes; SHA-256 `9c55e46e86797b763b5fa9ec332b935ecb1d712aa913d44f629c58539dd8b157`.
- ARMv7 APK: 46,122,726 bytes.
- x86_64 APK: 60,361,975 bytes.
- No new dependency was added. No qpdf or Office conversion dependency was introduced.

## Limitations and remaining work

- Image watermarks are editable/removable visual Stamp annotations. External PDF editors may remove them; they are not permanent, tamper-proof, or suitable for security/redaction. They are foreground marks; behind-content mode and arbitrary image rotation are unavailable.
- Full release manual undo/redo, Android sharing, cancellation, background execution, JPEG selection in this final picker run, large realistic documents, large photographic assets, PDF image-resource object deduplication and complex form/signature preservation are not tested here.
- Existing import limits are unchanged. The sampled PSS range is not a peak and does not establish safe capacity for 100-page PDFs with large photographs.
- The final release acceptance uses generated numbered PDFs and a tiny synthetic transparent PNG. No real-world visual-quality benchmark is claimed.
- No digital-signature preservation is claimed. Encrypted/password-protected PDFs remain subject to the existing editing limitations.

## Commands recorded

Passed on the final source commit: `flutter pub get`; `dart format --output=none --set-exit-if-changed .`; `flutter analyze`; `flutter test` (97/97); `flutter test --concurrency=1` (97/97); `flutter test integration_test/phase6d4_3_image_watermark_test.dart -d emulator-5554 --reporter expanded` (3/3); `flutter test integration_test/phase6d4_2_editor_acceptance_test.dart -d emulator-5554 --reporter expanded` (2/2); `flutter build apk --debug --build-number=8019`; `flutter build apk --release --split-per-abi --build-number=8019`; and `tool/verify_android_acceptance_build.sh`.

Phase 6D.4.3 is ready for review with the specifically marked release checks outstanding. Stop here and wait for approval before Phase 6D.5; do not merge into `main`.
