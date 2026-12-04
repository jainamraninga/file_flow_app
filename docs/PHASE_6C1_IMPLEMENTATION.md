# Phase 6C.1 — Text selection and editor reliability

**Status: implementation and targeted offline acceptance completed on `feature/phase-6a-pdf-editor`; not merged to `main`.** Native text markup remains deferred. Phase 6D has not started.

## Implemented

- Added a Select Text mode alongside Pen, Eraser, and Pan. It delegates hit testing, long-press word selection, selection handles/ranges, and selected text to the existing `pdfrx` APIs.
- Added a selected-text preview with Copy and Clear actions. Copy uses `PdfTextSelectionDelegate.copyTextSelection`; it does not call the PDF writer or history repository. Switching modes clears selection and prevents selection gestures from becoming drawing strokes; switching away does not discard pending drawing marks.
- Added page text-layer detection through the existing viewer text search session. An image-only page displays: “No selectable text found on this page. This page may contain scanned images.” No OCR is performed.
- Added local PDF preflight for file presence/access, non-empty PDF header, readable page count, and encryption before constructing the viewer. Password/encryption, malformed, unsupported, and access errors map to short user-facing messages. Raw exception text and stack traces are not rendered. Debug logging records the exception type only.
- Failed/rejected documents clear the active input and pending marks, and the export gate requires a valid input and healthy viewer. The existing output path remains a new PDF; no source overwrite was added.
- No new package or PDF engine was added. Native Highlight, Underline, StrikeOut, text notes, and OCR are not implemented. Freehand remains a raster-backed PDF Stamp appearance, not native editable Ink.

## Error-handling strategy

`PdfAnnotationService.validateForEditing` checks local source availability and emptiness, scans the opening bytes for a PDF header, opens document info, verifies there is at least one readable page, and rejects encrypted input. Typed `pdf_manipulator` and filesystem failures are mapped through `PdfEditorError`; unknown failures get a generic unsupported/open error. The pdfrx viewer error callback uses the same mapper and replaces the viewer error UI. Retry is offered only for viewer failures marked retryable. The export path repeats encryption/readability checks before creating its output.

This is an editor preflight, not a general ISO PDF conformance validator. Some malformed PDFs may pass the header check and fail in the PDF engine; those should still receive a generic safe viewer error.

## Automated validation

The focused tests cover typed password/corruption mapping without leaking diagnostic text, failed-document export availability, mode capabilities, clipboard-copy delegation without a writer/history dependency, pending-stroke preservation, and empty/malformed/encrypted preflight rejection.

Executed on 2026-12-04:

- `flutter pub get` — passed; no dependency was added and lockfile remains unchanged.
- `dart format --output=none --set-exit-if-changed .` — passed (68 files, zero changed).
- `flutter analyze` — passed, no issues.
- `flutter test` — passed, 62 tests.
- `flutter test --concurrency=1` — passed, 62 tests.
- `flutter build apk --debug` — passed.
- `flutter build apk --release --split-per-abi` — running; artifact sizes will be recorded after completion.

## Offline Android acceptance

Device: `emulator-5554`, `sdk_gphone16k_arm64` (ARM64, Android API 37 image). Android airplane mode was enabled (`settings get global airplane_mode_on` returned `1`) during these checks.

| Check | Result |
|---|---|
| Open text PDF | Passed: two-page local PDF opened in editor. |
| Select a word | Passed: long-press on “complete” created a selection range, handles, and preview text `complete`. |
| Copy | Passed: editor showed “Text copied”; Android clipboard overlay showed `complete`; `dumpsys clipboard` identified a text/plain clip owned by FileFlow. |
| Clear selection | Passed: the dedicated Clear selection control removed the range and preview. |
| Mode transition and pending marks | Passed: after creating one pending red stroke, switching to Select Text and back to Pen preserved it; toolbar showed one pending mark. |
| Draw and export | Passed: saved as a new 2-page `phase6c1-text annotated.pdf`; result reopened in the existing PDFium preview with the stroke visible. UI reported 4.4 KB and 0.1 s. |
| Source preservation | Host fixture SHA-256 before/after export and hash of the emulator's original Download copy: `090142bcf846b1592a87d67e0646fc97c5b0566af70c962fcf27c800094dd4d0`. The output was a separate file. |
| Scanned/image-only page | Passed in Select Text mode with the exact no-selectable-text message. |
| Password-protected PDF | Passed: editor displayed “Password-protected PDFs are not supported for editing. Choose an unencrypted PDF.” with Choose another PDF and Close actions; no export action was shown. |
| Malformed PDF UI recovery | Passed: selected the 24-byte malformed fixture; editor showed “This PDF is damaged or malformed and cannot be opened.” with Choose another PDF/Close and no export action. Choosing another PDF successfully opened a valid fixture. |
| Multiple words | Passed: dragging a selection handle expanded `complete` to `complete phrase across the page.` and the preview updated. |
| Multi-line selection | Not completed on-device. The tested drag remained on the same line; cross-line selection remains unverified. |
| Rotated-page text selection | Passed: on page 2 with `/Rotate 90`, long-press selected the vertical word “Rotation”; the viewer displayed selection handles and the preview showed `Rotation`. |
| History count after copy / history after export | Not separately measured in this run. Copy delegates directly to pdfrx and has no history repository call; export uses the existing service history path. |
| Original hash read back from emulator storage | Passed: pulled the original Download fixture from the emulator and obtained the same SHA-256 as the host source. |

The test app used a temporary Android build-number override (`--build-number=2002`) for installation over the pre-existing emulator app; the project version files were not changed for that install. Final requested builds use the normal project version.

## APK sizes

Final normal-version build artifacts:

| Artifact | Size |
|---|---:|
| Debug universal APK | 276,601,005 bytes (276.6 MB) |
| ARM64 release APK | 54,446,856 bytes (54.4 MB) |
| ARMv7 release APK | 45,794,450 bytes (45.8 MB) |
| x86_64 release APK | 60,033,699 bytes (60.0 MB) |

Whole-app artifact sizes are not an incremental Phase 6C.1 size delta.

## Remaining limitations and unexecuted checks

- Selection may not work for image-only/scanned content, pages without extractable glyph geometry, or unusual text encodings; no OCR exists.
- Multi-line selection remains unverified manually on this emulator. Multiword same-line selection and a word selection on the 90° rotated page were observed.
- Access-denied SAF providers, truncated PDFs, empty PDFs, and broader malformed PDF forms were not manually exercised. Automated empty/malformed/encrypted preflight tests passed.
- Copy-created history absence was established by code separation and focused unit coverage, but a before/after history screen count was not captured on Android.
- Clear selection was observed through mode transition; its dedicated button was not separately tested.
- Only the available ARM64/API 37 emulator was used. ARMv7/x86_64 builds are packaging checks, not runtime checks.
- No certificate-backed signed document was available for signature behavior verification. Rewriting may invalidate signatures; no preservation guarantee is made.
- Native Highlight, Underline, StrikeOut, and text-box annotation writing remains unsupported by the current writer path. No raster Stamp substitute is offered for text markup.

## Recommendation

Accept this bounded 6C.1 implementation for review on the feature branch. The central selection/copy path, offline clipboard handoff, scanned-page disclosure, encrypted-document error presentation, drawing transition, and new-file PDF export were observed on the ARM64 emulator. Keep native text markup deferred, review the unexecuted selection and history checks before claiming complete acceptance, and wait for approval before Phase 6D or merge to `main`.
