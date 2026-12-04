# Feature status

## Implemented and validated

- Home, Tools, Files, History, and Settings destinations, searchable catalogue, and persisted light/dark/system themes.
- Android system document picker for supported source types.
- Image to PDF: multi-image selection, reorder, rotate, page size/orientation, margins, fit mode, quality, progress, cancellation, validation, preview, rename, save, and share.
- PDF to JPG and PDF to PNG: selected-page ranges, resolution and quality controls, progress/cancellation, rendered gallery, save, and share.
- Text to PDF: typed/pasted text or imported TXT, page and typography settings, preview, rename, save, and share.
- PNG to JPG and JPG to PNG: batch conversion, optional resizing, JPEG quality/background settings, and gallery outputs.
- Persistent local conversion history with search, operation filter, preview, share, and history-record deletion.
- Collision-safe private output paths and SAF-based export destinations.
- PDF organization: merge, split, extract pages, remove pages, rotate pages, visual thumbnail organizer with reorder/duplicate/insert, and session-level undo/redo. These use structural PDF edits and create new files without overwriting inputs. Drag reordering is available up to 50 pages; for longer documents it is disabled and the exact-position Move to Page control remains available.
- PDF analysis: PDF version, page count and dimensions, encryption indicator, standard Info metadata, signature indicators, image count, annotation count, and form field count.
- PDF compression: lossless, high-quality (300 DPI/quality 90), recommended (150 DPI/quality 75), and extreme (96 DPI/quality 45) engine policies. The engine avoids output larger than the source; page count, dimensions, and selectable text are checked. Results display measured input/output sizes, reduction, duration, and a PDFium preview.
- Batch PDF compression: multiple local PDFs use one shared preset and are processed sequentially through the existing Rust engine. Per-file status, overall progress, cooperative cancellation at task/document boundaries, partial success, retry/resume, per-output history, and saving successful outputs are implemented. Automated service tests and offline ARM64 release workflows pass. Retry after a test-only transient failure was exercised only in a separate development target.
- PDF structure and embedded-image optimization share the engine's full-save compression path. Image reduction skips unsupported formats and reports outcomes internally; user-facing detailed skipped-image reports are not yet displayed.
- Remove metadata: standard metadata sanitization, with a new output file and original retained.
- Flatten forms and annotations: engine-supported structural flattening, with UI warning that content becomes non-editable and signatures may be invalidated.
- Draw on PDF (Phase 6A/6B): page-normalized freehand strokes with per-stroke color, width, and opacity; pan/zoom mode; page-scoped pending-stroke eraser; bounded undo/redo; clear current page; and export as raster-backed PDF Stamp annotations to a new file. Output is reopened and checked for text, page geometry, annotation/form snapshots, and signature-field count. This is not native editable Ink or text markup.
- Select Text (Phase 6C.1): dedicated pdfrx text-selection mode with long-press word selection, selection handles/ranges, selected-text preview, copy to Android clipboard, and clear selection. Selection and copying do not change pending drawing marks or create history entries. Image-only pages display a no-selectable-text message; OCR is not provided.
- Add visual text (Phase 6D.2 feature branch): enter up to 500 characters with multi-line layout, choose 8–72 pt size, preset/custom color, bold/italic, alignment and 10–100% opacity with a live preview; select pending objects by stable ID; edit, move, resize, delete; and use shared stroke/text undo/redo before saving a new PDF. Export is a bounded image-backed Stamp, not selectable/searchable/editable text or a native FreeText annotation. Object rotation and pixel-verified alignment on rotated pages remain unverified/deferred.

## Not implemented

Repair PDF is deferred and is not implemented or exposed. Permanent qpdf integration is deferred; the experiment remains on its separate branch. Custom compression controls, comprehensive structural validation, advanced document-property analysis, and linearization are not exposed. Office conversion, native Ink/highlight/underline/strikeout annotations, text notes, signature authoring, PDF security, scanning/OCR, and AI remain unavailable. Native text markup remains unsupported. Image insertion, arbitrary text-object rotation, watermark UI and page numbering are not implemented. Password-protected/encrypted PDFs are unsupported for editing. Text additions are raster-backed visual Stamps with local platform font fallback; they are not editable/searchable/selectable after export. Rotated-page preview alignment and Hindi/Gujarati shaping require device validation. See `PHASE_6D2_IMPLEMENTATION.md` for the detailed behavior and checks. Phase 5 Office conversions are deferred.
