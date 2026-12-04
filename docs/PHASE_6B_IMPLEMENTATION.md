# Phase 6B — PDF drawing editor improvements

## Status

Phase 6B work is on `feature/phase-6a-pdf-editor`, descended from the approved Phase 6A feature branch. It extends the bounded freehand drawing editor; it does not implement the full annotation toolbar described for later work. This document records checks actually completed and distinguishes Android acceptance from automated evidence.

## Architecture and persistence

- The editor uses the existing `pdfrx` 3.1.0 PDFium viewer and the existing Rust-backed `pdf_manipulator` 6.0.0 writer. No dependency or native bridge was added.
- Each pointer location is converted by pdfrx from the page overlay to PDF page coordinates, then stored normalized against the unrotated page width and height. Rendering converts those coordinates back through the same pdfrx page transform, including rotation. Pan/zoom is available in Pan mode; editing gestures are captured only in Pen or Erase mode.
- Stroke color, PDF-point width, and opacity are captured on each immutable stroke when it begins. Later toolbar setting changes do not change existing strokes.
- Export rasterizes each stroke appearance into a transparent PNG and writes a real PDF `/Stamp` annotation. These are raster-backed stamps, not vector Ink or native highlight/underline/strikeout annotations. Source pages are not rasterized; selectable text remains present in tested output.
- Stroke appearance targets 3 pixels per PDF point. Each stamp bounds is capped at 4096 pixels on its longest edge and 16 megapixels; unusually large stroke bounds reduce the effective resolution. This bounds the temporary raster allocation per stroke, but does not bound memory for an arbitrarily long editing session.
- Outputs are allocated to a new private path. Before the output is published, the writer reopens it and checks page count, page dimensions, rotation, extracted text, new and existing stamp counts, non-stamp annotation records, form field snapshots, and signature field count. Failed validation deletes the output. History is written once after export succeeds; the existing result screen supplies preview, save, and share.

## Implemented controls

- Pen, stroke-level Erase, and Pan/zoom modes with selected-mode state.
- Preset black, red, blue, green, yellow, and white colors plus a custom HSV color dialog.
- 1, 2, 4, 6, and 10 PDF-point widths; opacity from 10% through 100%.
- Undo/redo for adding and erasing strokes; clear current page is undoable and requires confirmation.
- Erasing is page-scoped and only hits pending session strokes. Pointer movement is interpolated in PDF points so a fast crossing can hit a pending stroke. Original page content and pre-existing annotations are not an eraser target.
- Unsaved marks prompt before leaving or replacing the selected PDF. Discard clears the pending session without editing the original.
- Detected digital signatures produce a warning that a rewrite may invalidate them.
- Encrypted PDFs are rejected before output creation when the engine reports encryption. Password-protected or damaged inputs that fail inspection receive an unsupported-input error.

## Automated tests

Automated evidence added in Phase 6B covers style persistence, page-scoped hit-testing, erasure, clear/undo/redo, output Stamp creation, unchanged source bytes, selectable text, multi-page annotation, mixed page sizes, and preservation of a generated fixture containing an existing Stamp, highlight, hyperlink, form field, and 90° page rotation.

Final validation on 2026-12-04: dependency resolution passed; whole-repository format check passed (63 files, no changes); `flutter analyze` passed with no issues; parallel and serial test suites passed (56 tests each); debug APK and split ARMv7, ARM64, and x86_64 release APK builds passed. The debug APK is 317,576,608 bytes; release APKs are ARM64 54,381,192 bytes, ARMv7 45,761,554 bytes, and x86_64 59,968,035 bytes. Automated tests are not presented as device acceptance.

## Existing document compatibility

The generated compatibility fixture's existing Stamp, highlight, link annotation entry, form-field snapshot, text, page count, and 90° rotation survived structural rewriting in automated tests. This is one generated fixture, not a broad compatibility guarantee. The engine's annotation read API exposes link subtype and bounds, but does not expose all link actions or destination semantics; exact destination preservation was not independently parsed.

No signed fixture with a certificate and no encrypted/password-protected fixture was available to this test run. Signature validity is not claimed to survive rewriting. A detected signature warning is displayed, and the user must independently verify a resulting signature. If the writer drops the signature field, export validation rejects and removes the output.

## Android acceptance

Executed on the offline ARM64 Android emulator (`emulator-5554`, 16 KB page size) using the installed ARM64 build:

- Opened a two-page numbered PDF with a second page rotated 90 degrees. Pen controls were used with green, 4 pt, 70% opacity. Zoom changed from 67% to 105% and back; after scrolling to the rotated page, the page indicator read Page 2 and the stroke remained aligned with that page's content.
- Exported a new 2-page, 9.8 KB PDF (UI-reported 0.1 s). The existing PDFium preview reopened it; page 1 and rotated page 2 rendered, and the green mark appeared on page 2. A previously drawn mark appeared on page 1. Automated export tests separately verify selectable text, page count, dimensions, rotation, and source bytes.
- Drew a red 2 pt, 100% opacity stroke on page 1, erased it with a crossing gesture, and verified the page returned to zero pending strokes. Undo restored that red stroke and redo removed it again. Drew another pending stroke, used Clear Page and confirmed the dialog; undo restored the stroke and redo cleared it again. These were direct UI checks on the emulator.
- Saved via the Android document picker; the app reported “Saved to the selected location.” History showed exactly one “Draw on PDF” record for the export.
- The original fixture SHA-256 remained `1254826c4eb6e8bc76d0c5ab282aa0d8640192dbe05d6f8e5238b51ae556db24` after export.

Phase 6B follow-up on 2026-12-04 opened the Android share sheet successfully and manually drew/exported/reopened marks on 180° and 270° rotated pages using a four-page mixed-size fixture. The export preview showed the marks on the intended pages. The encrypted fixture opened into a raw `PdfException` stack trace rather than a friendly unsupported-file message; export-time encryption rejection was not reached in that run. A genuine signed fixture was not available, so the warning path remains unverified at runtime. Other Android architectures were not runtime-tested. See `PHASE_6C_IMPLEMENTATION.md` for exact fixture and outcome.

## Limitations and remaining work

- Drawings remain raster-backed Stamp annotations. They are not editable vector paths and do not become semantic highlight, underline, strikeout, note, or text-box annotations.
- Undo history is bounded to 100 editing actions and remains in memory for the current screen session. The editor has no recovery across app termination.
- An eraser gesture records removals as separate undoable stroke actions. It cannot remove original PDF text, vector graphics, images, or annotations.
- Encrypted files are unsupported for this writer path. Signed PDFs may lose signature validity even when signature fields remain.
- Existing stamps are guarded by subtype counts; the fixture checks representative annotation metadata, not every PDF annotation subtype or vendor-specific object. Attachments, tagged accessibility structure, JavaScript/actions, XFA, embedded files, and unusual extensions remain unvalidated.
- The resolution cap protects individual appearance images, but a document with many very long strokes can still require substantial aggregate memory and output size.
- Android runtime is validated on the available ARM64 emulator only. ARMv7/x86_64 build results do not establish runtime behavior on those architectures.
- Save and history were manually exercised from the editor result. Share and additional 180°/270° rotation checks passed in the bounded Phase 6C follow-up; encrypted input currently exposes the viewer stack trace described above.
- Phase 5 Office conversions remain deferred. Phase 6C was limited to capability review and targeted validation; Phase 6D and later features have not started.
