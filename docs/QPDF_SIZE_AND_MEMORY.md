# qpdf Android size and memory measurements

Measurements are for the isolated qpdf Flutter example and production app builds from the same workspace/toolchain. Sizes are APK bytes as displayed by Flutter rounded to one decimal MB, except where exact native artifact bytes are available. qpdf remains outside production dependency manifests.

## Native libraries

The release qpdf/JNI shared library contains statically linked qpdf and libjpeg-turbo. Android NDK zlib is a platform shared dependency.

| ABI | `libqpdf_poc.so` release size |
|---|---:|
| ARM64 (`arm64-v8a`) | 3,092,120 B |
| ARMv7 (`armeabi-v7a`) | 2,072,916 B |
| x86_64 | 3,251,664 B |

Static qpdf archives are build intermediates, not shipped artifacts: ARM64 115 MB, ARMv7 81 MB, x86_64 107 MB. The release `.so` is stripped. POC debug artifact `poc/qpdf_android/libqpdf-stripped.so` is a diagnostic/build artifact and should not be checked into a release.

## Incremental APK size

A same-example release APK built with a small JNI stub supplied the comparison baseline. The measured delta is consistent with the qpdf/JPEG shared library replacing the stub.

| ABI | Example release stub baseline | Example release with qpdf | Increment |
|---|---:|---:|---:|
| ARMv7 | 18,647,785 B | 20,716,201 B | +2,068,416 B |
| ARM64 | 23,334,825 B | 26,420,817 B | +3,085,992 B |
| x86_64 | 24,858,539 B | 28,103,699 B | +3,245,160 B |

Stub and qpdf APKs were rebuilt sequentially with the same Flutter example and split-ABI release settings. These are observed archive sizes for this local build, not a guarantee of byte-identical output across toolchain rebuilds.

The production app's Phase 4C split release APKs are 45,580,826 B ARMv7, 54,315,152 B ARM64 and 59,901,995 B x86_64; qpdf is not linked into these APKs. Production debug APK is 302,026,378 B. The isolated example's Phase 4C release APKs are 20,718,097 B ARMv7, 26,423,113 B ARM64 and 28,106,355 B x86_64. The prior same-example stub baseline was not rebuilt in this revision, so its measured historical release delta remains an approximate comparison, not a fresh matched-build result.

## Runtime measurements

| ARM64 emulator sample | qpdf work | Elapsed | App PSS before → sampled peak | Delta |
|---|---|---:|---:|---:|
| 4-page image-heavy PDF, 13.68 MB | Validate; PDFium reopen | 28 ms | 356,763 → 360,045 kB | +3,282 kB |
| 10-page image PDF, 34.20 MB | Validate; PDFium reopen | 48 ms | 354,095 → 355,599 kB | +1,504 kB |
| Same 10-page sample | Test-only 250 ms native cleanup-window hold; cancel requested at 100 ms | 275 ms wall time | 347,177 → 351,513 kB | +4,336 kB |

PSS values are process-wide Android memory samples, not qpdf-only heap measurements. Sampling interval can miss the true peak. The cancellation delay is a POC test hook and is excluded from qpdf performance timing. In the cancellation probe the wrapper waited for native return, removed the partial output, and reported cancellation. qpdf does not promise interruption of every active parser/writer operation.

These are single-run measurements on an emulator and two image-heavy fixtures. They do not represent large office scans, huge object graphs, low-memory devices, cold-start performance or worst-case parsing time. Measure multiple documents and devices before setting product limits.

## Hardening repeat (2026-11-30)

The updated emulator integration samples process PSS at 10 ms during five sequential qpdf operations on the 13.68 MB, four-page image fixture. Reported peak-minus-before deltas were **5,872, 5,168, 6,464, 6,688, and 16 kB**. The large variance and near-zero final sample show allocator/runtime noise dominates these process-wide measurements. Do not treat them as qpdf's native heap footprint or a leak test. This hardening pass did not obtain an isolated native allocation metric or representative valid 1–100 MB qpdf memory profile.

The qpdf integration test also ran on an Android 16 KB page-size ARM64 emulator (`getconf PAGE_SIZE=16384`). ARM64 and x86_64 native objects passed the 16 KB ELF segment alignment inspection; an ARMv7 16 KB runtime image was unavailable. qpdf was not executed on ARMv7 or x86_64.
