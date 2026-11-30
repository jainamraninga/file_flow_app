# Concurrency and resource management

Date: 2026-11-30

## Observed test behavior

An earlier default-parallel `flutter test` run had three 30-second timeouts during native PDF jobs. Test teardown then removed the per-test fixture directory, producing missing-path messages after the timeout. Each test uses an isolated temporary root; there is no evidence that test fixtures shared a path. The exact cause of the initial timeouts is not established. Host/resource contention during simultaneous native work is plausible, but not proven, and an engine thread-safety defect has not been demonstrated.

After fixes, the default-parallel suite passed six consecutive runs (first three at 31 tests before the concurrent compression test was added; final three at 32 tests). The final serial run passed all 32 tests. Serial completion took about six seconds. Do not treat this limited repetition as proof of race freedom on all devices or under memory pressure.

## Fixes and checks

`OutputFileService.createOutput` previously used a check-then-use filename selection. It now creates the candidate exclusively and advances the suffix if another operation already reserved that name. Concurrent tests reserve 48 same-name output files and 24 same-name output directories. A service regression test overlaps two real compression calls, verifies distinct outputs, reopens both, and confirms the input text remains intact.

Directory allocation is isolated for concurrent work in the app's Dart process using a per-path counter. Cross-isolate directory allocation is not guaranteed by an OS-level exclusive directory reservation; callers that create directories across isolates should use unique operation identifiers. Individual output files use exclusive file creation and are protected against cross-isolate filename collision.

The existing native PDF engine manages its native operations. FileFlow batch compression submits documents sequentially. The qpdf POC separately serializes JNI jobs and owns temporary outputs; cancellation waits for an active native operation to return before cleanup. These qpdf properties do not imply qpdf is part of production.

## Final checks

- `flutter test --concurrency=1`: 32 passed.
- `flutter analyze`: no issues.
- Dart format check: 65 files, no changes required.
- Six repeated default-parallel suite runs after output allocation fixes: passed (31/32 tests as above).

Peak native heap use under large-document parallel load has not been measured. Large 10/50/100/200-page organizer UI loads and 1–100 MB compression operations remain untested. See `PDF_ORGANIZER_STRESS_TESTS.md` and `COMPRESSION_BENCHMARKS.md`.
