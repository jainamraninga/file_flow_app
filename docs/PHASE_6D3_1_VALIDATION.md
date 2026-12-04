# Phase 6D.3.1 — Image Editor Stabilization

## Result

**REVISE.** One visible handle resize was reproduced successfully in the available offline emulator session, and a focused regression test now covers single-action resize undo/redo and page bounds. Full acceptance remains unverified because the installed emulator package is version code 8014 while this task identifies build 6014, and the remaining visual checks below were not completed.

## Reproduced behavior and changes

- The image handle is a 20×20 opaque `GestureDetector`, positioned 2 logical pixels inside the selected image's lower-right corner. The handle starts one `beginImageEdit()` snapshot; pointer updates call `updateImage(..., recordUndo: false)`, so one gesture is intended to be one history action.
- On the connected API 37 ARM64 emulator with airplane mode enabled, I placed the current local PNG and dragged from approximately raw screen coordinate `(620, 1478)` to `(720, 1580)`. The image visibly grew from about 187 to 247 displayed pixels wide; its height grew proportionally, and the new rectangle stayed inside the PDF page. This is a single successful gesture observation, not proof of reliable behavior at multiple zoom levels.
- The installed package reports `versionCode=8014`. It is not identified as requested build 6014. No resize claim is attributed to build 6014.
- After that reproduction, the final package for this stabilization work was built with Flutter build number `8015`, installed successfully, and reports Android `versionCode=10015`. The attempted editor relaunch on this package stopped at the app's Files/Tools navigation, so no successful resize gesture was recorded against final version code 10015.
- Added `image resize is one bounded aspect-locked undoable action`: it checks restore/redo dimensions, aspect ratio, retained prior history, and rejection of geometry beyond the page edge.
- No additional resizing control was added because the handle produced a visible size change during this reproduction. The new control is not considered necessary based on this one successful gesture; further device acceptance is still required.

## Validation matrix

| Check | Status | Evidence / limitation |
| --- | --- | --- |
| Handle pointer produces visible image resize | PASS (prior build only) | One gesture observed on installed version code 8014; neither requested 6014 nor final 10015 was verified for this gesture. |
| Correct image selected | PASS (prior build only) | Selected outline and image property panel identified the placed image before the drag on 8014. |
| Aspect ratio and page bounds | PASS (prior build only) | Visual result remained proportionate and inside the page on 8014; automated model regression checks ratio and rejects out-of-page geometry. |
| Undo restores size and redo reapplies it on Android | NOT TESTED | Covered by new model test, not device interaction. |
| Exported Stamp dimensions match the resized preview | NOT TESTED | No post-resize export comparison was made in this stabilization run. |
| Transparent PNG over PDF content (preview, overlay, PDFium output) | NOT TESTED | No controlled alpha fixture was rendered in this run. |
| Opacity slider independent of original alpha | NOT TESTED | No controlled alpha fixture was used. |
| JPEG EXIF orientations, including mirrored cases | NOT TESTED | Import normalization code exists; no orientation fixtures were run. |
| Page rotations 0/90/180/270 with mixed dimensions | NOT TESTED | No rotated fixture was created and compared visually. |
| Zoom/pan/page switching and geometry alignment | NOT TESTED | Not repeated in this run. |
| Malformed/oversized rejection through Android picker | NOT TESTED | Existing import limits remain 12 MiB/file, 8 MP/image, 48 MiB file bytes/session and estimated 64 MiB decoded/session. Device picker rejection was not exercised. |
| 5–10-image stress run and output size/time | NOT TESTED | No stress corpus imported or exported. |
| Sampled Android process memory | NOT TESTED | No memory sample collected. |
| Temporary assets through undo/delete/export/session close | PASS (automated coverage) | Existing tests cover asset availability for export and failed-output cleanup; no device lifecycle trace was collected. |
| Networking disabled | PASS | Emulator reports airplane mode enabled (`settings get global airplane_mode_on` = `1`). |
| Exact requested build 6014 identified and accepted | FAIL | Previously installed app reported version code 8014. Final stabilization APK reports version code 10015. Neither was version code 6014. |

## Automated validation

The added test covers shared-session resize history and normalized page bounds. `flutter pub get` completed with no dependency changes; `dart format --output=none --set-exit-if-changed .` passed with zero files changed; `flutter analyze` reported no issues; and both parallel and serial `flutter test` passed, 78/78. Debug and split release APK builds succeeded using `--build-number=8015`.

| Artifact | Bytes |
| --- | ---: |
| Debug universal APK | 276,640,425 |
| Release ARMv7 APK | 46,007,918 |
| Release ARM64 APK | 54,709,476 |
| Release x86_64 APK | 60,230,783 |

## Image engine findings

The implementation continues to use `pdf_manipulator` 6.0.0 `addImageStamp`, with no new engine or dependency. Inserted images remain visual Stamp annotations. JPEG EXIF normalization re-encodes non-default orientations at quality 95; quality and orientation appearance were not inspected in this run. This report makes no assertion about transparent rendering or rotation alignment without a rendered fixture comparison.

## Remaining limitations

- No build-6014-specific acceptance evidence is available under the current emulator package identity. The final build 10015 was installed, but the targeted editor gesture did not complete after installation.
- Android undo/redo after resize, resized output bounds, alpha rendering, EXIF orientation, rotated-page alignment, zoom/pan, picker rejection, stress behavior, and process memory remain unverified.
- Arbitrary image rotation remains unsupported.
