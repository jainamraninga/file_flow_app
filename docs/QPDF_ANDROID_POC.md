# qpdf Android proof of concept

## Scope and status

This experiment lives on branch `experiment/qpdf-android-poc`, based on baseline commit `54dd606`. The production app remains unchanged with respect to PDF repair: qpdf is not a production dependency, no Repair PDF item is exposed in the Tools catalogue, and Phase 4 remains incomplete. This document reports a bounded technical proof of concept, not approval to ship.

The preserved baseline passed `flutter analyze` and all 27 Flutter tests. After the experiment, `flutter analyze` remained clean, all 27 tests passed, and the production debug APK and split release APKs built successfully.

## Source and build

- qpdf **12.4.2**, stable signed GitHub release/tag: [release](https://github.com/qpdf/qpdf/releases/tag/v12.4.2).
- qpdf source archive SHA-256: `8a58af5b6141319287c1883bec8bd1bd545b7567b7fc5e6ce5d25a1c85f36397`.
- libjpeg-turbo **3.2.1** source archive SHA-256: `c27ad72a68da151177929aa969ae773a2da5ac2af9ce946079314fdac8cece7f`.
- Build script: [`poc/qpdf_android/build_android.sh`](../poc/qpdf_android/build_android.sh). It verifies both hashes before extraction/build.
- Toolchain: Android NDK 28.2.13676358, CMake 3.22.1, Ninja, Android API 21 native target; POC app minimum SDK 24. qpdf is built as C++20 static code; a small JNI `.so` exposes a method-channel API to the isolated Flutter example.
- qpdf build is limited to the library: no CLI, docs, tests, GnuTLS or OpenSSL. qpdf requires zlib and JPEG; JPEG is static, Android NDK zlib is a system dependency. qpdf uses its built-in crypto provider. qpdf's vendored CMake is patched by the script to set PIC on static archives for Android shared linking.
- No precompiled third-party native binary is used. The only shipped POC native artifact is built locally from pinned source.

Official [installation documentation](https://qpdf.readthedocs.io/en/stable/installation.html) describes CMake and dependencies. qpdf is Apache-2.0 licensed ([license](https://qpdf.sourceforge.io/)); libjpeg-turbo is BSD-3-Clause/IJG/Zlib licensed ([project and releases](https://github.com/libjpeg-turbo/libjpeg-turbo/releases)). Notices are retained with the POC sources. Android's system zlib is not bundled as a separate library.

## Integration shape

The isolated package and example are under [`poc/qpdf_flutter_poc`](../poc/qpdf_flutter_poc/). The example lets a user choose a local PDF, enter a password when needed, validate it, attempt a recoverable rewrite into a new path, validate the rewritten file again, and open it with pdfrx/PDFium. The native method channel returns status, qpdf diagnostics, page count, ordered MediaBox/rotation data, annotation and form counts, signature-field presence, elapsed time, and output location.

A rewrite is accepted only if qpdf can reopen the output with no structural warnings and the page count and per-page MediaBox/rotation sequence match. The POC compares selectable text in PDFium for text-bearing samples. It reports annotations/forms counts and warns if they change. The input and output must be distinct; existing output paths are rejected; a `.qpdf-part` temporary is removed on failure. Thus original documents are not overwritten.

The C++ implementation uses qpdf RAII objects. Kotlin tracks jobs, queues native calls away from the UI thread, and waits for an active JNI call to finish before deleting any partial output. qpdf does not expose a safe interrupt for all parser/writer work: cancellation is cooperative around native execution and may wait for the call to return. A POC-only controlled delay tests cancellation during the writer cleanup window; that delay is not part of production processing.

## Android compatibility

All three ABI variants compiled and were packaged: `arm64-v8a`, `armeabi-v7a`, and `x86_64`. ARM64 was installed and exercised on an Android ARM64 emulator with network access unnecessary. ARMv7 and x86_64 were cross-compiled and packaged, but not executed on devices/emulators; runtime compatibility on those ABIs remains unverified. Existing application architecture filters were not changed.

The isolated example's debug and split release builds succeeded. The production app's debug and split release builds also succeeded after the POC was added. See [`QPDF_SIZE_AND_MEMORY.md`](QPDF_SIZE_AND_MEMORY.md) for exact sizes.

## Performance and reliability summary

On the ARM64 emulator, the 13.68 MB four-page image-heavy sample took 28 ms for qpdf processing; sampled app PSS rose from 356,763 to 360,045 kB (+3,282 kB). The 34.20 MB ten-page cancellation fixture took 48 ms without cancellation; sampled app PSS rose by 1,504 kB. These are single-run observations with coarse process-level PSS sampling, not a benchmark or an isolated native heap measurement.

The fixture outcomes, including the Rust engine comparison, are in [`QPDF_REPAIR_TEST_RESULTS.md`](QPDF_REPAIR_TEST_RESULTS.md). The key distinction is that the Rust API can analyze/open the two damaged xref samples and a truncated sample, but exposes no qpdf-style warnings or repair operation. qpdf recovered both xref cases and preserved sample page/text properties. It rejected the truncated rewrite when strict output revalidation found a missing trailer `/Size`; merely opening the input was not counted as repair.

## Limitations and recommendation context

- Recovery was demonstrated only for two controlled xref damage cases. It is not a general PDF repair guarantee.
- qpdf's successful rewrite may change serialization and invalidate digital signatures; the POC explicitly warns on a signature field.
- Password-protected input was tested only with the correct password; encrypted document policy/permission behavior requires additional product-level review.
- Annotations and one form field were preserved in the small fixture, but coverage is insufficient to guarantee arbitrary forms, annotations, links, attachments, JavaScript, tagged-PDF structure, portfolios, or unusual encryption.
- Text comparison is sample-based and cannot establish visual equivalence for all fonts, color spaces, optional content, transparency, or malformed object graphs.
- qpdf itself has no general asynchronous abort guarantee; cancellation can wait until native work returns.
- ARMv7/x86_64 were not runtime tested. Memory samples are not a reliable peak native allocation measurement.
- The hand-maintained JNI bridge, CMake patch, source build and license notices add maintenance work.

Recommendation is intentionally deferred to the final evidence report. qpdf is not integrated into production unless separately approved.
