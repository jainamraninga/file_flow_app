# Development status

## Phase 6D.4 text watermarks (2026-12-05)

Partial text-watermark support is implemented on `feature/phase-6a-pdf-editor`: custom basic-Latin text, Helvetica size/color/opacity/angle, eight placement presets, current/all/custom page ranges, PDFium-rendered temporary preview, shared session undo/redo, native Watermark annotations, safe export validation, and cooperative progress/cancellation. In the offline API 37 ARM64 emulator, build 8016/versionCode 10016 created an all-pages watermark PDF and reopened it in PDFium; the watermark was visible on sampled pages and one History row appeared. The app displayed 20 pages, 15.6 KB, 0.1 sec. This is bounded runtime evidence only; details and screenshots are in `PHASE_6D4_1_ACCEPTANCE.md`.

Text watermark acceptance remains partial: share, undo/redo on device, current/custom-range exports, each placement preset, rotated-page geometry, cancellation/background execution, independent performance and memory sampling, and input hash checks remain unverified. The image-editor acceptance gate was not completed on build 10016; image watermarks were not implemented. Text watermarks are removable annotations, not permanent marks. `main` remains unchanged. See `PHASE_6D4_1_ACCEPTANCE.md`; do not start Phase 6D.5.

## Phase 6D.3 image insertion (2026-12-04)

`feature/phase-6a-pdf-editor` now supports importing a local PNG/JPEG, previewing it, placing it on a page, selecting/moving/resizing it, setting opacity, deleting, and shared stroke/text/image undo/redo. Images are session-owned temporary assets and export through the existing `pdf_manipulator.addImageStamp` writer as visual PDF Stamp annotations. The original is unchanged. Automated suite now contains 77 passing tests in both parallel and serial runs; analysis and split Android builds pass. Offline ARM64 API 37 release acceptance inserted a PNG, changed opacity, moved it, exported a mixed text/drawing/image PDF, reopened it in PDFium, saved via SAF, opened sharing, and observed a new History row. Input SHA-256 was unchanged. Android image resize was attempted but not confirmed; JPEG/EXIF and transparent output pixels were not verified on-device. Malformed/oversized Android picker handling, rotated/mixed-size page alignment, multi-image stress, and process memory sampling remain open. See `PHASE_6D3_IMPLEMENTATION.md`. No dependency was added; no merge to `main` has occurred.

## Phase 6D bounded visual text slice (2026-12-04)

On `feature/phase-6a-pdf-editor`, a pending text object can be added at a tapped location and exported as a raster-backed PDF Stamp annotation. Stroke/text insertion and text deletion share undo/redo snapshots. Focused tests, full parallel and serial tests (64 each), and `flutter analyze` passed. No dependencies were added. The text is not selectable/searchable PDF text. Image insertion, object transforms, watermarks and page numbers are unimplemented; Hindi/Gujarati rendering remains unverified. An offline ARM64 release check observed a selected word, Clear action, unchanged History count after copying, and PDFium rendering of the visual text stamp. Multi-line selection did not expand beyond a word and remains unverified. See `PHASE_6D_IMPLEMENTATION.md` for build results and unexecuted checks. No merge to `main` has occurred.

## Phase 6B bounded vertical slice (2026-12-04)

Phase 6B's bounded freehand drawing vertical slice is implemented on `feature/phase-6a-pdf-editor`, based on Phase 6A commit `2a8d019231c5c3b621ba063783dc7a125c030306`. Production `main` is unchanged. It adds per-stroke style, Pen/Erase/Pan modes, page-scoped pending-stroke erase and clear, undo/redo, unsaved-change confirmation, and output validation. Existing Stamp, highlight, link, form-field, and rotated-page retention passes a generated automated fixture. Final validation passed: dependency resolution, formatting (63 files), analysis, 56 parallel and serial tests, debug build, and split ARMv7/ARM64/x86_64 release builds. Offline ARM64 emulator acceptance verified rotated-page drawing and alignment, PDFium preview, document-picker save, one history entry, and unchanged input hash. See `PHASE_6B_IMPLEMENTATION.md` for test scope and unexecuted checks. No merge to `main` has occurred.

Phase 5 Office conversions are deferred. No Office conversion engine experiment is active.

## Phase 6C text markup capability review (2026-12-04)

Phase 6C stopped after the required capability review: `pdfrx` supports underlying text selection APIs, but FileFlow has no dedicated selection/copy workflow; `pdf_manipulator` cannot write native Highlight/Underline/StrikeOut annotations onto existing text during rewrite. No text markup tools, dependencies, or visual Stamp fallback were added. Follow-up offline ARM64 checks passed drawing/export/PDFium preview at 180° and 270° and opening Android's share sheet. The encrypted-input check exposed raw `PdfException` stack-trace output; a real signed fixture was unavailable. Details and limits are in `PHASE_6C_IMPLEMENTATION.md`. No Phase 6D work or merge to `main` has started.

## Phase 6C.1 text selection and editor reliability (2026-12-04)

On `feature/phase-6a-pdf-editor`, the editor now preflights local PDFs and maps encrypted, malformed, inaccessible, and unsupported input to concise safe messages. Failed input has no exportable document state. A dedicated Select Text mode uses pdfrx selection handles/ranges and delegate copying, with a text preview and clear action. Switching from text selection back to drawing preserves pending marks; copy is independent of PDF writing/history. Offline ARM64 emulator checks with airplane mode enabled confirmed word selection/handles, preview and Android clipboard overlay, the exact scanned-page notice, friendly password-PDF rejection, and a drawn output reopened in PDFium. Host source fixture hash remained `090142bcf846b1592a87d67e0646fc97c5b0566af70c962fcf27c800094dd4d0`; output was created as a separate 2-page PDF (4.4 KB, UI timing 0.1 s). Full automated/build results and untested checks are in `PHASE_6C1_IMPLEMENTATION.md`. Native text markup remains deferred. No Phase 6D work or merge to `main` has started.

## Current status (2026-12-03)

Phase 4 is complete for its approved bounded scope and merged to `main` at `9f085b288d162ce0a9c19940ba6bea4131162fad`. Post-merge format, analysis, 49 parallel tests, 49 serial tests, debug APK, and split ARMv7/ARM64/x86_64 release builds passed. Offline ARM64 release smoke covered Text to PDF, compression preview/save/history, a 10-page split, exact-position move with undo/redo, insertion, and two-file batch compression/Save All. A retry fault was injected only in the separate development target. Previous Phase 4I boundary-cancellation and 50-page multi-edit sequence evidence is retained below; cancellation was not repeated in this post-merge pass.

The release limits remain: organizer drag is disabled above 50 pages, cancellation is cooperative, Android peak memory and broad 1–100 MB benchmarks are incomplete, the genuine image-quality corpus is small, advanced PDF structures are not fully validated, and the 524,477 ms timing anomaly remains unreproduced. qpdf and Repair PDF are deferred. Phase 5 implementation has not started; planning is tracked on `feature/phase-5-office-conversions`.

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

APK output path: `build/app/outputs/flutter-apk/app-debug.apk`.

## Next

The Phase 5 Office conversion feasibility plan is on `feature/phase-5-office-conversions`. No conversion engine has been installed or integrated; wait for approval before implementation.

## Phase 4E acceptance (2026-12-01)

- Batch PDF compression and atomic output reservation are transferred to `release/phase-4-stable`, based on `54dd606`. The qpdf experiment remains on `experiment/qpdf-android-poc`; no qpdf code or dependency is transferred. Repair PDF is deferred.
- Offline Android manual checks now include Split (10 pages to two 5-page outputs and History), standalone Rotate (new 10-page PDF with first page rotated 90° and PDFium preview), and batch processing of eight identical 200-page synthetic PDFs. See `MANUAL_ACCEPTANCE_REPORT.md`.
- Organizer synthetic files measured 10/50/100/200 pages. Initial first-row exposure for 50/100/200 pages was 2.31/2.32/2.34 seconds; 200-page structural output took 2.52 seconds to result screen and displayed 200 pages. These are emulator observations, not device-wide performance guarantees. See `PDF_ORGANIZER_STRESS_TESTS.md`.
- Acceptance blockers: Insert Pages failed in the UI; drag reorder was not verified; active batch cancellation did not occur before all eight files completed; compression lacks the required class/size/preset matrix and visual quality checks. One same-content batch duration was 524,477 ms and needs controlled reproduction.
- Phase 4 remains on hold. Phase 5 has not started.

## Phase 4F targeted resolution (2026-12-02)

- Insert Pages root cause was a secondary native `PdfFile` reader being released before the editor's deferred page copy finished. The service now passes an explicitly borrowed `FileSource` and retains it until rewrite completion. The exact offline emulator case (10-page base + 50-page appendix) succeeded in 2.8 s; extracted text and dimensions matched all 60 source pages, and PDFium reopened the 139,898-byte output. An automated 50-page image/text/vector insertion regression also passes without rasterizing pages or copying the source PDF fully into memory.
- Drag reorder now uses an explicit drag-start listener on the handle. Offline emulator moved original page 1 to output position 7; output page 1 was original page 2 and output page 7 was original page 1. Undo and redo were verified on device. Last-to-first and 200-page drag operations still need device acceptance.
- Elapsed processing durations use monotonic `Stopwatch`; batch diagnostics now expose stage timings in debug logs. The prior 524,477 ms reading remains unexplained because no controlled three-run Android batch reproduction was completed.
- One offline release-app repeat of eight identical 200-page inputs completed in 5.61 s (per-file median 687.5 ms, maximum 763 ms; 182.2 KB to 105.9 KB shown). Two 32.61 MB image-heavy runs took 1,079 ms and 1,173 ms with no displayed reduction. Both active-cancellation attempts completed before the tap was verified; neither counts as a cancellation pass. Memory and visual quality were not sampled.
- Phase 4 remains on hold: active Android batch cancellation and the representative size/content/preset/quality/memory benchmark matrix are still outstanding. The Phase 4F regression suite and debug/release APK builds passed; see `PHASE_4_READINESS.md` for exact results.

## Phase 4G final deterministic acceptance (2026-12-02)

Phase 4 remains on hold. Added test-only controlled batch cancellation/retry coverage, cancellation check after output validation, a development-only JSON benchmark harness, and synthetic numbered organizer fixture generator. Offline Android confirmed batch cancellation around the native stage preserves earlier successes and the source and leaves no published result; native mid-call interruption is not proven. A 200-page last-to-first gesture changed order but moved the last page only to position 186. Android valid retry and the representative benchmark/visual-quality matrix remain unverified. See `PHASE_4_READINESS.md`, `MANUAL_ACCEPTANCE_REPORT.md`, `PDF_ORGANIZER_STRESS_TESTS.md`, and `COMPRESSION_BENCHMARKS.md`.

Final Phase 4G regression: 45 tests passed in serial, the initial parallel run, and three consecutive parallel repeats. Formatting and analysis passed. Debug and split release builds passed; whole-app artifacts are 276,519,293 B debug, 45,613,590 B ARMv7, 54,315,152 B ARM64, and 59,901,991 B x86_64. The ARM64 release app launched offline and completed a single local 10-page compression smoke test. This does not close the remaining manual/benchmark blockers; Phase 4 remains on hold.

## Phase 4I bounded release candidate before merge (2026-12-03)

`release/phase-4-stable` now has a bounded release candidate. Drag reorder is intentionally disabled above 50 pages with exact-position movement offered. Offline ARM64 release checks verified three exact middle moves with undo/redo and complete numbered page sequences, 50+10-page insertion, sequential two-file batch compression, a 100 MB queued-boundary cancellation with unchanged source/no output, Save All and History. Transient retry was exercised only in the separate debug test target; no injector is in production. Compression quality was compared with PDFium on one legally sourced real photo and one scanned book page, all four presets, three repeats each. Full size-tier and forms/annotations matrices remain unexecuted and are documented as unavailable.

The pre-merge release-candidate checks passed: `flutter pub get`, 59-file format check, analyzer, 49 parallel tests, 49 serial tests, debug build, and split release builds. Exact APK sizes and limitations are recorded in `PHASE_4_READINESS.md`. No qpdf integration/dependency is present. This section predates the Phase 4 production merge documented at the top of this file. Phase 5 implementation is not started.
