# qpdf Android size and memory measurements

Measurements are for the isolated qpdf Flutter example and production app builds from the same workspace/toolchain. Sizes are APK bytes as displayed by Flutter rounded to one decimal MB, except where exact native artifact bytes are available. qpdf remains outside production dependency manifests.

## Native libraries

The release qpdf/JNI shared library contains statically linked qpdf and libjpeg-turbo. Android NDK zlib is a platform shared dependency.

| ABI | `libqpdf_poc.so` release size |
|---|---:|
| ARM64 (`arm64-v8a`) | 3,066,784 B |
| ARMv7 (`armeabi-v7a`) | 2,055,936 B |
| x86_64 | 3,227,320 B |

Static qpdf archives are build intermediates, not shipped artifacts: ARM64 115 MB, ARMv7 81 MB, x86_64 107 MB. The release `.so` is stripped. POC debug artifact `poc/qpdf_android/libqpdf-stripped.so` is a diagnostic/build artifact and should not be checked into a release.

## Incremental APK size

A same-example release APK built with a small JNI stub supplied the comparison baseline. The measured delta is consistent with the qpdf/JPEG shared library replacing the stub.

| ABI | Example release stub baseline | Example release with qpdf | Increment |
|---|---:|---:|---:|
| ARMv7 | 18,647,785 B | 20,716,201 B | +2,068,416 B |
| ARM64 | 23,334,825 B | 26,420,817 B | +3,085,992 B |
| x86_64 | 24,858,539 B | 28,103,699 B | +3,245,160 B |

Stub and qpdf APKs were rebuilt sequentially with the same Flutter example and split-ABI release settings. These are observed archive sizes for this local build, not a guarantee of byte-identical output across toolchain rebuilds.

The production app's existing split release APKs remained approximately 45.6 MB ARMv7, 54.2 MB ARM64 and 59.8 MB x86_64. qpdf is not linked into these APKs. Production debug APK build also succeeded. In one earlier example debug comparison, APK byte size happened to be unchanged due ZIP alignment while qpdf added 8,663,310 uncompressed native bytes across three ABIs; use release split deltas for cost estimates.

## Runtime measurements

| ARM64 emulator sample | qpdf work | Elapsed | App PSS before → sampled peak | Delta |
|---|---|---:|---:|---:|
| 4-page image-heavy PDF, 13.68 MB | Validate; PDFium reopen | 28 ms | 356,763 → 360,045 kB | +3,282 kB |
| 10-page image PDF, 34.20 MB | Validate; PDFium reopen | 48 ms | 354,095 → 355,599 kB | +1,504 kB |
| Same 10-page sample | Test-only 250 ms native cleanup-window hold; cancel requested at 100 ms | 275 ms wall time | 347,177 → 351,513 kB | +4,336 kB |

PSS values are process-wide Android memory samples, not qpdf-only heap measurements. Sampling interval can miss the true peak. The cancellation delay is a POC test hook and is excluded from qpdf performance timing. In the cancellation probe the wrapper waited for native return, removed the partial output, and reported cancellation. qpdf does not promise interruption of every active parser/writer operation.

These are single-run measurements on an emulator and two image-heavy fixtures. They do not represent large office scans, huge object graphs, low-memory devices, cold-start performance or worst-case parsing time. Measure multiple documents and devices before setting product limits.
