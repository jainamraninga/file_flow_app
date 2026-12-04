# Phase 6D.3 — PDF Image Insertion and Manipulation

## Status

Implemented on `feature/phase-6a-pdf-editor`. This report records automated validation and bounded offline Android observations. It is not a claim that every requested device scenario passed.

## Implementation

- Added immutable `PdfImageObject` session entries with stable IDs, page index, temporary asset path, original dimensions, normalized page geometry, opacity, and aspect ratio.
- Added local PNG/JPEG validation and session-scoped temporary asset storage. Import limits are 12 MiB per file, 8 megapixels per image, 48 MiB total imported asset bytes per session, and an estimated 64 MiB decoded-pixel budget. Invalid and oversized inputs are rejected before full-resolution decode where image headers provide dimensions.
- Added image preview, page placement, selection, movement, aspect-locked resize, opacity, deletion, undo, and redo. Session history stores image metadata and paths, not duplicate image buffers. Closing/discarding the session removes its temporary directory.
- Existing `pdf_manipulator` 6.0.0 `addImageStamp` writes inserted images as visual PDF Stamp annotations. No new dependency or PDF engine was added. Existing document content is not rasterized. Source files remain unchanged.
- Export checks image bounds and assets, uses the existing writer, validates expected stamp count and existing document invariants, and removes failed outputs. The saved file can be reopened by the existing PDFium preview and enters the existing export/history flow.

## Image behavior and limitations

- PNG and JPEG decoding/format validation are covered by automated tests. PNG bytes are retained so alpha is available to the PDF stamp writer. Automated tests verify the input alpha-bearing PNG bytes are not flattened during import; a transparent-pixel render comparison on-device was not completed.
- Non-default JPEG EXIF orientation is normalized by decoding and re-encoding at quality 95. This is a lossy normalization step. Actual EXIF-rotated JPEG import/render was not verified on the emulator.
- The image-stamp API accepts image bytes, page index, rectangle, and opacity. It operates on existing pages. Session-owned copied files keep data alive through undo/redo and export. Export temporarily reads image bytes for stamping; memory remains bounded by the stated session limits but process peak memory was not measured.
- Arbitrary image rotation is not implemented. Existing page rotation is preserved by the underlying PDF writer, but preview alignment for rotated pages with inserted images was not established in device testing.
- Images are visual stamps, not editable original page image content. Cross-type z-order controls are not exposed; pending image rendering/hit testing has a constrained ordering. Replacement is not implemented.

## Automated validation

The suite has 77 tests; all passed in parallel and serial modes. Added coverage includes image model identity/state, mixed stroke/text/image undo and redo, PNG/JPEG validation, malformed and oversized rejection, alpha-byte retention, image overlap selection, Stamp export count, selectable text/source preservation, and failed-output cleanup. `flutter analyze` reported no issues. Formatting check passed. `flutter pub get` completed without dependency changes. `pubspec.yaml` was unchanged.

Debug and split release APK builds succeeded. Final packaged sizes (build number 6014):

| Artifact | Bytes |
| --- | ---: |
| Debug universal APK | 276,640,413 |
| Release ARMv7 APK | 46,007,918 |
| Release ARM64 APK | 54,709,476 |
| Release x86_64 APK | 60,230,783 |

## Offline Android observations

The ARM64 emulator was offline (airplane mode enabled). The final build 6014 was installed. A bounded targeted flow reopened a local PDF, opened Android Photo Picker, selected a local PNG (1080×2400, 166 KiB), and displayed the preview with the visual Stamp disclosure. A prior build 6013 completed placement, move, opacity adjustment, mixed text/drawing export, PDFium preview reopen, Android document save, share sheet, and History integration. That export was 96.0 KB and took 0.3 seconds in the displayed result. The original source SHA-256 remained `090142bcf846b1592a87d67e0646fc97c5b0566af70c962fcf27c800094dd4d0` before and after.

On build 6013, resize gestures did not produce a visible size change. The handle was subsequently repositioned inside the image bounds to improve hit testing. The final build 6014 was installed and its image picker/preview path was rechecked; a successful resize on 6014 has not been established. Do not treat resizing as accepted based on the earlier gesture attempt.

The History screen showed one new Edit PDF record after the 6013 export; a numeric before/after history count was not recorded. Save and share were observed. Device acceptance did not cover JPEG import, EXIF orientation, transparent-pixel rendering, malformed/oversized files through the picker, multi-image stress, mixed-size/rotated pages, Hindi/Gujarati glyphs, or sampled process memory. These remain unverified, not failed.

## Recommendation

**REVISE.** The implementation and automated/build checks are complete, but image resize acceptance on the final build and device verification of transparency, JPEG orientation, and rotated-page alignment remain outstanding. Keep this branch isolated and resolve/verify those targeted items before treating the image editor as fully accepted. Phase 6D.4 has not started.
