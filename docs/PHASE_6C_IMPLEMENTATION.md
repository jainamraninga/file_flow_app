# Phase 6C — text selection and markup capability review

## Outcome

**BLOCKED — do not implement text markup with the current writer API.** No dependency was added and no production editor behavior was changed. The existing `feature/phase-6a-pdf-editor` branch remains based on `a5750ac5ed9e59301fdb0343264a36069ab52f4b`; production `main` was not changed.

The current `pdf_manipulator` API cannot add Highlight, Underline, or StrikeOut annotations to existing page text. It can add image-backed `/Stamp` annotations, but a rectangle or raster stamp is not equivalent to semantic text markup and would lose text geometry/markup behavior. The Phase 6C brief explicitly disallows enabling that fallback without approval. Stop here pending an approved, safe persistence strategy.

## Engine capability review

Reviewed the installed `pdfrx` 3.1.0 and `pdf_manipulator` 6.0.0 sources in the local Pub cache, plus FileFlow's current editor and writer service.

| Capability | Finding |
| --- | --- |
| Text selection | `pdfrx` exposes word selection, selection ranges, selection handles, selection-change callbacks, clear/copy actions, and document/local coordinate conversion. Selection is enabled by default in its viewer parameters. The editor does not yet provide a dedicated selection tool, selected-text preview, or copy action. |
| Character/word geometry | `pdfrx_engine` page text exposes character rectangles; `pdfrx` uses these for word hit testing and selection anchors. |
| Multi-line selection | The viewer represents a selection as a range across page text and paints line ranges. The API supports this; FileFlow has not implemented or acceptance-tested the workflow. |
| Text extraction | Both current dependencies expose text extraction. This is not OCR; image-only pages have no selectable text layer. |
| Annotation reading | `pdf_manipulator` reads annotation subtypes including Highlight, Underline, StrikeOut, and their bounds/text where supported. A readable subtype does not imply a writer for it. |
| Native markup writing | `PdfMarkup` can attach highlight/underline/strikeout/squiggly markup to text newly authored by `PdfBuilder` page text/append-text calls. This does not target or annotate existing text in a document rewrite. |
| QuadPoints | No public API was found in `PdfEdits` or the rewrite editor for supplying `/QuadPoints` on an existing page. The builder's text-anchored markup path does not expose reusable selection quads. |
| Appearance generation | The builder's authored-text markup path generates its own markup. The existing rewrite path offers `addStamp`/`addImageStamp`; no supported appearance-stream writer for arbitrary text markup was found. |
| Annotation removal | No general API to remove an existing annotation or remove an arbitrary annotation by identity was found. The drawing editor's eraser removes only its own pending session strokes. |

Relevant source locations are `pdfrx-3.1.0/lib/src/widgets/pdf_viewer_params.dart` (`PdfTextSelectionParams`, selection delegate, coordinate conversion), `pdfrx-3.1.0/lib/src/widgets/pdf_viewer.dart` (text hit testing and selection ranges), `pdf_manipulator-6.0.0/lib/src/ops/pdf_builder.dart` and `src/bridge/shared_bridge_builder.dart` (markup attached to newly written text), `src/ops/pdf_edits.dart` (existing-document edits and stamps), and `lib/features/processing/services/pdf_annotation_service.dart` (FileFlow's current Stamp export).

## Targeted Phase 6B follow-up

Executed 2026-12-04 on the offline ARM64 Android emulator `emulator-5554` (Android 17/API 37, 16 KB page size). No network was active. A local four-page fixture used rotations 0°, 90°, 180°, and 270° with distinct page labels and mixed dimensions. Fixture SHA-256: `48aae864a3a320cd818be57ee9604ac9fb6bbcf58ac465aa1c4ed199055bc0a1`.

- Drew a blue 6 pt, 70% opacity stroke while page 3 (180°) was current, then a separate stroke while page 4 (270°) was current. The editor's page indicator advanced to Page 4; the page 4 stroke rendered vertically, consistent with the rotated page geometry.
- Saved as a new PDF. The result screen reported 4 pages, 5.0 KB, and 0.1 s (UI-reported; not a benchmark). The existing PDFium preview reopened the result and displayed both marks on the intended rotated pages, with the original page text visible. This is a visual check, not a PDF object-level QuadPoints test.
- Opened Android's native share sheet for `phase6c-rotations annotated.pdf`; the sheet showed one PDF. No destination was selected.
- Encrypted input: generated a local password-protected one-page PDF with password `secret` and opened it in the editor. The viewer displayed the raw `PdfException: No password supplied by PasswordProvider` plus stack trace rather than a concise unsupported-file message. The save action remained disabled because no drawing could be made. The export service contains encryption checks, but this manual attempt did not reach that check. This is an existing error-presentation defect and remains unresolved in this blocker-only pass.
- Signed PDF warning: not executed. A genuine certificate-backed signed fixture was not available locally, and no test signing fixture/toolchain was established. The signature warning path exists in source; this is not runtime verification.
- Zoom/pan with marks, source hash comparison for this newly generated fixture, text selection/copy, textless scan messaging, and history count for this new run were not separately repeated. Prior Phase 6B checks cover zoom, a 90° rotated page, unchanged source hash, save, and one history record as recorded in `PHASE_6B_IMPLEMENTATION.md`.

No output-level timing, memory, signature-preservation, or annotation-subtype claim is made from this small fixture.

## Implementation and validation

No editor code or tests were added because no approved persistence path exists for text markup. No new dependencies, engines, OCR, backend, qpdf, Office work, or full-page rasterization were introduced. Text selection, copy, highlight, underline, and strikeout are not implemented as FileFlow editor features. The existing freehand Stamp editor remains unchanged.

Phase 6C repository validation was rerun after documentation changes: `flutter pub get` passed; `dart format --output=none --set-exit-if-changed .` reported 63 files, 0 changed; `flutter analyze` passed with no issues; parallel `flutter test` passed all 56 tests; `flutter test --concurrency=1` passed all 56 tests; debug APK and split ARMv7/ARM64/x86_64 release builds succeeded. APK sizes were debug 317,576,608 bytes, ARMv7 45,761,554 bytes, ARM64 54,381,192 bytes, and x86_64 59,968,035 bytes. `git diff --check` passed. No Phase 6C feature-specific automated tests exist because no product code was implemented.

## Recommendation and next step

Do not ship or label text markup as available. Keep the current editor unchanged. Revisit only after an explicitly approved writer capability provides a supported way to create valid markup annotations with text selection quads on existing PDF pages, and then test annotation subtype, appearance, text preservation, rotation, undo/redo, and PDFium rendering. A Stamp fallback requires separate approval and must be disclosed as visual-only. Phase 6D or broader editor work has not started.
