# PDF engine capabilities

Audited from the installed `pdf_manipulator` 6.0.0 public Dart API and vendored `pdf_oxide` source. This matrix describes APIs present in that version; app exposure and validation are called out separately. No second PDF engine was added.

| Capability | Engine status | FileFlow use / limit |
|---|---|---|
| PDF stream compression | Supported | Full save recompresses eligible unfiltered/Flate streams only when smaller. Used by Compress PDF. |
| Embedded image inspection/replacement | Supported with limits | `reduceImages` visits page content and Form XObjects; image policies rewrite supported objects. Inline images, pattern streams, and annotation appearance streams are not covered. |
| Image downsampling | Supported | Policy uses effective placement PPI and threshold; never lowers below the placement's need. Unsupported filters, JPX/JBIG2, some masks/color models are skipped. |
| Resource deduplication | Supported with limits | Full save can merge identical image XObjects, ICC profiles, and embedded fonts. |
| Unused object removal | Supported | Full save garbage collection and page resource pruning remove unreachable objects and unused resource dictionary entries. |
| Object stream optimization | Supported | Full save packs objects into object streams and writes an xref stream by default. |
| Cross-reference rebuilding | Supported on full save | Full rewrite emits a fresh xref structure. Parser can reconstruct some malformed xrefs internally, but does not expose repair diagnostics. |
| PDF structure validation | Partial | Engine can parse/reopen and validate PDF/A or PDF/UA conformance. These are not generic structural-health reports. FileFlow compares page count, dimensions, and extracted text after optimization. |
| Metadata removal | Supported with limits | `sanitize(stripMetadata: true)` is wired. Standard metadata is inspectable. XMP removal has not been independently fixture-verified in FileFlow. This is not secure redaction. |
| Form flattening | Supported | `flattenForms`; output is non-editable. FileFlow exposes it, but Android form fixture acceptance remains pending. |
| Annotation flattening | Supported | `flattenAnnotations`; FileFlow exposes it, but representative annotation fixture acceptance remains pending. |
| Damaged document recovery | Partial/internal only | Engine open may reconstruct xref tables or tolerate some damage. No public repair action, issue list, recovered-page report, or guarantee is available, so FileFlow exposes no Repair PDF. |
| Linearization / fast web view | Unsupported in the audited public API | Not exposed. |
| Native extension | Existing engine only | Rust `pdf_oxide` already ships for Android ARM64, ARMv7, and x86_64. No qpdf or other engine added. |

## Save behavior and fidelity

The engine's `compress` operation applies `PdfImagePolicy`, then a full save with stream compression, duplicate-resource merging, resource pruning, and garbage collection. It emits the original bytes if its compressed candidate is not smaller. Lossless image mode avoids intentional lossy re-encoding/downsampling. The quality presets may re-encode or downsample eligible images; unsupported resources are kept.

FileFlow writes to a new collision-safe private output. It reopens the result and checks page count, dimensions, and per-page extracted text against the input. These checks do not prove preservation of forms, annotations, links, bookmarks, attachments, signatures, accessibility tags, colors, or all PDF constructs. Rewriting can invalidate digital signatures.

## Licensing and size

No dependency was introduced for Phase 4. `pdf_manipulator` is MIT; vendored `pdf_oxide` is MIT OR Apache-2.0. Audit transitive native crate license notices and ship required notices before distributing. The existing engine's ARM64 native library is 25,496,776 bytes. Phase 4 incremental APK size has not yet been measured; the current code adds no native library.

## Additional engine evaluation: qpdf

qpdf is a possible separate path for stronger structural checking, cross-reference recovery, and linearization. Its official CLI documentation says `--check` checks syntax/streams and attempts recovery for some errors; recoverable corruption is not universal, and warnings/errors remain important. It provides `--linearize` and an image optimization option that recompresses eligible images with DCT when smaller; that option is not arbitrary DPI downsampling. See [qpdf CLI documentation](https://qpdf.readthedocs.io/en/latest/cli.html), [linearization documentation](https://qpdf.readthedocs.io/en/stable/linearization.html), and [qpdf releases](https://github.com/qpdf/qpdf/releases).

The isolated Android proof of concept is documented in [QPDF_ANDROID_POC.md](QPDF_ANDROID_POC.md), [QPDF_REPAIR_TEST_RESULTS.md](QPDF_REPAIR_TEST_RESULTS.md), and [QPDF_SIZE_AND_MEMORY.md](QPDF_SIZE_AND_MEMORY.md). It built qpdf 12.4.2 from checksum-pinned source for ARM64, ARMv7, and x86_64. ARM64 ran on an emulator; the other ABIs were compile/package verified only. qpdf reported and recovered two controlled xref-damage cases; the existing Rust API opened those files without exposing diagnostics. A truncated input was not accepted as repaired because strict output revalidation found a missing trailer `/Size`. The isolated release APK delta was measured at roughly 2.07 MB ARMv7, 3.09 MB ARM64, and 3.25 MB x86_64. These results show a potential diagnostics/recovery benefit but limited fixture coverage and a custom native bridge/build burden. qpdf remains POC-only: it is not a production dependency and Repair PDF is not in the catalogue. Phase 4 is still incomplete. Sources: [qpdf build instructions](https://qpdf.readthedocs.io/en/stable/installation.html), [license](https://qpdf.sourceforge.io/), [memory model](https://qpdf.readthedocs.io/en/latest/json.html).

## Phase 4D validation status (2026-11-30)

The output reservation change is covered by concurrent collision tests, including two overlapping real compression calls. Final analyzer and all 32 serial tests passed; six post-fix default-parallel runs also passed. This does not establish native peak-memory limits under large parallel input. Android manual management acceptance is partial; see `MANUAL_ACCEPTANCE_REPORT.md`. No qpdf production dependency was added; its final status remains REVISE and isolated.
