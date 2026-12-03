# Phase 4 release readiness

**Current Phase 4 status (2026-12-03): COMPLETE for the approved bounded scope; RELEASE READY.** PR #1 was squash-merged to `main` as `9f085b288d162ce0a9c19940ba6bea4131162fad`. Historical HOLD decisions below are retained as historical findings. Long-document drag is intentionally disabled above 50 pages; exact-position movement remains available. Cancellation is cooperative at document/task boundaries; no native mid-call interruption is claimed. Compression quality is reported for a small real-content corpus without a universal guarantee. Broader stress, size-tier, memory, and document-fidelity checks remain unexecuted and are listed below.

Date: 2026-12-02
Branch under review: `release/phase-4-stable` (based on `54dd606`)
Experiment branch: `experiment/qpdf-android-poc` (`b35e6b8`, preserved)

## Recommendation at the initial 2026-12-02 review (historical)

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

## Blockers at the initial review (historical; superseded where Phase 4I provides current evidence)

1. Exercise active batch cancellation on Android and verify output cleanup, history and app responsiveness; complete a valid retry case.
2. Complete repeatable benchmarks across text-heavy, vector-heavy, image-heavy, scanned, mixed, already-compressed, and forms/annotations PDFs at the requested 1/10/25/50/100 MB tiers and applicable presets. Record exact bytes, time, memory, integrity, text, dimensions and visual quality.
3. Verify the remaining required drag patterns, including last-to-first, middle moves and a 200-page Android reorder/output.

These were open at that review. The Phase 4I section below records the current bounded release decision and remaining untested limitations.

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

## Phase 4H final targeted acceptance (2026-12-03)

Phase 4H evidence supersedes earlier pending items only where stated below. It does not change the deferred qpdf decision or start Phase 5.

- The exact-position organizer action reuses `PdfEditingSession.movePage`, validates `1..pageCount`, and uses the existing undo/redo stack. A runtime boundary defect was fixed: the session had accepted `newIndex == pageCount`, an invalid insertion index. The organizer now uses a lazy `SliverReorderableList` with a stable-key index callback and faster autoscrolling. Flutter's inherited-widget assertion reproduced in earlier dialog iterations; it did not reproduce with the final `TextFormField` implementation.
- On the ARM64 API 37 / 16 KB emulator, exact moves produced valid output for both endpoints. Moving page 200 to position 1 yielded a 200-page PDF whose first preview page showed selectable `UNIQUE_PAGE_200`. After undo, moving page 1 to position 200 yielded a 200-page PDF whose first page was `UNIQUE_PAGE_2`; the saved output preview reached page 200 and showed selectable `UNIQUE_PAGE_1`. Source dimensions are mixed and remained in the output. Multiple middle moves, multi-edit device undo/redo, and successful 200-page long-distance drag are still pending. The prior drag placed source page 200 at page 186. That outcome is consistent with an incomplete/autoscroll/drop-target gesture; current evidence does not isolate the callback index as the cause, so long-distance drag is not marked fixed.
- A development-only transient failure injection was used in a dedicated entry point. Offline Android batch retry showed one file complete and another recoverably failed; retry completed only the failed item. The completed file was not rerun, output names were unique, History contained one completed record per file, Save All saved both files, and source inputs remained unchanged. The injected failure is not part of the production app route.
- A local generated synthetic corpus was run through the existing benchmark harness: 59 compression runs, all output validations passed, and sampled host-process RSS peaked at 578,682,880 B. PDFium rendered comparison samples. The corpus is synthetic and some image/scan textures are procedural, so these results are functional/load measurements, not representative customer-photo or real scanned-document quality evidence. See `COMPRESSION_BENCHMARKS.md` for exact outcomes, sample limits, and limitations.
- Flutter formatting check, analysis, parallel tests (49), serial tests (49), debug APK build, and split release builds passed. ARM64 release APK installed and launched offline on the 16 KB emulator. Release Insert Pages produced a 20-page PDF from two 10-page inputs; preview showed selectable text. Release batch compression completed a local 34.2 MB fixture in 947 ms. The prepared item finished before a release cancellation tap could be made; cancellation is covered by the prior offline debug workflow and deterministic tests, not by this release smoke check.
- Source SHA-256 values before/after checks: `organizer_10p.pdf` `274a67d89ce4727f3bb2b71d8816b302c37f871dfd19dcaf1e3ddc267d62b93c`; 34 MB batch input `large_workload_copy_33mb.pdf` `7fb2bc59ef79c0edcc7151dd748c27f2ccc985fde0201a089445b364c5fc8580`. The files remained unchanged.
- Historical timing anomaly remains: **Unreproduced historical timing anomaly; root cause unknown.**

**Final recommendation: RELEASE ON HOLD.** Automated and targeted Android checks passed, but the acceptance brief requires reliable long-distance drag as a separate behavior; it remains unproven and the previous 200-page drag missed its target. Compression figures also require real-world representative photo and scanned PDFs before making visual-quality claims. qpdf and Repair PDF remain deferred, `main` and the qpdf experiment remain unchanged, and Phase 5 has not started.

### Phase 4H APK byte sizes

| Artifact | Exact bytes |
|---|---:|
| Debug universal APK | 276,522,057 |
| Release ARMv7 | 45,630,038 |
| Release ARM64 | 54,315,212 |
| Release x86_64 | 59,902,055 |

The release APKs include only the existing production dependencies; no qpdf binaries or dependency were added.

## Phase 4I bounded release-candidate acceptance (2026-12-03)

Branch: `release/phase-4-stable`, starting commit `1785c88902b9ffb70d26b39ccc0c6dc751c69856`. The working-tree change only adds the >50-page drag cutoff/disclosure and a combined insertion/removal undo/redo regression, plus acceptance documentation. No qpdf plugin, native library, build configuration, or dependency is present in the production source tree. `pubspec.yaml` and `pubspec.lock` are unchanged. Repair PDF remains deferred.

### Manual release results

- Offline ARM64/API 37/16 KB emulator: Wi-Fi and mobile data were both disabled; Android reported no default network. The release app installed and launched.
- On a 100-page numbered document, drag handles were absent, the “Drag reordering is disabled…” message appeared, and exact-position controls remained visible. A single process sample was PSS 127,349 KB / RSS 249,536 KB; this is not a peak.
- On a 50-page numbered document, exact moves 20→10, 30→35, and current 25→28 were followed by three undos and three redos. The redone output’s 50 markers matched the expected sequence exactly; the undo output matched 1–50 exactly. Each output contained every marker once; mixed A5/A4 dimensions followed the same page order.
- Release Insert Pages appended a 50-page numbered PDF to a 10-page base. The 60-page preview opened, showed selectable marker text, and the saved output appeared in History.
- Release batch compression completed a local 50.25 MB file (30.74 MB output, UI 4,835 ms) and a local 8.9 KB file (5.4 KB output, UI 28 ms). Save All confirmed “Saved 2 of 2 PDFs”; both outputs appeared in History.
- With those two batch items complete, the queued 100.09 MB PDF was cancelled at the next document boundary. It was marked Cancelled before input preparation/native compression; there was no output, and its SHA-256 remained unchanged. This does not establish mid-native-call interruption.
- Retry after a one-time transient error was exercised in `tool/phase4h_retry_app.dart`, a separate debug development target. It showed 1 complete/1 failed, then 2 complete/0 failed after retry; the previously successful item was not repeated. The production release contains no failure injector.
- A new automated regression verifies combined insert/remove edits, exact identities, and undo/redo. The 50-page exported-device sequence check used a temporary test that was removed after recording the result.

### Real-content compression corpus

One LOC photograph and one page from an LOC public-domain scanned book were tested with Lossless, High quality, Recommended, and Extreme, three repeats each. All 24 operations reopened successfully, retained page count/dimensions/rotation, and produced PDFium comparison renders. All source page content remained visible in the reviewed renders. Extreme visibly softened fine detail in the photo and achieved a fixture-specific 80.55% byte reduction; this is not a promise or expected result for other PDFs. The scan was an image-only PDF with no selectable text, forms, or annotations. Timings and periodic RSS are from the host macOS test process, not Android. No 1/10/25/50/100 MB size matrix or forms/annotation corpus was run in Phase 4I. See `COMPRESSION_BENCHMARKS.md` for exact bytes, times, RSS samples, PDFium MAE, and provenance.

### Final regression and packaging

- `flutter pub get`: passed; dependency lockfile unchanged.
- `dart format --output=none --set-exit-if-changed .`: passed; 59 Dart files, zero changes.
- `flutter analyze`: passed, no issues.
- `flutter test`: passed, 49 tests.
- `flutter test --concurrency=1`: passed, 49 tests.
- `flutter build apk --debug`: passed; 276,540,701 B.
- `flutter build apk --release --split-per-abi`: passed. ARMv7 45,630,038 B; ARM64 54,315,212 B; x86_64 59,902,055 B.
- A split ARM64 release build with an incremented version code installed and launched offline after the separate retry-target test. Android package version code was 10013. No qpdf match was found in source/dependency manifests.

At this pre-merge review, the release scope was considered stable for the supported paths exercised, with limitations disclosed. The later merge and post-merge status are recorded below. This recommendation does not claim that every organizer size, PDF feature, Android device, or compression size tier has been tested. See `KNOWN_LIMITATIONS.md` and `MANUAL_ACCEPTANCE_REPORT.md`.

**Final Phase 4I recommendation: RELEASE READY.**

## Post-merge verification on `main` (2026-12-03)

Production merge: PR #1 squash commit `9f085b288d162ce0a9c19940ba6bea4131162fad`; local `main` matched `origin/main`. The source is the accepted release commit `4d2e24be5c92fac027ae2e95e3ba07d7fcd12934`. The qpdf experiment remained at `b35e6b89f4ed4ef8d0bc3975dee7e12cfbfe2015`.

### Automated validation and packaging

- `flutter pub get`: passed; no lockfile change.
- `dart format --output=none --set-exit-if-changed .`: passed; 59 files, zero changes.
- `flutter analyze`: passed with no issues.
- `flutter test`: passed, all 49 tests.
- `flutter test --concurrency=1`: passed, all 49 tests.
- `flutter build apk --debug`: passed; 276,540,701 bytes.
- `flutter build apk --release --split-per-abi`: passed; ARMv7 45,630,038 bytes, ARM64 54,315,212 bytes, x86_64 59,902,055 bytes.
- `flutter devices`: found the Android 17/API 37 ARM64 emulator, macOS, and Chrome.

### Post-merge offline emulator smoke checks

The split ARM64 release APK installed and launched on the emulator with Wi-Fi and mobile data disabled. The app's home and Tools screens rendered without a launch crash.

- Text to PDF created a one-page preview with the entered text.
- Recommended compression processed a local one-page PDF (2.1 KB to 1.2 KB as shown in the app UI), previewed it, saved it through Android's document UI, and showed the record in History. The selected source remained present; this post-merge run did not capture a before/after hash for it.
- Split PDF accepted a 10-page local input and confirmed creation of 10 output PDFs. The prior Phase 4I numbered fixtures and automated structural tests provide the page-sequence and validity checks; this quick post-merge smoke did not reopen each split output individually.
- Exact-position organizer movement moved page 1 to position 10 on a numbered 10-page PDF. The exported preview showed `UNIQUE_PAGE_2` on page 1 and `UNIQUE_PAGE_1` on page 10. Undo and redo were activated before export.
- Insert Pages used the 10-page numbered source and inserted the one-page local source twice. The exported preview reported 12 pages and page 12 showed `BATCH_RETRY_RECOVERY_FIXTURE`. This was a UI smoke, not a repeated 10+50 structural/fidelity case.
- Batch compression processed two local PDFs sequentially (2.1 KB to 1.2 KB, 24 ms; 8.9 KB to 5.4 KB, 32 ms as displayed). Save All completed both Android destination prompts and confirmed “Saved 2 of 2 PDFs.”
- The separate development target `tool/phase4h_retry_app.dart` injected one transient failure, then retried successfully (1 failed to 1 complete). It was not included in the production APK. The release APK was reinstalled and relaunched afterward.

The 100 MB queued-boundary cancellation and full numbered multi-edit sequence check were executed on the same `4d2e24b` release source before merge and remain documented in the Phase 4I section above. They were not repeated in this post-merge smoke pass. No post-merge Android memory peak measurement was made.

The only remaining gaps are the explicitly documented bounded-scope limitations: no long-document drag above 50 pages, no native mid-call cancellation, incomplete Android peak-memory and broad large-file benchmarking, a small real photo/scan quality sample, unvalidated forms/annotations and other advanced PDF structures, and the unreproduced historical 524,477 ms timing anomaly. These do not block the approved Phase 4 scope. qpdf and Repair PDF remain deferred.

**Phase 4 is complete for its approved bounded scope. Phase 5 implementation has not started.**
