# Phase 5A — DOCX to PDF feasibility

**Decision: REVISE.** Aspose.Words for Android via Java 25.6 is technically capable of an offline prototype, but it is not suitable for production adoption on this evidence. The current 25.9 release failed Android class verification in this toolchain, the working 25.6 trial watermarks output, a title glyph rendered incorrectly, the native bridge has no cancellation, and production distribution requires a commercial license. Keep the experiment isolated. This report does not approve Phase 5 production work.

## Scope and environment

- Branch: `experiment/phase-5a-docx-pdf-poc`, created from the Phase 5 planning branch after the Phase 4 documentation PR was merged.
- App: isolated entrypoint `lib/phase5a_main.dart` and Android `MethodChannel`; the production route graph is unchanged.
- Device: Android ARM64 emulator, API 37, Android 17; network disabled during reported runtime conversions.
- Toolchain: Flutter 3.50.1, Dart 3.14.0, Java 17, Android SDK 37.
- Fixtures are locally authored OOXML files, with a generated source image and LibreOffice 26.8 reference PDFs. They are not third-party documents and do not represent a broad commercial-document corpus. Fixture hashes and provenance are in [`experiments/phase5a/fixtures/README.md`](../experiments/phase5a/fixtures/README.md).
- No qpdf, Office conversion package in `pubspec`, or production route was added. Aspose is a branch-only Gradle dependency.

## Engines reviewed

| Candidate | Finding |
|---|---|
| Aspose.Words for Android via Java | Implemented in the isolated POC. 25.6 converts on ARM64 Android offline. 25.9, the newer release evaluated, failed class verification (details below). Commercial/proprietary; trial watermarks output and limits document size. |
| LibreOfficeKit | Credible multi-format open-source route with a C/C++ API and Android build path. It requires a custom native build, JNI lifecycle/threading, font/resource packaging and an exact third-party license inventory. No FileFlow APK, runtime or fidelity prototype was built, so size and memory remain unknown. |
| Apache POI / parsing libraries | Not an equivalent renderer. An object model by itself does not paginate and render Word pages to PDF. No alternative permissively licensed, ready-to-embed Android DOCX renderer was established in this bounded evaluation. |

Aspose’s Android installation docs describe the Maven artifact/classifier used by the experiment. Its evaluation terms describe watermark and paragraph limits. The pricing page currently lists Developer Small Business at US$1,199, Developer OEM at US$3,597, and Developer SDK at US$23,980; the exact rights and current quote must be confirmed with the vendor before distribution. See [Android Maven installation](https://docs.aspose.com/words/java/install-aspose-words-for-android-via-java/), [trial licensing terms](https://docs.aspose.com/words/java/licensing/), and [Android pricing](https://purchase.aspose.com/pricing/words/android-java/).

LibreOfficeKit is documented for conversion through its C/C++ API and for Android integration as a shared native core. LibreOffice uses MPL 2.0 plus third-party components with their own notices. No component-by-component license review was done because no LibreOffice binary was built. See [LibreOfficeKit](https://docs.libreoffice.org/libreofficekit.html), [Android build architecture](https://docs.libreoffice.org/android.html), and [license information](https://api.libreoffice.org/share/readme/LICENSE.html).

## Implementation and safety behavior

The POC runs only with `flutter run -t lib/phase5a_main.dart`. A local `.docx` is selected, checked for the required ZIP package entries, converted on a single background executor, staged under a UUID name in app cache, checked for a PDF header, then renamed to a new output. SHA-256 is calculated before and after conversion to detect input changes. The PDF is opened by the existing pdfrx/PDFium viewer. A delete action restricts removal to the POC cache directory.

Malformed random bytes were initially accepted by Aspose as text and turned into a PDF. That experiment failed the intended file-type validation; ZIP/OOXML package checks were added. Re-test of the malformed fixture then displayed an error without producing a PDF. This is a simple package-shape check, not a hardened DOCX parser: it does not bound uncompressed ZIP size, validate every XML relationship, or protect against every decompression/resource-exhaustion input.

The native conversion has no interruption API in this POC. The executor runs conversion off the UI thread, but closing the screen does not cancel the current native operation. `onDestroy` calls `shutdown`; forced process termination during output writing was not tested. Temporary file removal is implemented on conversion exceptions, and explicit output deletion is implemented, but the explicit delete path and crash cleanup were not re-run in the final sandbox session. Treat cleanup as partially verified.

## Android compatibility and build findings

- Aspose 25.6 built and ran on the ARM64 API 37 emulator. The successful runs were offline.
- ARMv7 and x86_64 release APKs compiled. Runtime execution was not available for those ABIs.
- Aspose 25.9 was also tested. With R8 enabled, the first release crashed in vendor initialization; keeping that initializer exposed a later vendor class failure. With minification disabled, Android still rejected `com.aspose.words.Node` bytecode during verification. This is a release/toolchain compatibility blocker for 25.9, not evidence that every Android device fails.
- The working 25.6 build requires keeping Aspose classes from R8 optimization and suppressing warnings for references to `sun.security.*` and `javax.naming.*`. This is a maintenance concern; warning suppression does not prove those code paths safe or supported.
- Aspose contributed Java bytecode, not an Aspose `.so` in the ARM64 APK. The APK's native libraries are the existing Flutter/PDFium stack.
- No independent clean-checkout rebuild or full transitive license/security-advisory audit was completed. Maven transitive metadata includes image I/O and JogAmp artifacts; the exact shipped notice obligations need a complete inventory before any production decision.

## APK size

Release split APK sizes were measured from the built artifacts. The matched control uses the same POC Flutter entrypoint and build configuration with the Aspose dependency and bridge removed; therefore the incremental figure below is the best estimate of the engine cost for this POC configuration.

| ABI | POC with Aspose 25.6 | Matched POC control | Increment |
|---|---:|---:|---:|
| arm64-v8a | 58,482,160 B | 49,459,424 B | 9,022,736 B |
| armeabi-v7a | 49,043,322 B | 40,020,586 B | 9,022,736 B |
| x86_64 | 63,937,931 B | 54,915,195 B | 9,022,736 B |

For reference, the pre-experiment production ARM64 APK was 54,315,212 B. Comparing that to the POC APK is not a clean engine-only comparison because the entrypoint/build differ; do not use that difference as the engine increment. Exact sizes can vary with toolchain and dependency resolution.

## Fixture results

| Fixture | Result | Observations |
|---|---|---|
| `basic-text-heading.docx` | Converted on ARM64; PDFium opened one page. | One reported native conversion was 1,608 ms and output was 24,597 B. The trial watermark is visible. This run preceded the final R8 release, so it is not a final-release timing. |
| `complex-table-image-multipage.docx` | Converted with 25.6 on ARM64; PDFium opened three pages. | Final R8 release: cold conversion 1,701 ms; warm conversion 116 ms; final output 32,681 B. Three letter pages (612 × 792 pt), table with all three columns, image, headers/footers and selectable text were observed. Text extraction found the content, but the `→` in the title became a replacement glyph (`U+FFFF`), unlike the LibreOffice reference. Trial watermark is visible and affects visual comparison. |
| `invalid-not-a-docx.docx` | Rejected after package validation. | User-visible invalid DOCX message, no preview/output, app remained responsive. Before the validation fix, Aspose accepted random bytes as text; that failed run is retained here as evidence. |

Reference PDFs were created separately with LibreOffice 26.8. Comparison was visual and structural, not a pixel-diff quality score. The corpus is intentionally small and locally generated; it contains no legally sourced scans or real photographs, no embedded/missing-font stress set, and no broad field corpus. No claims are made about complex scripts, floating objects, footnotes, tracked changes, charts, or compatibility with arbitrary DOCX files.

## Runtime measurements and limitations

Times are native `Document.load/save/PDF-header validation` elapsed time measured with `System.nanoTime`; they exclude picker, viewer load and export UX. Cold and warm values are not directly comparable beyond the same fixture. Memory was sampled with Android `dumpsys meminfo`, not profiled continuously: one successful complex conversion after viewer load showed 112,047 KB PSS and 243,888 KB RSS. Earlier unminified viewer run showed 124,820 KB PSS and 257,408 KB RSS. An invalid-input rejection before engine use showed 77,664 KB PSS and 206,048 KB RSS. These are snapshots, not peak measurements or memory guarantees.

The working converter preserved input hash, emitted a new file and produced a PDFium-readable result in the tested cases. Trial watermarks and paragraph limits make its output unsuitable for product use. One font/glyph fidelity defect was observed. No systematic image quality, annotations, hyperlinks, embedded font, large-file, document-size, repeated-run leak, cancellation, or process-death test was completed. Output quality cannot be generalized from two self-authored DOCX files.

## Validation record

- `flutter pub get`: completed.
- `dart format --output=none --set-exit-if-changed .`: 60 Dart files checked; no changes required.
- `flutter analyze`: passed after a file-local suppression for Flutter's deprecated Material import used by this isolated screen.
- `flutter test`: 49 tests passed.
- `flutter build apk --debug -t lib/phase5a_main.dart`: passed.
- `flutter build apk --release --split-per-abi -t lib/phase5a_main.dart`: passed for ARM64, ARMv7 and x86_64. Current artifact sizes are listed above.
- ARM64 release runtime conversion and PDFium preview were observed on the offline emulator in the earlier recorded run.
- Current-session emulator rerun was unavailable because the sandbox denied ADB daemon socket startup. Consequently this report distinguishes prior recorded emulator runs from checks not repeated in the current session.
- Explicit delete button, cancellation, memory peak profiling, clean-checkout reproducibility, complete dependency license/advisory audit, and ARMv7/x86_64 runtime are **not verified**.

## Production effort and recommendation

A production-quality Word-to-PDF integration would require a licensed release artifact, vendor confirmation of distribution rights, a maintained Android/R8 compatibility policy, bounded input/resource handling, cancellable or clearly bounded work, lifecycle-safe cleanup, robust diagnostics, file corpus expansion, font policy, visual regression coverage, and per-ABI/device acceptance. A reasonable initial engineering estimate is 2–4 weeks after license and toolchain decisions, excluding vendor/legal review and broader document-compatibility work; this is an estimate, not measured delivery data.

**REVISE.** Keep this as an isolated feasibility experiment. Reconsider adoption only after the vendor provides a supported release that passes Android verification with ordinary release shrinking, production licensing is accepted, and a larger legally sourced fidelity/security corpus validates the target Android versions and ABIs. Do not merge this experiment or start the other five conversion directions from these results.
