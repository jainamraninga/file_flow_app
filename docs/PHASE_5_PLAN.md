# Phase 5 plan: Offline Office document conversions

**Status:** planning only. No Office engine has been installed, added to Gradle/pub dependencies, or integrated into FileFlow. Phase 5 implementation requires approval.

**Scope:** six distinct conversion directions. Results for one direction do not establish feasibility or fidelity for another.

## Product goal and constraints

Add on-device conversions that work without a network connection, preserve the original input, use FileFlow's existing file-selection, temporary-storage, output-allocation, preview, export, sharing, and history services, and report unsupported content honestly. Avoid introducing a cloud service or backend.

The six candidate capabilities are:

1. Word (`.doc`, `.docx`) to PDF.
2. Excel (`.xls`, `.xlsx`) to PDF.
3. PowerPoint (`.ppt`, `.pptx`) to PDF.
4. PDF to Word (`.docx`).
5. PDF to Excel (`.xlsx`).
6. PDF to PowerPoint (`.pptx`).

Each must have its own format support list, fidelity evidence, resource budget, and user-facing limitations.

## Current feasibility view

Official vendor material advertises Android libraries for Word, Excel, and PowerPoint input/output and for PDF-to-Office conversion. That establishes a candidate API surface, not acceptable output quality, offline behavior in FileFlow, or product viability. No APK-size, memory, timing, or representative fidelity measurements have been made for these libraries.

| Direction | Candidate route | Main feasibility question |
|---|---|---|
| Word → PDF | Aspose.Words for Android via Java; alternatively LibreOfficeKit embedded on Android | Pagination and layout fidelity with missing/embedded fonts, tables, headers/footers, fields, floating objects, and complex DOCX features. |
| Excel → PDF | Aspose.Cells for Android via Java; alternatively LibreOfficeKit | Printed pages, scaling, print area, hidden rows/columns, formula recalculation, charts, merged cells, and multiple sheets. |
| PowerPoint → PDF | Aspose.Slides for Android via Java; alternatively LibreOfficeKit | Master/layout resolution, custom slide dimensions, fonts, SmartArt/charts, transparency, and unsupported or animated media. PDF output is static. |
| PDF → Word | Aspose.PDF for Android via Java | Reconstructing editable paragraphs, columns, reading order, tables, headers, and image placement from fixed-layout pages. |
| PDF → Excel | Aspose.PDF for Android via Java | Detecting tables and cell boundaries, retaining values/rows/columns, distinguishing text from visual alignment, and handling scans. |
| PDF → PowerPoint | Aspose.PDF for Android via Java; Aspose.Slides also documents importing PDF pages | Whether output is editable and useful. A page-as-slide/image or shapes may preserve appearance while failing to recover the original slide structure. |

**Directionality warning:** Office-to-PDF layout engines cannot be assumed to provide PDF-to-Office semantic reconstruction. PDF is fixed-layout; conversion back to Word, Excel, or PowerPoint needs separate extraction/reconstruction algorithms and separate acceptance.

## Candidate engine review

### Aspose Android via Java product family

Aspose publishes distinct Android via Java products and guides for Words, Cells, Slides, and PDF. Its documentation describes Word-to-PDF, spreadsheet-to-PDF, slide-to-PDF, and PDF-to-DOC/Excel/PowerPoint conversions. Slides also documents importing PDF content into a presentation. The APIs run as Android Java libraries and are a plausible offline-first route to evaluate.

This is a **commercial, proprietary licensing path**, not an open-source dependency. Evaluation packages have product-specific restrictions: the documented Words trial adds a watermark and paragraph limit; PDF documents created by the PDF trial are watermarked and collection processing is limited. Obtain written confirmation of production distribution terms, per-app/mobile rights, update/support terms, evaluation limits, and whether every separate product/license is required before selecting it. Keep license material out of Git and do not build a production APK with evaluation output.

The vendor documents have not established APK size, Android peak memory, conversion latency, offline guarantees for every code path, or FileFlow-level fidelity for representative documents. Measure these in each proof of concept.

### LibreOfficeKit embedded on Android

LibreOfficeKit exposes LibreOffice functionality through C/C++ and describes document conversion plus experimental tiled rendering. LibreOffice's Android documentation describes an Android application that bundles the core as a shared library and uses a dedicated LOK thread. This is a technically credible open-source alternative for multiple office formats, but it is a substantial native integration: custom Android build/NDK work, JNI/native lifecycle, thread management, Android ABI packaging, font/resource deployment, and a large core/third-party license inventory.

LibreOffice is distributed under MPL 2.0 and includes third-party code with additional licenses; the shipped notices and obligations must be reviewed for the exact build. The official material does not give a FileFlow-sized APK increment or memory budget. Do not assume its full multi-format engine is small enough for this app.

### Apache POI and document parsing libraries

Apache POI is a Java API for reading and writing Office file structures, but a parsing/object-model library alone is not a paginated Word/Excel/PowerPoint renderer. It is not a drop-in Office-to-PDF converter. A custom renderer would still need to implement layout, fonts, charts, tables, images, and page breaking; that work is outside a first Phase 5 path. Reconsider only for narrowly defined structured extraction after a separate feasibility review.

### Existing FileFlow and Android APIs

The existing pdfrx/PDFium viewer renders PDFs but does not convert Office documents. Android system printing or document viewers cannot be treated as an offline conversion engine that FileFlow controls. Keep current PDF manipulation on its existing Rust engine; do not introduce a second PDF editing engine as a side effect of Office conversion.

## Flutter and Android integration options

1. **Preferred first experiment for Java SDKs:** a small Android Kotlin/Java plugin behind a Flutter `MethodChannel`. Pass a private input path and output path, run blocking conversion away from the UI thread, and return structured progress/result/error events. Flutter's official platform-channel design uses asynchronous messages and documents Android Kotlin/Java as host languages.
2. **Native C/C++ engine:** wrap LibreOfficeKit with a narrow JNI layer and call it from the Android host side. Flutter can use platform channels to start/cancel/report work. Direct Dart FFI is possible in principle but should be chosen only if native object lifetime, threading, callbacks, and Android ABI loading remain simpler and safer than a channel plugin.
3. Reuse storage and history services at the Dart boundary. Copy SAF-granted input into app-controlled temporary storage only when the selected engine requires filesystem paths; retain the source and publish output only after validation. Delete all temporary files and dispose native document state on success, error, and cancellation.
4. Do not send document content over the network. The offline acceptance run must occur after build-time dependencies are available and with emulator networking disabled.

## Cross-cutting layout and fidelity risks

- **Fonts:** font substitution changes line wrapping, pagination, table height, and slide layout. Android system fonts are not a complete Office font set. Determine whether fonts can be bundled legally, whether embedded fonts are honored, and how substitutions are surfaced.
- **Word:** headers/footers, footnotes, section breaks, page fields, tables, text boxes, floating images, tracked changes, shapes, SmartArt, and complex scripts can reflow.
- **Excel:** formulas may need recalculation; cached values can be stale. Print area, page breaks, scaling, repeated rows, hidden content, charts, pivot tables, and merged cells alter output. Multiple worksheets may become many pages or one workbook sheet per page range.
- **PowerPoint:** custom page size, masters, theme fonts, grouping, transparency, SVG, charts, equations, SmartArt, audio/video, transitions, and animations may render differently or become static/unsupported.
- **PDF to editable Office:** reading order, hyphenation, line grouping, tables, columns, charts, vector artwork, and scanned pages are ambiguous. Rasterizing a PDF page to preserve appearance does not create a genuinely editable Word/Excel/PowerPoint document. Scanned-document OCR is a separate capability and is not implied by PDF conversion support.
- **Fidelity reporting:** compare rendered source/output pages with controlled fixtures; check fonts, page/slide counts, dimensions, line wraps, table cells, charts, links, hidden slides/sheets, and editability. State when output is appearance-oriented rather than semantically reconstructed.

## Licensing, security, package size, and runtime cost

- Complete a license and notice inventory before adopting any engine. For proprietary SDKs, have the owner review vendor terms and ongoing cost. For LibreOfficeKit, enumerate every bundled library, license, notice, and source-offer obligation for the exact Android build.
- Review current dependency advisories and the engine's update cadence before each adoption decision. Office and PDF files are untrusted inputs; test malformed ZIP/XML/PDF structures, decompression bombs, oversized images, external relationships, and resource exhaustion. Disable external resource/network retrieval unless a specific feature requires it.
- Measure debug and split release APK sizes on a clean baseline for each ABI. Compare the full installed package and the incremental engine contribution. Do not extrapolate from the size of a Maven artifact or host library.
- Measure wall time, Java/native heap, total process PSS/RSS, temporary storage, peak page/slide count, and cancellation cleanup on ARM64 first. Use multiple files with varied complexity; a small sample is not a peak-memory guarantee.
- Run ABI checks for ARM64, ARMv7, and x86_64 before packaging; do not silently remove an ABI supported by the current app.

## Recommended implementation order

This is a sequence for independent feasibility gates, not an assumption that a selected engine will handle all six directions:

1. DOCX → PDF: validate the most familiar fixed-layout conversion and font/table/page flow with a dedicated Words proof of concept.
2. XLSX → PDF: separate proof for print layout, formula values, scaling, multi-sheet workbooks, and charts.
3. PPTX → PDF: separate proof for slide masters, fonts, vector artwork, charts, and media fallback.
4. PDF → DOCX: test editable text flow and page geometry; compare semantic editability against visual preservation.
5. PDF → XLSX: use real digitally generated tables and scans as separate cases; do not report a table extraction pass based on ordinary text extraction.
6. PDF → PPTX: distinguish page-image/shape import from reconstructed editable slide objects and make that distinction visible to users.

Each direction may be accepted, narrowed, deferred, or rejected independently. If one engine cannot meet quality or licensing requirements, do not force a common engine abstraction across all directions.

## Proof-of-concept gate (approval required before coding)

For each approved direction, create an isolated branch and minimal sample app/module. Do not add an engine to `main` or the production dependency set during evaluation.

### Fixture corpus

Use legally obtained, locally stored files with recorded provenance and hashes. Include small, medium, and realistically complex samples rather than only generated toy documents:

- Word: text, headings, long tables, section breaks, headers/footers, footnotes, floating images, mixed page sizes, embedded/common and missing fonts, and a complex-script sample.
- Excel: formulas with cached values, multiple sheets, print areas/page breaks, wide/tall sheets, merged cells, hidden rows/columns, charts, images, and large data ranges.
- PowerPoint: standard/custom slide sizes, masters, tables, charts, grouped/vector shapes, transparency, embedded media, and substituted fonts.
- PDF→Office: born-digital text, multi-column layouts, vector/tables, mixed page sizes, and a separate scanned/OCR candidate. Include tagged/complex PDFs only as explicit fidelity probes.

### Required measurements and checks

- Run with emulator networking disabled; record Android API, ABI, page size, device configuration, engine version, and build flags.
- Verify input immutability by hash and output creation in a new reserved path.
- Record success/failure diagnostics, time, memory samples/peaks with method, temporary disk use, APK size by ABI, and cleanup on success, error, and cancellation.
- Render before/after using a fixed renderer and compare page/slide dimensions, counts, text readability, fonts, tables, charts, images, page breaks, and visible missing content. PDF-to-Office also needs an editability/reconstruction check, not only a render comparison.
- Test malformed, encrypted/password-protected where supported, large, and resource-heavy inputs. Do not report unsupported inputs as successful conversions.
- Test compatibility with FileFlow's current PDF viewer for generated PDFs.
- Verify all licenses, notices, transitive dependencies, security advisories, ABI coverage, clean-checkout reproducibility, and update process.
- Publish a per-direction decision report with actual results and untested cases. Adopt no engine until the evidence and licensing review are approved.

## Open decisions

- Which licensed/proprietary engine, if any, is acceptable for distribution and ongoing product cost?
- Is a large multi-format LibreOfficeKit integration worth the Android binary, ABI, thread, and license-notice burden?
- For PDF-to-Office, should the product prioritize editable reconstruction or appearance-preserving page placement? These goals can conflict.
- Which historical Office formats (`.doc`, `.xls`, `.ppt`) must be supported in addition to OOXML?
- What minimum Android memory/device class and maximum input size should define support?
- Should each format ship as a separate optional module or as one shared engine package, based on measured size and maintenance costs?

## Sources

- [LibreOfficeKit overview and integration API](https://docs.libreoffice.org/libreofficekit.html)
- [LibreOffice Android architecture and shared library](https://docs.libreoffice.org/android.html)
- [LibreOffice license and third-party notices](https://api.libreoffice.org/share/readme/LICENSE.html)
- [Aspose.Words for Android via Java feature support](https://docs.aspose.com/words/java/aspose-words-for-android-via-java-features/)
- [Aspose.Words licensing and evaluation limits](https://docs.aspose.com/words/java/licensing/)
- [Aspose.Cells Android via Java overview](https://docs.aspose.com/cells/androidjava/)
- [Aspose.Cells Android feature support, including PDF](https://docs.aspose.com/cells/java/aspose-cells-for-android-via-java-features/)
- [Aspose.Slides for Android via Java](https://docs.aspose.com/slides/androidjava/)
- [Aspose.PDF Android conversion support](https://docs.aspose.com/pdf/androidjava/converting/)
- [Aspose.PDF Android licensing and trial limitations](https://docs.aspose.com/pdf/androidjava/licensing/)
- [Flutter platform channels](https://docs.flutter.dev/platform-integration/platform-channels)
