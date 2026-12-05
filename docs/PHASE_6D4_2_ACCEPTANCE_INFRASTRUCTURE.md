# Phase 6D.4.2 — Reproducible Android Acceptance Infrastructure

## Decision

**ACCEPT the bounded infrastructure milestone.** The deterministic host and Android integration checks pass, and the separate production ARM64 release smoke completed its required PDF/image-picker, image edit, text watermark, export, PDFium reopen, and History path offline. Recommend proceeding to image-watermark implementation as a separately approved next milestone. No image-watermark feature is implemented here.

This report separates test evidence by environment. Screenshots are in [`docs/screenshots/phase6d4_2`](screenshots/phase6d4_2/).

## Acceptance status

| Requirement | Status | Evidence / limits |
|---|---|---|
| Emulator and ADB availability | PASS | ARM64 emulator `emulator-5554`; ADB was usable when invoked with the required local device permission. |
| Test fixture corpus and hash manifest | PASS | On-demand synthetic corpus; generator tests cover types, dimensions, EXIF, malformed and oversized inputs. No large binaries are committed. |
| Flutter integration-test setup | PASS | Uses the Flutter SDK `integration_test` package as a dev dependency and a private test controller injected only by the test route. |
| PNG/JPEG deterministic import and object edits | PASS | Android integration checks PNG and JPEG, selection, movement, aspect-locked resize, boundary clamp, opacity, deletion, undo/redo, and drawing. |
| Output structure and text watermark | PASS | Integration checks Stamp and Watermark annotations, counts/rectangles, page dimensions and rotations, text extraction, page ranges, output reopen, and pixel regions. |
| Source preservation and History behavior | PASS | Integration asserts unchanged source SHA-256 and exactly one History record for a successful export. Production smoke verified unchanged source SHA-256 and one row per successful export. |
| Production release app launch and actual file picker | PASS | Final installed ARM64 release app opened a local 20-page PDF and a semi-transparent PNG through Android's system pickers. |
| Production release image resize/opacity | PASS | Device screen showed aspect lock ratio 1.50 and 50% opacity after the resize gesture; exported output reopened in PDFium. This was one semi-transparent test PNG, not a broad photo corpus. |
| Production release text watermark/export/PDFium | PASS | Center-position current-page text watermark previewed, applied, exported to a new PDF, and reopened in the app's PDFium viewer. The PDFium render visibly contains the watermark. |
| Production release History and save | PASS | Android SAF save completed. History shows two distinct successful Edit PDF records, one for each export in this smoke. |
| Watermark font size/color/opacity/angle/preset matrix on release | NOT TESTED | The release smoke used the default Helvetica, size, color, opacity, angle, and center preset. Automated tests cover preset bounds and fit; the entire control matrix was not exercised in the release app. |
| Watermark custom page ranges and rotated/mixed-size pages on release | NOT TESTED | Automated tests cover range validation/current-page scope and mixed page sizes. The production release watermark was applied only to current page 1 of a portrait 20-page fixture. |
| Transparent/semitransparent image output | PASS | Android integration pixel checks passed for fully transparent and semitransparent PNG regions. The real-picker production smoke used a semitransparent PNG and reopened its export. |
| EXIF orientations 1–8 | PASS (automated) | Fixture/unit and Android integration checks cover normalization/orientation dimensions; release APK picker acceptance for all orientations is not claimed. |
| Rotated PDF page placement | PASS (Android integration) | Asymmetric image rendered on a 90° rotated page; output pixel-difference bounds matched the transformed annotation rectangle. Not repeated in the release smoke. |
| Failure/cancellation and temporary asset cleanup | NOT TESTED (release) | Automated error/cleanup behavior is limited to tested cases; a production release cancellation run was not performed. |
| Production release share sheet | NOT TESTED | Save/export was verified; the share sheet was not opened in this final run. |
| Release image rotation | DEFERRED | Arbitrary image-object rotation is outside this milestone and remains unavailable. |
| Physical-device coverage | NOT TESTED | Only the ARM64 emulator was used. |

## Acceptance blocker investigation

The Android SDK and emulator were present; the recurring interruption was in the acceptance path rather than a reproduced production crash. Confirmed contributors were:

- ADB's local daemon socket could not start from an unprivileged shell (`could not install *smartsocket* listener: Operation not permitted`). Running the same device commands with the approved device access restored ADB connectivity. This is a host permission boundary, not an app defect.
- Raw coordinate-driven interaction was fragile for selecting PDF pages and manipulating image objects. The integration test now drives stable test controller methods and asserts session/widget geometry instead of relying on those gestures. Real system picker coverage remains a separate production build check.
- Earlier builds used different version codes, so “the app is installed” alone did not establish which APK was being tested. The new identity script checks APK manifest, hash, size, ABI, build number, installed version, and launch.
- Generated fixtures and exact hash records were previously not available as a repeatable local corpus. The new generator produces fixtures on demand and avoids checking bulky binary samples into source control.
- Long acceptance lists had no bounded automated starting point. The new integration target groups the export invariants into repeatable scenarios. Broader device/document coverage remains explicitly out of scope here.

During this run, the Android DocumentsUI picker initially presented confusing folder/index state; selecting fixtures from the visible Downloads locations worked. ADB was briefly unavailable when a command was run without the necessary local permission, then recovered through the authorized path. These observations are documented as environment/automation constraints, not product failures.

## Fixture corpus

`test/support/phase6d4_2_fixture_factory.dart` creates synthetic local fixtures with a JSON manifest recording dimensions, byte lengths, orientation metadata, and SHA-256. It includes A4, mixed portrait/landscape and 0/90/180/270 rotation PDFs; labeled coordinate markers; 20-page PDF; form/annotation and password-protected PDF; malformed PDF; opaque/transparent/semitransparent PNGs; normal JPEG and EXIF 1–8 JPEGs; an asymmetric TOP/LEFT/RIGHT image; malformed image; and an opt-in oversized image. Large fixture bytes are generated only when requested.

Recreate the corpus:

```bash
dart run tool/generate_phase6d4_2_fixtures.dart --output /tmp/fileflow-fixtures
dart run tool/generate_phase6d4_2_fixtures.dart --output /tmp/fileflow-fixtures-large --include-oversized
```

The generated corpus is synthetic and contains no personal photographs or scanned documents.

## Test architecture and evidence

- **Host tests:** five new fixture-factory checks validate the manifest, rotations/page dimensions, forms/password fixture, PNG alpha/EXIF normalization, malformed-image errors, and oversized-image rejection.
- **Text watermark tests:** two additional unit cases validate placement bounds across presets and current-page-only scope; existing coverage includes custom ranges and invalid-range behavior.
- **Android integration:** two scenarios passed on `emulator-5554`. The primary scenario covers a 20-page mixed document, local PNG/JPEG import, editing operations, mixed content export, PDFium reopen, searchable text, unchanged input hash, one History record, annotation structure, transparent regions, and independent timing. The rotated-page scenario checks rendered alignment of an asymmetric image on a rotated PDF page.
- **Release APK smoke:** run separately from integration. The production APK opened the local PDF and PNG using the system picker, changed image opacity and dimensions with aspect ratio locked, previewed/applied a text watermark, exported a new PDF, reopened the saved PDF in PDFium, and showed History entries. Airplane mode was on (`airplane_mode_on=1`; Wi-Fi setting `0`) during this run.

## Final validation command results

- `flutter pub get` — passed.
- `dart format --output=none --set-exit-if-changed .` — passed; 76 files, no changes.
- `flutter analyze` — passed; no issues.
- `flutter test` — passed, **91 tests**.
- `flutter test --concurrency=1` — passed, **91 tests**.
- `flutter test integration_test/phase6d4_2_editor_acceptance_test.dart -d emulator-5554 --reporter expanded` — passed, **2 Android scenarios** on final rerun. The runner first encountered Android's expected version downgrade guard against the installed 10017 release, uninstalled the old app as part of its recovery, then installed the test APK and passed both cases.
- `flutter build apk --debug` — passed.
- `flutter build apk --release --split-per-abi --build-number=8017` — passed for ARMv7, ARM64, and x86_64.
- `tool/verify_android_acceptance_build.sh ...` — passed against the clean committed source and installed/launched the matching ARM64 APK.

The integration-only `PdfAnnotationEditorTestController` is marked for testing and is supplied only by the integration test router. Production navigation constructs the editor without it; no test controls are exposed in the production UI. The test source is still compiled in Flutter builds, so this is a route-level exposure boundary rather than conditional removal of test code at compile time.

## Measurements

- 20-page integration export: input **13,394 B**, output **21,950 B**, independently measured **790 ms**, app-reported **169 ms** on the final repeated run. These are single-run fixture measurements, not a general throughput claim.
- Android memory sampler recorded **8 periodic PSS samples**, ranging from **107,140 KiB** to **465,472 KiB** during the integration operation. This is sampled process memory, **not peak memory**; periodic sampling may miss short-lived allocations.
- Final build sizes: debug **280,330,085 B**, ARMv7 release **46,057,190 B**, ARM64 release **54,709,596 B**, and x86_64 release **60,296,443 B**. The ARM64 APK SHA-256 is `b189035b8b8851f7394273b7a1e740303a27ec0c12462df752b855e3b3eb9c14`.
- The production editor reported a 20-page image export at **0.1 s** in the result screen and text-watermark export at **0.3 s**. These app-reported values are UI telemetry, not independent stopwatch timings.
- The release smoke input SHA-256 was `365812887cb75acd1a6059245660d5fb7458fd48ab6e703fa0e71d81482eb5a5`; it matched before and after both exports. Image-stamp output SHA-256: `b0d82a6a903f4750443f22ae1fd69c77bc23db1300b45c28521079d41897dd70`. Watermark output SHA-256: `d2bedd39463f33179244698569991192bc5a642752117bdf51cdd82de708fafa`.

## Defects fixed during this milestone

- Invalid PNG decoder exceptions now surface as the editor's friendly image-format error rather than leaking an image-library exception.
- The text-watermark dialog now waits until its route's reverse transition completes before disposing the text controllers. This resolved a controller lifecycle race observed in the Android integration flow.
- The selected-object toolbar now wraps instead of overflowing at the tested emulator viewport.

## Reproduction

```bash
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter test --concurrency=1
flutter test integration_test/phase6d4_2_editor_acceptance_test.dart -d emulator-5554 --reporter expanded
flutter build apk --debug
flutter build apk --release --split-per-abi --build-number=8017
tool/verify_android_acceptance_build.sh \
  --apk build/app/outputs/flutter-apk/app-arm64-v8a-release.apk \
  --flutter-build-number 8017 --emulator emulator-5554 \
  --output docs/ANDROID_RELEASE_ACCEPTANCE_IDENTITY.json
```

See [`EDITOR_ANDROID_ACCEPTANCE_GUIDE.md`](EDITOR_ANDROID_ACCEPTANCE_GUIDE.md) for picker and memory-sampling steps. Run the identity script only after committing the app source so its Git status and revision bind to the tested APK.

## Remaining limits

This milestone does not implement image watermarks, signatures, page numbering, arbitrary image rotation, OCR, or native PDF highlight annotations. The release smoke used controlled synthetic fixtures and one emulator. It does not establish broad image-quality behavior, physical-device compatibility, Android version coverage, release EXIF JPEG picker behavior, mid-operation cancellation, or native peak memory. Watermarks remain removable PDF annotations, not flattened or tamper-proof marks. Existing source documents remain unchanged; exports are new files.

## Revision and next step

Branch: `feature/phase-6a-pdf-editor`.

App-source commit: `ddaed0b847de698e6b48b0fd31d8806e8481478a`. The exact clean-worktree release identity is in [`ANDROID_RELEASE_ACCEPTANCE_IDENTITY.json`](ANDROID_RELEASE_ACCEPTANCE_IDENTITY.json): Flutter build **8017**, Android version code **10017**, version name **1.0.0**, ARM64, emulator `emulator-5554`, Android **17 / API 37**, airplane mode on, Wi-Fi and mobile data off, installed and launched successfully. A docs/evidence commit follows. `main` is unchanged. This milestone stops here and awaits approval before the next feature milestone.
