# Phase 4 release readiness

Date: 2026-12-02
Branch under review: `release/phase-4-stable` (based on `54dd606`)
Experiment branch: `experiment/qpdf-android-poc` (`b35e6b8`, preserved)

## Recommendation

**HOLD Phase 4 release.** Targeted Phase 4F work fixed and verified Insert Pages for image-bearing files, and an Android drag reorder now produces the expected exported page sequence with undo/redo. The full automated regression and APK builds pass. Active batch cancellation was still not demonstrated, and the requested representative compression corpus, repeated timings, memory sampling, and image-quality checks remain incomplete.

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
- Insert Pages with a 10-page base and 50-page second source now succeeds after retaining borrowed secondary `FileSource` readers until native rewrite completion. The 60-page output took 2.8 seconds (139,898 B), reopened in PDFium, and matched source text and dimensions page-by-page. An automated 50-page image/text/vector appendix regression passes.
- Organizer drag handle is now an explicit `ReorderableDragStartListener`. On-device first-to-seventh reorder changed the exported order: output page 1 contained original page 2 and output page 7 contained original page 1. Undo and redo restored/reapplied the dimensions and position.
- On the offline ARM64 release app, one eight-file synthetic batch finished 8/8 in 5.61 s; all eight 182.2 KB inputs produced 105.9 KB outputs. Two 32.61 MB image-heavy runs each took about 1.1 s and showed no size reduction. These are limited observations, not the requested corpus matrix or three-run quality/memory benchmark. Cancellation was not verified before completion.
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

Exact whole-app APK sizes before Phase 4F: debug 302,028,825 B; ARMv7 45,597,210 B; ARM64 54,315,152 B; x86_64 59,901,995 B.

## Phase 4F validation (2026-12-02)

- `flutter pub get`: passed; no dependency changes.
- `dart format --output=none --set-exit-if-changed .`: passed; 55 Dart files unchanged.
- `flutter analyze`: passed with no issues.
- `flutter test --concurrency=1`: all 37 tests passed.
- Default parallel `flutter test`: all 37 tests passed in three consecutive runs.
- Debug APK and split ARMv7/ARM64/x86_64 release APKs built successfully. The ARM64 release APK installed and launched on the offline Android 16 KB emulator.
- Final whole-app APK sizes: debug 302,033,832 B; ARMv7 45,613,594 B; ARM64 54,315,152 B; x86_64 59,901,995 B.

Detailed records: `MANUAL_ACCEPTANCE_REPORT.md`, `PDF_ORGANIZER_STRESS_TESTS.md`, `COMPRESSION_BENCHMARKS.md`, and `CONCURRENCY_AND_RESOURCE_MANAGEMENT.md`.

## Blocking acceptance items

1. Exercise active batch cancellation on Android and verify output cleanup, history and app responsiveness; complete a valid retry case.
2. Complete repeatable benchmarks across text-heavy, vector-heavy, image-heavy, scanned, mixed, already-compressed, and forms/annotations PDFs at the requested 1/10/25/50/100 MB tiers and applicable presets. Record exact bytes, time, memory, integrity, text, dimensions and visual quality.
3. Verify the remaining required drag patterns, including last-to-first, middle moves and a 200-page Android reorder/output.

Phase 5 has not started. Phase 4 must remain open until these blockers are resolved and approved.

## Phase 4G acceptance update (2026-12-02)

Added deterministic batch-runner cancellation/retry tests and service cancellation checks at native-stage registration and output-validation completion. Cancellation now checks the token after output analysis so an unaccepted result is cleaned up. The full runner tests preserve completed entries, leave pending work unstarted, and target retries to failed entries. An offline Android debug run cancelled a 34,195,262-byte image-heavy item around its native-compression stage, kept two existing outputs, did not publish the cancelled output, did not start pending work, and left the selected source unchanged. This does not establish mid-call native interruption. Android valid-failure retry remains unverified.

The 200-page organizer fixture opened and scrolled; a point-in-time process sample was PSS 363,760 KB / RSS 410,528 KB. The last-to-first drag produced a reordered 200-page PDF, but placed original page 200 at page 186, so it failed the requested target. Repeated middle moves and multi-move undo/redo remain pending.

A development-only JSON benchmark harness is added, but the requested representative fixture matrix was unavailable and the harness was not run against it. PDFium visual comparisons, forms/annotations preservation, preset coverage, repeated runs, and matrix memory measurements remain unverified. The old 524,477 ms record remains historical: **Unreproduced historical timing anomaly; root cause unknown.**

**Final recommendation: RELEASE ON HOLD.** The deterministic tests and single Android cancellation run improve evidence, but valid retry on-device, remaining organizer gestures, representative repeated compression/quality benchmarks, and release APK offline installation/use are not accepted. Phase 5 has not started; `main` and the qpdf experiment are unchanged.

### Final Phase 4G regression/build results

- `flutter pub get`: passed; dependency files unchanged.
- `dart format --output=none --set-exit-if-changed .`: passed after formatting the new generator; 57 Dart files checked, no changes.
- `flutter analyze`: passed with no issues.
- `flutter test`: passed 45 tests; `flutter test --concurrency=1`: passed 45 tests; three additional consecutive default parallel runs each passed 45 tests.
- Debug APK build passed. Split release build passed for ARMv7, ARM64, and x86_64. Exact sizes: debug 276,519,293 B; ARMv7 45,613,590 B; ARM64 54,315,152 B; x86_64 59,901,991 B.
- ARM64 release APK installed and launched offline on the 16 KB emulator. It completed one local 10-page batch compression (8.9 KB to 5.4 KB as shown, 89 ms UI duration). This is a smoke check only.

The recommendation remains **RELEASE ON HOLD**, because release smoke does not close Android valid retry or organizer interaction gaps, and no representative benchmark corpus/visual quality matrix was run. Exact release limitations are enumerated above and in the manual acceptance report.
