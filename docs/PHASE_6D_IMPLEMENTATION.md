# Phase 6D — PDF content additions (bounded implementation)

**Branch:** `feature/phase-6a-pdf-editor`  
**Baseline:** `761e34589b69bd9f59bb356c7a68d7913c9bfb9c`  
**Status:** visual text placement is implemented as a bounded first slice. Image insertion, general object selection/manipulation, watermarks, and page numbering are not implemented. This work is not a Phase 6D completion claim.

## Engine capability findings

The locked `pdf_manipulator` 6.0.0 API has separate existing-document rewrite methods for `addStamp`, `addImageStamp`, and `addWatermark`. Image stamps accept PNG/JPEG data, page sets, bounds, and opacity. The watermark API accepts text, page sets, font size/name, color, opacity, angle, position, and foreground/background layer. Its watermark behavior is distinct from the arbitrary text and image stamps used by this editor.

The package also has a PDF builder that creates new documents with page content and text operations. That builder is not an API for appending arbitrary text to an existing page. Existing-page arbitrary text is therefore rendered by Flutter to a bounded transparent PNG and persisted through `addImageStamp`. This output is a visual PDF Stamp annotation. It is not selectable/searchable PDF text, vector page content, or a native FreeText annotation. The source page is not rasterized.

The writer API exposes opacity for stamps and styles for watermarks. It does not expose an arbitrary rotation transform for an image stamp. The first text placement tool does not surface rotation, font controls, custom color, or font selection. No claim is made that Hindi/Gujarati glyph rendering is verified. Native text markup remains out of scope.

## Implemented slice

- The existing editing session now records stroke and text snapshots in one undo/redo stack. Text objects have stable IDs, page indices, normalized coordinates, dimensions, style fields, and bounded text length/count.
- The editor offers **Add text**. The user enters up to 500 characters and taps a page to place the pending text. It previews on the page and can be removed with **Delete last text on page**. Undo/redo includes text insertion and deletion.
- Text is rasterized only within its own bounded rectangle at up to 3 pixels per PDF point (maximum dimension 4096) and exported as a Stamp annotation. Export reopens the output, checks page count, original selectable text, dimensions/rotation, form/annotation snapshots, and signature-field count. Originals remain separate files.
- A text object is limited to 100 pending objects per session. Output placement is rejected for invalid page bounds, text length, opacity, size, or unsupported nonzero object rotation.

This is a simple visual text placement path. Full object selection, drag/resize/rotate handles, post-placement text editing, image insertion, image-backed watermarks, page numbering, page-range UI, and watermark preview are not implemented. Do not expose or describe them as available.

## Coordinates and document preservation

Positions and sizes are normalized to the page's unrotated PDF coordinate space. Export translates these values to each page's point dimensions and adds one image-backed stamp. No full-page rasterization occurs. Original text, page geometry, existing supported annotations/forms, and signature field count are checked after rewriting. Rewriting a digitally signed document can still invalidate its cryptographic signature; no signature-preservation guarantee is made.

Rotated-page text placement, mixed-page-size visual alignment, and visual rendering of text on unusual encodings have not received dedicated Android acceptance. The current text overlay maps its anchor with pdfrx's page-coordinate conversion, but the full rotated-page text case remains unverified.

## Automated validation

Focused `test/pdf_annotation_test.dart` passed with 11 tests, including mixed stroke/text undo/redo and text-stamp output reopening, original text preservation, and unchanged source bytes. The full parallel suite passed with 64 tests. The full serial suite passed with 64 tests. `flutter analyze` passed with no issues. No dependency or lockfile changes were made. Formatting passed for changed Dart files.

The final debug APK and split ARMv7/ARM64/x86_64 release APKs built successfully. The offline release emulator check below covered text placement, export, PDFium preview, history, undo/delete, and source preservation for one two-page fixture.

## Phase 6C.1 release checks observed in this run

Device: `emulator-5554`, ARM64 API 37. Airplane mode remained enabled (`settings get global airplane_mode_on` returned `1`). A release APK built from the Phase 6C.1 baseline was installed.

- A single word could be selected; the preview and dedicated **Clear text selection** action appeared. Clear removed the selection.
- Copying text displayed **Text copied**. The History list contained three entries before the copy and still contained the same three after it.
- A drag across the line boundary did not expand the selection. Multi-line selection remains unverified.
- History contained three records before copying and the same three after. The release-run copy/history check passed. Selection-to-drawing mode transition, encrypted/malformed rejection, and drawing/export were not repeated in this release-run segment; earlier Phase 6C.1 checks are described separately in `PHASE_6C1_IMPLEMENTATION.md` and were not treated as newly executed here.

### Phase 6D text stamp

The ARM64 release APK was installed on the same emulator with airplane mode enabled. The two-page `phase6c1-text.pdf` fixture opened; the Add text dialog accepted “FileFlow text stamp”; the text appeared at the tapped location; and Save as new PDF produced `phase6c1-text annotated (1).pdf`. The existing PDFium result screen reopened it and visibly rendered the stamp. UI-reported output was 2 pages, 9.9 KB, and 0.1 seconds. History increased from three entries to four, exactly one record for the successful export. The emulator Download source SHA-256 remained `090142bcf846b1592a87d67e0646fc97c5b0566af70c962fcf27c800094dd4d0`.

The initial runtime pass exposed a stale `0 pending marks` status for a text-only edit. The final version 2006 release installation confirmed the corrected `1 pending object` count. Deleting the pending text changed the count to zero; Undo restored it to one. No mode transition, malformed/encrypted handling, or Android document-storage save/share action was newly validated on this text-output run.

## APK sizes and performance

Final debug and split-release build sizes: debug universal APK 317,663,756 bytes; ARM64 54,512,464 bytes; ARMv7 45,827,290 bytes; x86_64 60,099,307 bytes. These are whole-application artifact sizes, not an incremental Phase 6D delta. The emulator Save UI reported 0.1 seconds for the 2-page 9.9 KB text-stamp output; this single run is not a benchmark. Sampled process memory and Android output rendering performance have not been measured.

## Unimplemented or unverified work

- Image picking/insertion, transparency, dimensions/decoded-memory validation, resizing, rotation, and image deletion.
- Text style editor for font size, color, bold/italic, alignment, opacity, rotation, and post-placement editing.
- General Select Object mode and move/resize/rotate handles.
- Text/image watermark UI, all-page/custom-range application, placement presets and preview. The writer's text watermark API is available, but FileFlow has not validated and exposed it.
- Page numbering.
- Hindi and Gujarati font fallback, PDFium visual comparison for the text stamp, rotated/mixed-page text placement, cancellation cleanup on-device, Android storage save/share/history for new text output.
- Current Phase 6C.1 release acceptance still lacks a successful multi-line selection and a fresh release-mode draw/export plus mode-transition check. Earlier Phase 6C.1 report results are scoped to their own run.

## Recommendation

Review this as a first visual-text vertical slice only. Keep images, full object manipulation, watermarks, numbering, and native text markup unavailable until each has a complete tested workflow. Do not merge to `main` or begin Phase 6E.
