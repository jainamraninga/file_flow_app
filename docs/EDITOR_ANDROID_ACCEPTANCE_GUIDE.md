# Editor Android Acceptance Guide

This guide supports repeatable offline acceptance of editor changes. Run on the feature branch and record the exact Git revision and APK identity; never reuse screenshots or output files from a different build.

## Generate controlled fixtures

```bash
dart run tool/generate_phase6d4_2_fixtures.dart --output /tmp/fileflow-fixtures
dart run tool/generate_phase6d4_2_fixtures.dart --output /tmp/fileflow-fixtures-large --include-oversized
```

The generator writes synthetic, non-sensitive PDFs and images plus `manifest.json` containing each file's byte size, dimensions/orientation where applicable, and SHA-256. The oversized PNG is opt-in because it includes over 12 MiB of trailing data. Recreate fixtures for each run and retain the manifest with the test results.

## Run automated checks

```bash
flutter test test/phase6d4_2_fixture_factory_test.dart --reporter expanded
flutter test integration_test/phase6d4_2_editor_acceptance_test.dart -d emulator-5554 --reporter expanded
```

The integration test launches the real editor screen on Android and injects local fixture paths through `PdfAnnotationEditorTestController`. It invokes the production asset importer, annotation session, export service, history repository and PDFium viewer. Injection bypasses the native picker only in the test route; production routes do not provide the controller. The tests use stable widget keys and session model assertions instead of raw page taps. A separate picker check remains mandatory for release acceptance.

The Android scenario checks PNG/JPEG import, page placement, rendered geometry, aspect-locked resize, boundary clamping, opacity, delete/undo/redo, drawing, a 20-page all-pages text watermark, PDFium preview/export, source hash, one History record, Stamp/Watermark annotations, preserved selectable page text, dimensions and transparent-region output pixels.

## Identify and install a release artifact

Build a split APK and bind the evidence to that exact APK:

```bash
flutter build apk --release --split-per-abi --build-number=8017
tool/verify_android_acceptance_build.sh \
  --apk build/app/outputs/flutter-apk/app-arm64-v8a-release.apk \
  --flutter-build-number 8017 \
  --emulator emulator-5554 \
  --output /tmp/fileflow-release-identity.json
```

The script inspects manifest package/version/ABI, computes SHA-256 and byte size, installs the exact path, checks installed package metadata, launches it, and records emulator model serial, ABI, Android/API, and sampled network toggles. It does not change connectivity. Enable airplane mode and verify Wi-Fi/mobile data are off before performing offline acceptance. Keep the JSON record with the run output.

## Sample Android process memory

Run this alongside a bounded operation:

```bash
tool/sample_android_process_memory.sh \
  --emulator emulator-5554 --package com.jaranis.fileflow \
  --seconds 60 --output /tmp/fileflow-memory.csv
```

The script samples `dumpsys meminfo` TOTAL PSS once per second while the process is present. Samples are not a peak measurement and may miss short-lived allocations. Run the generator/integration test separately from release acceptance; test builds can replace or downgrade the installed release package.

## Real Android system picker check

With the final release APK installed, launch FileFlow, open PDF Editor, tap **Open PDF**, and choose `numbered-20-pages.pdf` from Android's Files picker. Tap **Insert image**, choose `semi-transparent.png`, confirm its preview and use the app's Place action, then resize it with the visible handle and verify the aspect ratio. Repeat with `exif-orientation-6.jpeg`. Apply a text watermark, save a copy, reopen the result in PDFium, check History and launch Share. Verify the generated source fixture's hash before and after. Disconnect the network before opening either picker. Save screenshots from the device and include the APK identity JSON.

If picker navigation, the emulator, or ADB is unavailable, record the exact failure and mark those checks NOT TESTED. Do not promote integration-test evidence to release evidence.
