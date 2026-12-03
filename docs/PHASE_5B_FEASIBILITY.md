# Phase 5B — LibreOfficeKit Android feasibility

**Recommendation: DEFER.** LibreOfficeKit is a credible open-source engine and LibreOffice has an Android application that contains the core. The evidence does not justify starting a native source build on this machine: the documented Android workflow is centered on Linux, macOS Android cross-compilation is described only as something attempted earlier, this host lacks full Xcode and the documented Android SDK 30.0.3 platform, and the engine source plus dependencies and build footprint are substantial and not fully bounded. No source was downloaded and no conversion prototype or runtime test was attempted. Revisit on a supported Linux build host or after LibreOffice provides a maintained, redistributable embeddable Android SDK.

## Scope and repository state

- Branch: `experiment/phase-5b-libreofficekit-poc`.
- Base: clean `feature/phase-5-office-conversions` at `8b74e704da25e623701a0f48da90f916ab56a910`, which contains `origin/main` at `c43ad7c430db552b9fcff54db9a26f27bc6af55c` plus the Phase 5 planning document.
- No application source, Android configuration, production dependency, Aspose experiment, or qpdf experiment was changed.
- Research was limited to official LibreOffice source/build documentation and the official LibreOffice source bundle endpoint. The F-Droid listing was consulted only to gauge the scale of an existing full Android viewer package, not as an embeddable SDK or a binary source for this project.

## Feasibility gate

| Requirement | Finding |
|---|---|
| Core source download | The official `core.bundle` endpoint returned HTTP `Content-Length: 3,425,565,753` bytes (3.19 GiB). This was a headers-only request; no source was downloaded. The bundle page also lists separate `binfilter`, `dictionaries`, `help`, and `translations` repositories. LibreOffice also fetches third-party source archives during builds. The aggregate needed for a reproducible Android build is not stated by official docs and remains unbounded. |
| Build storage | Planning estimate: reserve 80–150 GB for source, fetched dependency archives, Android build tree, intermediates, and output. This is an engineering estimate, not a measured LibreOffice Android build requirement. Host has 238 GiB free, so raw disk capacity is available. |
| Host memory | Host-reported machine specification: 16 GB unified memory. LibreOffice's Android documentation says a full-symbol link needs around 16 GB plus swap. That leaves no headroom for a large native build and concurrent host services. An optimized release may need less, but no reliable Android-specific minimum was found. |
| Compilation time | No official complete Android build-time estimate was found. The documentation notes 10–15 minutes for a full-symbol link alone. Planning estimate: many hours to more than a working day for a clean multi-module build on a 16 GB laptop; not measured. Incremental rebuilds and ABI repetition add time. |
| Installed tools | Present: Android SDK 37, NDK 27.0/27.1 and 28.2, Java 17, `autoconf`, `flex`, `bison`, `gperf`, and `make`. Missing: full Xcode (`xcodebuild` is unavailable), Android SDK platform 30.0.3, and `automake`, `libtoolize`, `pkg-config`, and several expected build utilities. No Linux build VM/container is configured. |
| Host compatibility | Current LibreOffice core README identifies Android NDK 27 and SDK 30.0.3 for Android builds. Its cross-build guide says Android cross-compilation has been done mainly on Linux and that macOS cross-compilation was tried earlier. That is not a maintained, clearly supported Apple Silicon workflow. Full Xcode is also absent from this machine. |
| Gate decision | **Not satisfied on this host.** Do not download the 3.19 GiB core bundle or start a native build. Use a supported Linux build machine/container with pinned toolchain and a confirmed total download/storage budget if the work is approved again. |

The 80–150 GB storage and multi-hour/day time estimates are planning estimates, not benchmark measurements. The exact aggregate download cannot be stated from the official bundle index because it lists repositories but no byte sizes for them and the build fetches a changing set of external archives. This report does not claim the total exceeds 5 GB; it records that it has not been bounded well enough to safely begin the build within the requested download limit.

## Android availability and integration

LibreOffice's Android source tree provides a full app and its bootstrap/LOKit JNI classes. The Android app documentation says the core is combined into a single `liblo-native-code.so`; Android has a dedicated LOK thread and a separate native “soffice” thread. This is evidence that the engine can run on Android and that DOCX/PDF conversion through LibreOffice is technically plausible, but it is not a small generic AAR or documented headless-conversion plugin. A FileFlow integration would need to adapt initialization, native thread and callback handling, app resources, configuration/profile paths, font discovery, and teardown.

LibreOffice Viewer APKs are distributed through F-Droid for ARM64, ARMv7 and x86_64. The listing shows packages around 83 MiB, 76 MiB and 90 MiB respectively. These are full viewer APKs, not incremental LibreOfficeKit payload measurements, and cannot be treated as a ready-to-embed binary. The official Android source documentation describes building the combined library from source; no official standalone redistributable AAR/SDK was identified. Do not copy an unverified prebuilt binary into FileFlow.

The full viewer package sizes indicate that a bundled engine may be a material app-size and installed-storage cost. A reasonable initial planning range is 50–100 MiB added per ABI after stripping, with additional extracted runtime resources and fonts. This is an estimate only; the actual incremental size for a conversion-only build is unknown until a minimal source build is produced.

Android ABI evidence: existing viewer distributions cover ARM64, ARMv7 and x86_64. This establishes that builds exist for those ABIs, not that FileFlow can build or run them with its own target SDK, NDK, packaging, or API level. Android 16 KB memory-page compatibility was not verified for an LOK native build. NDK 27 is present locally, but that alone does not establish ELF segment alignment or compatibility for LibreOffice's final combined shared library.

## Licensing and maintenance

LibreOffice is open source, with MPL 2.0 and LGPL/GPL licensed source/components plus third-party libraries under their own terms. Redistribution is possible only with a complete review of the exact shipped component set, license texts/notices, source availability and any modifications. A conversion-only binary would need its own SBOM/license inventory; the core project's top-level license files are not a substitute for that review. No binary or license notices were packaged in this experiment.

LibreOffice's Android application and core are actively maintained upstream, but FileFlow would inherit a large native engine and build pipeline. Security maintenance would require tracking core and third-party updates, rebuilding every supported ABI, testing Android linker/page-size changes, and handling malformed DOCX input. No security advisory scan was performed because no dependency graph or build artifact was created.

Sources: [LibreOffice Android build requirements](https://github.com/LibreOffice/core), [Android cross-build guide](https://github.com/LibreOffice/core/blob/master/README.cross), [Android app architecture and threading](https://github.com/LibreOffice/core/blob/master/android/README.md), [LibreOfficeKit API and Android client notes](https://github.com/LibreOffice/core/blob/master/libreofficekit/README.md), [official core source bundle index](https://git-bundles.libreoffice.org/), [LibreOffice Viewer package and ABI sizes](https://f-droid.org/packages/org.documentfoundation.libreoffice/), and [LibreOffice license notices](https://api.libreoffice.org/share/readme/LICENSE.html).

## Capability comparison with Phase 5A

| Dimension | LibreOfficeKit Phase 5B | Aspose.Words Phase 5A |
|---|---|---|
| License | Open-source with MPL/LGPL/GPL and third-party notice obligations; exact shipped inventory not yet reviewed. | Commercial proprietary SDK; trial watermark/paragraph limit; production distribution needs a paid license. |
| Offline conversion | Supported by the Android LibreOffice app architecture in principle; not tested by FileFlow. | Actually converted two locally authored DOCX fixtures offline on ARM64 Android with version 25.6. |
| Fidelity | No FileFlow conversion results. The existing LibreOffice PDFs are only references; they do not prove LOK Android output. | Measured on two simple self-authored fixtures; three-page content, text and a table passed, while a title arrow glyph failed. Trial watermark remains. |
| Android integration | Source-built C++ core, JNI, Android app resources, dedicated threads and callbacks; significant native work. | Narrow Kotlin MethodChannel prototype completed. Version 25.6 ran; 25.9 failed Android class verification in this toolchain. |
| APK and memory | No incremental APK or memory measurement. Full viewer APK sizes give scale only. | Matched POC engine increment measured at 9,022,736 bytes per ABI. A single sampled complex conversion showed 112,047 KB PSS, not a peak. |
| Build and maintenance | Estimated high. Requires custom native build, ABI builds and ongoing source/license/security maintenance. | Moderate integration complexity but commercial license and R8/toolchain compatibility risk. |
| Future Excel/PowerPoint | One LibreOffice core potentially supports Writer, Calc and Impress, but each format still needs separate fidelity testing. | Separate Aspose product/license and separate evaluation would be needed for each product family. |

## Tests and measurements

**Executed:** official documentation/repository review; HTTP HEAD on the official core Git bundle; local SDK/NDK/tool inventory; host free-space measurement; branch ancestry and cleanliness check.

**Not executed:** source download, source build, JNI/Flutter POC, fixture conversion, PDFium preview, offline runtime, APK size, installed size, engine memory, startup/conversion timing, 16 KB alignment, macro behavior, external links, malformed package/resource-exhaustion handling, cleanup, cancellation, ABI runtime, clean-build reproducibility, SBOM, and full license/security audit.

No conversion result, benchmark, or security property is claimed for LibreOfficeKit in FileFlow. The existing LibreOffice reference PDFs were not used as proof that an LOK Android build behaves identically.

## Decision

**DEFER.** The open-source route is technically credible, but this Mac does not have the documented SDK platform or full Xcode, the project's Android cross-build guidance is Linux-centered, the source bundle alone is 3.19 GiB, and neither the total fetch nor a viable minimal FileFlow build has been established. The Android integration would be a substantial native maintenance commitment, while the only available APK-size data is for a full viewer. Do not begin another engine experiment on this host. Reopen the feasibility gate only with a supported Linux build environment, a pinned source/toolchain bill of materials and total download/storage estimates below the user-approved limits. Until then, defer high-fidelity Office conversion rather than expanding scope.
