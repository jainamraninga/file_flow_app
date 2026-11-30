# Phase 4 readiness report

Date: 2026-11-30
Branch: `experiment/qpdf-android-poc`
Baseline: `54dd606` (`main`, unchanged)
Starting experiment commit: `177497a`

## Decision

**Phase 4 is not ready for completion.** Batch PDF compression is implemented on the existing Rust engine and has automated unit coverage. qpdf hardening improved the evidence and confirmed qpdf is technically viable on ARM64, including a 16 KB page-size emulator. However, the requested realistic compression benchmark matrix and outstanding manual UI/stress validation have not been completed. qpdf remains an isolated experiment and is not a production dependency.

**qpdf recommendation: REVISE.** Recovery was demonstrated on controlled cross-reference corruption in text/vector/font, image, and forms/annotations PDFs. It provides useful diagnostics beyond the current Rust API, with an observed split-APK increase around 3.1 MB on ARM64. Limitations remain: only a small set of controlled corruption patterns; process-wide PSS is noisy and not a peak native allocation metric; ARMv7/x86_64 runtime was unavailable; no automated vulnerability scan/SBOM was completed; cancellation waits for active native work. More representative damage and large-document testing is needed before production adoption.

## Work completed in this revision

- Added offline batch compression with multiple local PDF selection, shared presets, sequential processing, per-file and overall progress, cancellation, partial success, retry, history records, and batch export.
- Added unit tests for serial execution, error/retry behavior, retained success, cancellation and resume.
- Expanded qpdf Android fixtures for damaged vector/font, image, and form/annotation PDFs; added malformed large input, password, encryption, cancellation cleanup, no-overwrite and repeated-run memory probes.
- Hardened the isolated native bridge: path checks, unique temporary output, atomic no-replace publication, explicit password status, duplicate-job rejection, serialized JNI execution and cleanup after cancellation.
- Rebuilt qpdf 12.4.2 and libjpeg-turbo 3.2.1 from checksum-verified source archives for ARM64, ARMv7, and x86_64. No prebuilt third-party native binary was used.
- Six qpdf integration tests passed on offline ARM64 Android API 37 emulator with 16 KB pages. Recovery output reopened in PDFium. Selectable text, page shape, annotations/forms, encryption, cleanup, malformed-file rejection, and existing-output protection were checked for the listed fixtures.
- `flutter analyze` passed and serial `flutter test --reporter expanded --concurrency=1` passed all 29 tests. The default parallel suite had transient native-engine timeouts/temp-file collisions; serial execution completed in about six seconds.
- Production APKs built successfully: debug 302,026,378 B; split release ARMv7 45,580,826 B, ARM64 54,315,152 B, x86_64 59,901,995 B. Isolated qpdf example split release APKs: ARMv7 20,718,097 B, ARM64 26,423,113 B, x86_64 28,106,355 B. The previously measured same-example stub baseline implies approximately +3.09 MB on ARM64; no new baseline stub build was made for this revision.

## Still required before Phase 4 can be marked complete

- Emulator acceptance of the batch compression picker, progress/cancellation, partial failure/retry, SAF export, and history UI.
- Manual click-through of all Phase 3 management screens, visual page organizer, and undo/redo; stress runs with 10, 50, 100, and 200 pages plus measured time/memory. Existing operation tests are not substitutes for these UI checks.
- Compression results on text, image-heavy, scanned, vector-heavy and already-compressed documents at approximately 1, 10, 25, 50 and 100 MB. Record input/output bytes, duration, memory, output quality, selectable text, dimensions, and document integrity. No such measurements were fabricated or inferred from tiny fixtures.
- Actual memory profiling during large valid compression and qpdf operations. Current qpdf PSS samples are process-wide and noisy.
- Native runtime checks on ARMv7 and x86_64 where devices/images are available. Their native libraries cross-compile and package, but runtime remains unverified.
- Automated dependency vulnerability/SBOM scan and security review for malformed-input handling.

## Current constraints

- All work is offline. Original input files are preserved and every output is written separately.
- qpdf is not included in the production app or Tools catalogue. Its recommendation does not authorize merging it into `main` or permanent integration.
- Phase 5 has not started. Phase 4 remains open until the outstanding validations above pass and the documented results support completion.

Related records: [`QPDF_ANDROID_POC.md`](QPDF_ANDROID_POC.md), [`QPDF_REPAIR_TEST_RESULTS.md`](QPDF_REPAIR_TEST_RESULTS.md), [`QPDF_SIZE_AND_MEMORY.md`](QPDF_SIZE_AND_MEMORY.md), and [`COMPRESSION_BENCHMARKS.md`](COMPRESSION_BENCHMARKS.md).
