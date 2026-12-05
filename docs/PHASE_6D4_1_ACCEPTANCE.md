# Phase 6D.4.1 — Watermark Completion and Android Runtime Acceptance

## Decision

**BLOCKED.** Text watermarking passed a bounded offline ARM64 runtime check on the installed release build: it applied to all pages of a 20-page PDF, exported a new PDF, reopened in the in-app PDFium viewer, and appeared on sampled pages. The image-editor acceptance gate did not pass, so image watermarks were not implemented. Phase 6D.4 is not complete. Phase 6D.5 has not started, and `main` is unchanged.

This run began at commit `49777025fa5f48d5f6a74e1c18ac470bb15cf2e1` on `feature/phase-6a-pdf-editor`. No application source or dependency changes were made for this acceptance run; the final commit is the documentation/evidence commit for this report.

## Device and artifact

- Emulator: existing `Medium_Phone`, Google APIs Play Store, 16 KB page-size ARM64 image.
- Runtime: Android API 37, release `17`, ABI `arm64-v8a`; ADB state `device`.
- Network: airplane mode enabled; Wi-Fi and mobile data disabled during the check.
- Installed package: `com.jaranis.fileflow`, Flutter build number `8016`, Android version code `10016`.
- The installed artifact is the split `arm64-v8a` release APK.
- APK sizes from the validated build: debug universal `317,788,568` bytes; release ARMv7 `46,057,090`; ARM64 `54,709,496`; x86_64 `60,296,339`.
- The test PDF was a locally generated 20-page text fixture (12,989 bytes) with selectable fixture text and mixed portrait, landscape, and custom page dimensions. It was copied to the emulator locally; no network was used.

## Text watermark runtime results

The editor opened the local fixture. The text dialog accepted `CONFIDENTIAL`, 12 pt, red, 70% opacity, 30° rotation, and Top right placement. At 36 pt and 18 pt the preview rejected the configuration as not fitting; 12 pt preview succeeded. A custom range `1,20` reported two selected pages. An all-pages configuration reported 20 selected pages.

The all-pages watermark was applied and exported as a new document. The app reported **20 pages, 15.6 KB, 0.1 sec**. These are app-displayed values; no independent stopwatch or memory sampler was run. The result reopened in the in-app PDFium viewer from the completion screen and from History. Watermark appearance is visible in the reopened rendering on pages 1, 2, and 3. History contains one new `Edit PDF` row for the output. Original-document byte hash comparison was not performed in this runtime session.

Evidence screenshots were captured directly from the emulator:

![FileFlow launched on the offline emulator](/Users/jainamraninga/Downloads/converter_mobile_app/docs/screenshots/phase6d4_1/launch.png)

![Text watermark settings](/Users/jainamraninga/Downloads/converter_mobile_app/docs/screenshots/phase6d4_1/text-watermark-settings.png)

![Custom page range preview](/Users/jainamraninga/Downloads/converter_mobile_app/docs/screenshots/phase6d4_1/custom-range-preview.png)

![Export completion: 20 pages, 15.6 KB, 0.1 sec](/Users/jainamraninga/Downloads/converter_mobile_app/docs/screenshots/phase6d4_1/export-complete.png)

![Reopened PDFium view with page 1 and page 2 watermark renderings](/Users/jainamraninga/Downloads/converter_mobile_app/docs/screenshots/phase6d4_1/reopened-page-1-and-2.png)

![Reopened PDFium page 3 watermark rendering](/Users/jainamraninga/Downloads/converter_mobile_app/docs/screenshots/phase6d4_1/reopened-page-3.png)

![History entry for the exported watermark PDF](/Users/jainamraninga/Downloads/converter_mobile_app/docs/screenshots/phase6d4_1/history.png)

## Acceptance matrix

Status meanings: **PASS** means exercised successfully on the installed Android build; **FAIL** means the acceptance condition is not met; **NOT TESTED** means no valid evidence was collected. Host automated tests are identified separately and are not counted as device acceptance.

| Requirement | Status | Evidence / limitation |
| --- | --- | --- |
| Restore emulator and verify ADB | PASS | ARM64 emulator online and booted; ADB identified `emulator-5554`. |
| Install build 8016 / version code 10016 | PASS | Installed package metadata reports version code 10016; app launched. |
| Offline runtime | PASS | Airplane mode enabled, Wi-Fi and mobile data disabled. |
| Enter text, size, color, opacity, angle | PASS (bounded) | Settings entered; 12 pt preview succeeded. 18/36 pt were rejected by fit validation for the selected bounds. |
| All placement presets | NOT TESTED | Top right was previewed; the remaining presets were not individually exercised. |
| Current-page range | PASS (preview only) | Current-page preview was rendered in PDFium. No current-only output was exported in this run. |
| All-pages range | PASS | UI selected 20 pages; 20-page output reopened; watermark visible on pages 1–3. |
| Custom-page range | PASS (selection/preview only) | `1,20` selected two pages; preview checked. No custom-range output was exported and checked page by page. |
| Portrait and landscape pages | NOT TESTED | Fixture included both, but this run did not verify their watermark geometry independently. |
| Pages with `/Rotate` metadata | NOT TESTED | No explicit rotated-page PDF was used in this run. |
| Preview and exported appearance consistency | PASS (sampled) | PDFium preview rendered the chosen configuration; reopened exported output visibly retained its all-pages mark on sampled pages. Not a pixel-diff comparison. |
| Android undo/redo | NOT TESTED | The pending edit was applied/exported; undo and redo were not exercised on-device. Host tests cover session history. |
| Save/new output and PDFium reopen | PASS | New output was created and reopened in the app PDFium viewer. |
| Share | NOT TESTED | Share sheet completion was not reached/verified. |
| History | PASS (entry visible) | One new `Edit PDF` history row identifies the output. |
| Background execution | NOT TESTED | No app-background transition during an export. |
| Cancellation on device | NOT TESTED | Cancellation was not triggered on device; existing host cancellation/cleanup test passes. |
| Partial-output cleanup on device | NOT TESTED | No device cancellation/failure case was generated. Host tests cover cancellation cleanup. |
| 20-page duration and output size | PASS (app-reported only) | UI reported 0.1 sec and 15.6 KB for a 20-page output. No independent timing was collected. |
| 20-page sampled process memory | NOT TESTED | No Android process-memory samples were collected. |
| Source document unchanged | NOT TESTED | Export path produced a new output; input hash was not recorded before and after. |
| External editor can remove annotation | NOT TESTED; limitation disclosed | No external editor was tested. These are PDF `/Watermark` annotations, not permanent or tamper-proof marks; software with annotation editing support can remove or alter them. |

## Image-editor gate and image watermarks

**Gate status: FAIL (not satisfied).** The package was installed, but the image-editor acceptance cases were not exercised against build 8016. Existing code and host tests are not a substitute for the requested Android runtime checks.

| Image-editor requirement | Status | Evidence / limitation |
| --- | --- | --- |
| Aspect-ratio-locked resizing on Android build 8016 | NOT TESTED | Earlier evidence used a different installed build; no final-build gesture was performed. |
| Transparent PNG rendered over PDF content | NOT TESTED | Import/render/export appearance was not visually checked on device. |
| JPEG EXIF orientation | NOT TESTED | No EXIF fixture was opened on device. |
| Rotated-page image alignment | NOT TESTED | No comparison across page rotations was made. |
| Page-boundary enforcement on device | NOT TESTED | Existing model tests check bounds, but the final-build gesture/export behavior was not exercised. |
| Final APK image-editor runtime validation | FAIL | Build 10016 watermark run did not complete the image acceptance workflow. |

Image watermarks remain unavailable and no image-watermark implementation was added. This is intentional because the task requires the image editor gate to pass first. Existing engine limitations include no confirmed image-stamp rotation export path; this remains a blocker for the requested image watermark rotation control.

| Image-watermark requirement | Status | Evidence / limitation |
| --- | --- | --- |
| PNG/JPEG selection and transparent image support | FAIL (unavailable) | Image-watermark feature was not implemented because its gate did not pass. |
| Opacity, scale and rotation controls | FAIL (unavailable) | No image-watermark controls or export path were added. |
| Placement presets and current/all/custom ranges | FAIL (unavailable) | No image-watermark workflow exists. |
| Accurate PDFium preview | FAIL (unavailable) | No image watermark preview exists. |
| Undo/redo, safe export, cancellation and offline processing | FAIL (unavailable) | No image-watermark operation exists; no behavior is claimed. |
| Preserve PDF text/vector content and memory-efficient multi-page handling | NOT TESTED | No image-watermark implementation was available to evaluate. |

## Regression results

No production source or dependencies changed in this run. The source commit `49777025fa5f48d5f6a74e1c18ac470bb15cf2e1` had already passed the following validation:

- Formatting check: pass, 72 files unchanged.
- `flutter analyze`: pass, no issues.
- Focused text-watermark tests: 6/6 pass, including host cancellation cleanup.
- Parallel test suite: 84/84 pass.
- Serial test suite: 84/84 pass.
- Debug APK and ARMv7, ARM64, x86_64 split release builds: pass.
- `flutter pub get`: pass, no dependency changes.

These automated results are build-time evidence, not replacements for the NOT TESTED device cases above. No additional test/build rerun was needed for the documentation-only acceptance update.

## Implementation and safety notes

Text watermarks use the existing `pdf_manipulator` 6.0.0 native `addWatermark` API to write foreground `/Subtype /Watermark` annotations with appearance streams. The bridge exposes Helvetica, text, size, RGB color, opacity, rotation, page selection, and placement. The watermark is an annotation appearance, not ordinary selectable/searchable page text. It can be edited or removed by PDF software that supports watermark annotation editing; do not describe it as permanent, tamper-proof, or signature-preserving. Rewriting a signed PDF may invalidate its signature; no signature preservation claim is made.

The app writes to a new output file. Android export path safety and existing automated validations remain in place, but original-byte hash equality was not independently checked in this runtime session. Host tests validate cancellation cleanup; runtime cancellation, background execution and partial-output cleanup remain unverified.

## Remaining work and recommendation

Before accepting Phase 6D.4, run the image-editor gate on build 10016 (ratio-locked resize, alpha transparency, EXIF orientation, rotated-page alignment, page bounds, export and PDFium comparison). Then implement and validate image watermarks. Also complete text watermark preset coverage, current/custom range exports, undo/redo, share, cancellation/background, rotated-page consistency, memory sampling, and input hash verification.

**Final recommendation: BLOCKED.** Text watermark export has bounded positive runtime evidence, but the required image-editor gate and image watermark requirements are incomplete, with additional text acceptance cases still untested. Do not mark Phase 6D.4 complete. Do not start Phase 6D.5 or merge to `main`.
