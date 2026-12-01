# Phase 4 release readiness

Date: 2026-12-01
Branch under review: `release/phase-4-stable` (based on `54dd606`)
Experiment branch: `experiment/qpdf-android-poc` (`b35e6b8`, preserved)

## Recommendation

**HOLD Phase 4 release.** This integration branch has passed the requested automated validation and Android debug install/launch. The Phase 4 acceptance gate is still not met: the Insert Pages UI failed, organizer drag reorder did not produce a verifiable page order change, active batch cancellation was not demonstrated, and the prescribed compression corpus/preset matrix and quality checks remain incomplete.

qpdf integration is **deferred**. This branch contains no qpdf plugin, native libraries, build configuration, dependency, or Repair PDF tool. The separate experiment remains preserved on its branch.

## Validated production changes transferred

- Batch PDF compression using the existing offline Rust engine: multi-file picker, shared preset, sequential processing, progress, partial success, retry/resume, per-output history, and successful-output export.
- Exclusive, collision-safe output file reservation; same-process output directory name isolation.
- Automated tests for batch execution/cancellation/retry and overlapping output creation/compression.
- Updated feature, dependency, limitation, testing, benchmark and readiness documentation.

The integration branch was created directly from `origin/main` at `54dd606`. Its diff contains no qpdf POC source/native files, Android qpdf build configuration, qpdf dependency, or generated native artifacts. `pubspec.yaml` and `pubspec.lock` are unchanged.

## Evidence gathered on the experiment build

- Offline ARM64 API 37 emulator, 16 KB page size.
- 10/50/100/200-page mixed text/image/vector documents opened in the organizer. Timed initial list exposure for 50/100/200 pages was 2.31/2.32/2.34 seconds. A 200-page list reached page 200 after 28 swipe gestures; UI automation wall time for the first 24 gestures was 11.66 seconds. These are interaction timings, not frame-rate measurements.
- 100-page organizer output: 2.87 seconds to result screen, 100 pages, 100.4 KB. 200-page output: 2.52 seconds, 200 pages, 145.6 KB. PDFium displayed text and image/vector content. Full page-order and visual-quality comparison was not completed.
- Split of a 10-page input into two 5-page outputs showed completion confirmation and two history entries.
- Standalone Rotate PDF produced a 10-page preview with page one rotated 90 degrees; text, image and vector content rendered.
- Visual organizer duplicate changed 10 pages to 11; undo and redo reversed/restored that count. Drag reorder did not yield a verifiable order change.
- Insert Pages with the 10-page base and 50-page second source failed with the generic “Could not create the PDF” message.
- Eight same-content 200-page PDFs (182.2 KB each) were compressed with the Recommended preset. Each output was 105.9 KB. Seven displayed durations were 755–1,197 ms; one displayed 524,477 ms. The outlier is retained as observed and requires reproduction. The screen-level cancellation tap came after work had progressed; all eight completed, so active cancellation is not accepted.
- Process PSS samples ranged from 433,815 to 457,307 KB; native heap PSS samples ranged from 47,272 to 54,152 KB. These are isolated `dumpsys meminfo` samples, not peak memory.

## Integration-branch validation (2026-12-01)

- `flutter pub get`: passed, no dependency changes.
- `dart format --output=none --set-exit-if-changed .`: passed, 55 Dart files unchanged.
- `flutter analyze`: passed with no issues.
- `flutter test --concurrency=1`: all 32 passed.
- `flutter test`: all 32 passed in three consecutive runs.
- `flutter build apk --debug`: passed; debug APK installed and launched on the offline emulator.
- `flutter build apk --release --split-per-abi`: passed.

Exact whole-app APK sizes: debug 302,028,825 B; ARMv7 45,597,210 B; ARM64 54,315,152 B; x86_64 59,901,995 B.

Detailed records: `MANUAL_ACCEPTANCE_REPORT.md`, `PDF_ORGANIZER_STRESS_TESTS.md`, `COMPRESSION_BENCHMARKS.md`, and `CONCURRENCY_AND_RESOURCE_MANAGEMENT.md`.

## Blocking acceptance items

1. Diagnose and pass the Insert Pages UI workflow.
2. Demonstrate reorder in the organizer and verify output order, dimensions, readability and undo/redo.
3. Exercise active batch cancellation and a valid retry case; verify resource cleanup and outputs.
4. Complete repeatable benchmarks across text-heavy, vector-heavy, image-heavy, scanned, mixed, already-compressed, and forms/annotations PDFs at the requested 1/10/25/50/100 MB tiers and applicable presets. Record exact bytes, time, memory, integrity, text, dimensions and visual quality.
5. Complete the remaining manual checks and perform final regression/build validation on this branch.

Phase 5 has not started. Phase 4 must remain open until these blockers are resolved and approved.
