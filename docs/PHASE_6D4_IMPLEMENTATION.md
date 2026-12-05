# Phase 6D.4 — Text and Image Watermarks

## Status and recommendation

**PARTIAL — text watermark implementation is present; Android release acceptance is not complete; image watermarks remain gated and were not implemented.** Do not treat Phase 6D.4 as fully accepted. No Phase 6D.5 work has started.

The work is on `feature/phase-6a-pdf-editor`, based on commit `a303725615de2ea661d3b2e6372c187fafb8d1e3`. `main` is unchanged.

## Acceptance gate and Android build identity

The starting report identified the latest installed app as Flutter build number `8015`, Android version code `10015`. The device became unavailable during this run: `adb` returned `no devices/emulators found`. Thus the gate requiring image insert, move, resize, undo/redo, export, and preview comparison on that installed package was **NOT TESTED** here. Earlier image resize evidence is documented separately in `PHASE_6D3_1_VALIDATION.md`; it is not combined with this release run. Image-watermark development remained disabled.

The final artifacts built in this run use Flutter `--build-number=8016`. The ARM64 APK manifest reports Android version code `10016` (application ID `com.jaranis.fileflow`). The final APK was not installed because no emulator was available.

## Engine capability review

The pinned `pdf_manipulator` 6.0.0 `addWatermark` API modifies an existing document, accepts custom text, font size, RGB color, opacity, rotation, a page set, a position, and a foreground/background layer. The bridge does **not** serialize `PdfWatermarkStyle.fontName`; its native writer uses Helvetica. The UI therefore offers Helvetica only.

The selected foreground mode writes a PDF `/Subtype /Watermark` annotation with a text appearance stream. Automated integration confirmed the subtype is present and the watermark is visibly rendered by PDFium. The watermark string was not present in ordinary page text extraction; it is not claimed to be searchable/selectable page text. Page-size and rotation preservation are checked by export validation. Background mode is not exposed because its content-stream path and preview behavior were not verified end-to-end.

Image watermarks are deferred. The image acceptance gate for the latest installed package could not be completed, including resize undo/redo, preview/export geometry, transparency, EXIF and rotated-page alignment. No image-watermark UI or engine path was added.

## Implemented text-watermark workflow

- Add a pending multi-page text watermark to the current editing session.
- Edit or remove a pending watermark. Apply/edit/remove each makes one shared undo/redo session action even when it targets several pages.
- Set single-line basic Latin text (up to 80 characters), Helvetica, size 8–96 pt, RGB text color, 10–100% opacity, and angle from -90° to +90° in the UI.
- Choose Center, Diagonal center (45° default, adjustable), or any of the six corner/edge presets. Exact top-center and bottom-center rectangles use 24-point margins. Corners use the engine's 24-point margin and 30% page-width/8% page-height rectangle.
- Target the current page, all pages, or a custom 1-based range. Expressions such as `1-3,7,9-12` are supported. Repeated page numbers are coalesced; empty, malformed, reversed, zero, and out-of-range expressions are rejected. The selected-page count is shown before application.
- Preview creates a temporary rewritten copy of the original PDF and opens that copy in PDFium. Closing the preview deletes the temporary directory and leaves the editing session unchanged. The preview is rendered by the same native watermark API and geometry mapping used by export.
- Export checks cancellation between page operations and reports per-item progress. Watermark annotations are validated separately from Stamp counts. Existing page text, page count, page dimensions, rotations, annotations, forms, signature-field count, and source bytes are checked by the existing safe export path. The original is never the output target.
- Successful UI save continues through the existing one-result/one-history-record flow. This History behavior is not yet verified manually on Android for a watermark export.

Length validation estimates glyph width from Helvetica size and text length, applies the configured rotation to the estimated bounds, and rejects settings that do not fit the selected position rectangle. This is a conservative estimate, not font-metric shaping; visual confirmation remains available in the actual PDFium preview.

## Automated validation

`flutter pub get` completed with no dependency changes. Formatting passed (72 files, zero changed by check), `flutter analyze` reported no issues, and the complete suite passed **84/84 in parallel and 84/84 serially**. The focused watermark suite passed 6/6, including cancellation cleanup.

Focused watermark tests verify range parsing, duplicate coalescing, invalid ranges, configuration limits, one-action multi-page undo/redo, update/remove history, only-selected-page watermark annotations on three mixed-size pages, preservation of original page text/dimensions/rotation, original source bytes, absence of the watermark from page text extraction, PDFium rendered appearance, and temporary preview PDF rendering/cleanup.

Debug and split release APK builds succeeded. No dependency was added; `pubspec.yaml` and `pubspec.lock` are unchanged.

| Artifact | Bytes |
| --- | ---: |
| Debug universal APK | 317,788,568 |
| Release ARMv7 APK | 46,057,090 |
| Release ARM64 APK | 54,709,496 |
| Release x86_64 APK | 60,296,339 |

## Validation status matrix

| Check | Status | Evidence / limit |
| --- | --- | --- |
| Engine foreground Watermark annotation | PASS | Native output lists `/Subtype /Watermark`; PDFium render changes visibly. |
| Custom text, RGB, opacity, angle and page position | PASS (host/API) | API inspection plus automated generated-PDF output. Only Helvetica is supported through the bridge. |
| Selected page set and mixed page sizes | PASS (host) | Three-page output watermarks pages 1 and 3 only; page 2 remains untouched. |
| Page range parser and duplicate handling | PASS | Focused tests cover examples, dedupe, empty, invalid, reversed, zero and out-of-range input. |
| Text appears as searchable page text | NOT SUPPORTED | Automated text extraction confirms the watermark is not ordinary page text. |
| Custom font selection | NOT SUPPORTED | Public Dart field is not sent by the bridge; UI exposes only Helvetica. |
| Background watermark mode | NOT TESTED / NOT EXPOSED | Native API source has a background path, but no end-to-end output/preview check was performed. |
| Accurate pre-apply PDFium preview | PASS (host) | Temporary output uses the same watermark writer/geometry and PDFium reopened/rendered it. |
| Undo/redo on Android and History count | NOT TESTED | Session and service have automated tests; no emulator is connected. |
| Rotated-page preview/export alignment | NOT TESTED | Page rotation is structurally preserved by tests, but no visual rotated-page watermark comparison was run. |
| 20-page performance, duration, output size and memory | NOT TESTED | No 20-page timing or process-memory sample was collected. |
| Offline Android release acceptance, save/share | NOT TESTED | `adb` reported no connected device/emulator. |
| Final package installed and launched | NOT TESTED | Build succeeded; version code 10016 artifact was not installed. |
| Image-watermark gate | NOT TESTED (GATED) | Latest package's device gate is outstanding; image watermarks remain unavailable. |

## APK and feature limitations

- Image watermark insertion and placement are unavailable until Phase 6D.3 image acceptance passes on the final release package. No image capability is inferred from text-watermark results.
- Only foreground text watermarks are exposed. Background mode, custom fonts, Unicode/non-Latin watermark text, tiled watermarks, and visual signatures are not supported by this UI.
- The dialog and pending editor overlay were not manually checked on Android. The modal Preview is an actual PDFium render; pending marks shown over the editor page are an interactive approximation until export.
- Native Watermark annotations may be edited or removed by PDF software that supports annotations. They are not page-content text. Rewriting signed documents can invalidate digital signatures; no signature-preservation claim is made.
- Android performance/cancellation boundaries, SAF save/share, exact History count, all presets, rotated pages, 20-page output, and process memory remain unverified.

## Phase 6D.6 acceptance backlog carried forward

- Re-run the image acceptance gate on the final installed package: insert, move, resize, aspect ratio, undo/redo, export and PDFium comparison.
- Exercise transparent PNG behavior in import preview, editor overlay, and exported PDFium output; test alpha separately from opacity.
- Test JPEG orientation metadata with asymmetric known-orientation fixtures.
- Compare preview/export geometry on 0°, 90°, 180° and 270° pages with mixed dimensions.
- Verify zoom/pan/page switching, Android picker rejection of malformed/oversized files, and bounded 5–10 image stress.
- Record sampled Android memory (not peak memory), output size/time, temporary asset cleanup and final-package source hash/history behavior.
- Complete Android watermark acceptance for current/all/custom ranges, color/size/opacity/angle/presets, undo/redo, save/share/history, and a bounded 20-page run before calling Phase 6D.4 accepted.
