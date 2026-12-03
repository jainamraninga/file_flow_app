# Phase 6A — PDF editor foundation

## Status and scope

Implemented the first freehand drawing vertical slice on `feature/phase-6a-pdf-editor`, based on `origin/main` at `c43ad7c430db552b9fcff54db9a26f27bc6af55c`.

The Tools catalogue now opens **Draw on PDF**. The editor opens a local PDF, lets the user draw on multiple pages, undo and redo strokes, and saves a new PDF copy. It does not modify the input file. This is the bounded Phase 6A slice; highlighting, underlining, strikethrough, text notes, selection, and erasing were not implemented.

## Existing architecture reviewed

- `pdfrx` 3.1.0 uses PDFium for the existing reader and result preview. Its page overlays expose page-local drawing surfaces. Its PDF point conversion accounts for page rotation and display scale.
- `pdf_manipulator` 6.0.0 is the existing Rust-backed PDF engine. The public editor supports rewriting a source document and adding image Stamp annotations to selected pages. It also lists annotation subtypes and reads page geometry and text.
- The page organizer already uses structural rewrites, `FileSink`, cancellation tokens, and collision-safe `OutputFileService` outputs.
- `ConversionHistoryRepository` records completed exports. The existing PDF result screen handles PDFium preview, save, and share.
- Structural page edits use `PdfEditingSession`; this feature adds a separate bounded stroke undo/redo session because its actions are drawings, not page edits.
- No application native bridge or additional native package was needed. No dependency was added or upgraded.

## Persistence strategy and terminology

The Rust engine does not expose a public arbitrary `/Ink` path-writing API for an existing PDF. Its supported image-stamp writer is used instead. Each stroke is rasterized into a small transparent PNG and written as an actual PDF `/Stamp` annotation with a page-local rectangle. Strokes are stored in normalized page coordinates and converted through the viewer's page transforms; page rotation is handled by `pdfrx` when converting between screen and PDF coordinates.

These are **raster-backed Stamp annotations**, not native editable vector Ink annotations. The original page content is structurally rewritten and retained; the full page is not rasterized. The existing selectable text remained extractable in automated output validation. There is no claim that signature validity, forms, links, or every existing annotation type survives rewriting; those cases were not tested in this slice.

## Implemented behavior

- Open a PDF through Android's local file picker and view it in PDFium.
- Toggle freehand drawing; drawing is captured in page-local PDF coordinates.
- Keep changes as pending strokes across multiple pages.
- Undo/redo whole stroke actions (bounded history of 100 actions).
- Disable viewer pan and zoom while drawing so a one-finger stroke is unambiguous; pan/zoom resumes when drawing is turned off.
- Export as a new file using the existing output service.
- Cooperatively cancel an in-progress engine export. Failed/cancelled outputs are removed.
- Reopen and validate the exported PDF, page count, page dimensions, rotations, and the added Stamp subtype count per page before reporting success.
- Add one history record after successful export, then use the existing PDFium preview/save/share screen.
- Write only to a newly allocated output path and compare source size/modified time before and after export. The automated regression test compares the source bytes directly, and the emulator acceptance run compares the source SHA-256 before and after.

## Validation evidence

### Automated

On the Phase 6A working tree:

- `flutter pub get` — completed; dependency lockfile unchanged.
- `dart format --output=none --set-exit-if-changed .` — passed, 63 files checked.
- `flutter analyze` — passed with no issues.
- `flutter test` — passed, 51 tests.
- `flutter test --concurrency=1` — passed, 51 tests.
- Focused `flutter test test/pdf_annotation_test.dart` — passed, 2 tests.
- Tests cover stroke undo/redo order, actual Stamp subtype writing, output page size, selectable text extraction, and source byte preservation.

The first full test run exposed the expected catalogue allowlist change for enabling this tool; the test was updated and the final parallel and serial suites both passed.

### Offline ARM64 emulator

Tested the final split ARM64 **release** APK on `sdk gphone16k arm64`, Android 17 / API 37, with the emulator reporting a 16,384-byte memory page size. The emulator was offline during this check.

Used a locally generated two-page numbered fixture (A4 page 1, A5 page 2 with 90° rotation). In the app, drew a stroke on each page, exercised undo and redo, saved a new copy, and viewed both pages in the existing PDFium preview. The strokes appeared over the intended page locations, including the rotated page. The result preview showed 2 pages; its page 2 preview showed the rotated text and stroke. The History screen contained exactly one `Draw on PDF` record after a clean-data run. The original fixture SHA-256 was `1254826c4eb6e8bc76d0c5ab282aa0d8640192dbe05d6f8e5238b51ae556db24` both before and after export.

The first page was A4 and second page was rotated A5, so the emulator exercised mixed page dimensions and rotation. Zoom was not separately exercised at runtime. While drawing is enabled the viewer intentionally disables zoom and pan; after drawing is disabled, the overlay is rendered from stored normalized PDF coordinates and the viewer's coordinate conversion. Multi-pointer pinch behavior with existing strokes remains a follow-up manual check.

### APK builds

Final builds completed with `flutter build apk --debug` and `flutter build apk --release --split-per-abi`:

| Artifact | Size |
| --- | ---: |
| Debug universal APK | 317,552,569 bytes (303 MiB) |
| Release ARM64 APK | 54,380,812 bytes (51.9 MiB) |
| Release ARMv7 APK | 45,695,638 bytes (43.6 MiB) |
| Release x86_64 APK | 59,967,655 bytes (57.2 MiB) |

These are whole APK artifact sizes, not the incremental size of the annotation feature. The existing supported release ABIs were built; no ABI was dropped.

## Limitations and not-tested items

- The exported appearance is raster per stroke inside a real Stamp annotation. It is not an editable vector path; stroke geometry cannot be adjusted after export as a path.
- Annotation appearance resolution is fixed at 3 pixels per PDF point; very fine zoom or print magnification may reveal raster edges.
- There is no eraser, selection/move tool, color/width controls, markup annotation toolbar, or in-session cancellation for a stroke.
- Pan and zoom are intentionally paused during one-finger drawing. Separate runtime pinch-zoom validation with annotations already present was not performed.
- Android emulator execution covered ARM64 only. ARMv7 and x86_64 APKs built successfully but were not run on devices.
- Forms, links, comments, existing stamps, encrypted files, damaged files, and digitally signed PDFs were not included in the editor fixture. No signature-preservation claim is made.
- Output save-to-provider and share actions were not manually repeated in this editor run; they remain the existing result screen workflows.
- No visual regression corpus beyond the numbered mixed-size/rotated fixture was tested.

## Recommendation

Continue with a focused Phase 6A review of zoom/pan with saved strokes and a wider sample of existing annotations and signatures before adding more tools. Keep later markup features disabled until the engine exposes and validates the corresponding PDF annotation types. Do not describe these marks as native Ink, highlight, underline, or text annotations.
