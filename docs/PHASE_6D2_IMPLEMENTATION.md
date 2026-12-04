# Phase 6D.2 — Text styling and object manipulation

**Branch:** `feature/phase-6a-pdf-editor`  
**Starting commit:** `a72583bf0d94489549a85034f5d6203c3cc0316a`  
**Functional acceptance build:** ARM64 release, Android API 37 emulator, version code 4010  
**Final packaged build:** ARM64 release, Android API 37 emulator, version code 4012  
**Status:** bounded Phase 6D.2 workflow implemented; rotated-page visual alignment and several language/layout cases remain unverified.

## Implemented functionality

Pending text is an immutable `PdfTextObject` with a stable ID, page number, normalized position and dimensions, text, font size, color, opacity, weight, style, alignment, and rotation metadata. The existing session stores strokes and text in one bounded undo/redo history. Text edits resolve by stable ID. Select Object mode displays a selection outline and resize grip, and supports text edit, delete, drag and resize. One completed drag or resize records one history snapshot; pointer-move events do not create individual history entries. Selection can be cleared by tapping the selected object-mode control again or switching tools.

The Add Text and Edit Text dialog supports multiline input up to 500 characters, font size 8–72 PDF points, preset colors and a custom HSV color picker, bold, italic, left/center/right alignment, opacity 10–100%, and a live style preview. The existing locally available Flutter/platform fonts are used; no font package or dependency was added.

Text geometry stays normalized to the unrotated PDF page coordinate system and is clamped to page bounds during placement, movement and resize. Pan and zoom gestures are available in Pan and Zoom mode and the existing zoom controls; Select Object mode captures gestures for its pending objects.

## Export and rotation strategy

The existing image-stamp writer cannot append arbitrary text as native PDF text. FileFlow renders each pending text object with Flutter into a bounded transparent image and writes it through the existing `addImageStamp` path. It remains a visual Stamp appearance, not searchable, selectable, or editable text, not vector page content, and not a native FreeText annotation. Whole PDF pages are not rasterized. Export creates a new file and retains the existing validation for source preservation, page count, dimensions/rotation, extracted text, annotations/forms, signature-field count, and Stamp count.

Arbitrary rotation of a text object is deferred. The current image-stamp API provides no verified appearance transform. Rotating the PNG alone would require matching expanded stamp bounds and page-rotation-aware preview geometry. The exporter rejects nonzero object rotation. Automated structural tests passed for page rotations 0, 90, 180 and 270 degrees and confirm page rotation survives stamping; Android pixel-level preview-to-export alignment on rotated pages was not established. Text placement on rotated pages should remain described as unverified until visually checked on device.

## Automated validation

The focused annotation suite covers styled-object metadata, stable identity, page-scoped/topmost hit testing, bounded movement and resize, invalid edit rejection, text edits/deletion, mixed stroke/text undo and redo, styled Stamp output, source-byte/text preservation, and structural Stamp export for all four page rotations.

Final automated results after the gesture and resize fixes:

- `flutter pub get`: passed; no dependency or lockfile changes.
- `dart format --output=none --set-exit-if-changed .`: passed.
- `flutter analyze`: passed with no issues.
- `flutter test`: all 70 tests passed.
- `flutter test --concurrency=1`: all 70 tests passed.
- `flutter build apk --debug`: passed.
- `flutter build apk --release --split-per-abi --build-number=4012`: passed for ARMv7, ARM64, and x86_64. Version 4012 was installed successfully; the end-to-end object interactions were exercised on version 4010 immediately before cleanup of unused gesture state and a small Select Object deselection toggle fix. Those final changes passed analysis/tests and were packaged/installed but were not repeated through the full 18-step interaction sequence.

Final whole-application artifact sizes:

| APK | Bytes |
| --- | ---: |
| Debug | 317,681,961 |
| ARM64 release | 54,578,336 |
| ARMv7 release | 45,975,082 |
| x86_64 release | 60,165,179 |

These are full APK sizes, not incremental Phase 6D.2 size deltas.

## Offline Android release acceptance

Device: ARM64 API 37 emulator. Android airplane mode remained enabled (`airplane_mode_on=1`). The source was `/sdcard/Download/phase6c1-text.pdf`; its SHA-256 before and after the run was `090142bcf846b1592a87d67e0646fc97c5b0566af70c962fcf27c800094dd4d0`.

Observed on the final release build:

- Freehand stroke was drawn and exported with pending text; selection-to-drawing mode transition was exercised. The one bounded multi-line source-text selection attempt did not establish a successful multi-line range.
- Encrypted PDF was rejected with the password-protected explanation. Malformed PDF was rejected with the damaged/malformed explanation. Choosing the valid PDF afterward recovered the editor.
- Text was created with a preset blue color, bold/italic and alignment styling; font size and opacity controls were manipulated. The preview displayed the selected blue italic appearance. A style edit dialog was also used to replace the object's text with “Edited text”. The custom HSV picker was not separately exercised.
- Select Object outlined the pending object. A drag moved it; the resize handle changed its rectangle; two undos restored the prior size and position; two redos reinstated them. Deleting the object reduced the pending count and Undo restored it. A freehand stroke and text object were present together before export.
- Save as new PDF created `phase6c1-text annotated (2).pdf`, reported 2 pages, 8.1 KB, and 0.1 seconds. PDFium reopened the result and visibly rendered the preserved source text, edited visual Stamp, and freehand mark.
- Android's system Save picker wrote the PDF to Downloads and reported success. Android's share sheet opened and listed available targets. History showed the new `phase6c1-text annotated (2).pdf` record once. The exact before/after total history-count delta was not recorded.
- The source SHA-256 remained unchanged after export and SAF save.

The 0.1-second duration is one small-document UI reading, not a performance benchmark. Process memory was not sampled.

## Font, language, and layout limitations

No Hindi, Gujarati, emoji, or broad Unicode shaping/legibility checks were performed. The renderer uses local Flutter/platform fallback fonts; successful export alone is not evidence of correct glyph coverage or shaping. The 500-character cap remains. Multi-line source selection was not successfully verified. Multi-line added text and near-page-boundary clipping have automated/model coverage only, not manual visual acceptance. Long text can clip if its selected rectangle is too small; users should resize the object before export.

## Not tested in this run

- Pixel-level preview/export alignment on source pages rotated 90, 180, or 270 degrees; rotated-page structural behavior has automated coverage only.
- Text insertion on a rotated page or a mixed-page-size Android fixture.
- Custom HSV color selection, multiline added text, Hindi/Gujarati/Unicode shaping, and long-text edge clipping on device.
- Zooming and panning while a pending object remains visible, beyond observing the editor's zoom controls and page view.
- Android history total-count delta before/after export, process memory, and failed/cancelled native-operation cleanup on device.
- Android save/share success on multiple storage providers or share targets; the picker and share sheet were opened, but no external target was selected.
- Digital-signature validity preservation; rewriting PDFs can invalidate signatures.

## Recommendation

Review Phase 6D.2 as a bounded visual text editing increment. Selection, styling, movement, resize, undo/redo, deletion, export, PDFium preview, SAF save, sharing entry point, history entry, and source immutability worked in the observed ARM64 offline release run. Keep arbitrary text-object rotation and rotated-page visual alignment explicitly deferred until verified, and do not describe visual Stamp text as searchable, selectable, or post-export editable. Do not merge to `main` or begin Phase 6D.3 without approval.
