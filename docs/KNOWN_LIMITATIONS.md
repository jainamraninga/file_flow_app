# Known limitations

- The offline Android proof screen checks each structural operation individually. The user-facing merge picker, preview and save flow also passed; the other operation-specific screen controls have integration coverage but have not each been manually clicked through.
- Text PDF generation currently uses standard PDF fonts. Their Unicode coverage is limited; some scripts, symbols, and emoji may not render. The UI discloses this before conversion.
- PDF-to-image output resolution affects memory and file size; very large source PDFs or high DPI settings may require substantial device memory.
- The six Phase 2 converters and Phase 1 picker have been manually exercised on one Android emulator with network access disabled. Broader physical-device and Android-version coverage remains pending.
- History deletion removes only the database record; it does not delete the corresponding output file. Users can remove files using Android Files.
- Debug and ABI-split release APKs have been built and measured; debug size is not representative of a release install.
- Structural PDF rewrites preserve selectable text, vector content, page boxes, ordering, and rotation in the tested fixture. A full rewrite can invalidate digital signatures; forms, annotations, bookmarks, embedded files, tagged PDF accessibility, encryption, and unusual vendor extensions have not been validated for preservation. Password-protected PDFs are currently reported as unsupported.
- Phase 4 compression has only been measured on one small, four-page text/vector emulator fixture. Image-heavy and scanned PDFs, annotations/forms/signatures, and 1–100 MB documents have not been benchmarked on Android. Do not infer expected savings or memory needs from that small sample.
- Compression uses tested engine presets; custom resolution/quality controls are not exposed. Unsupported image encodings, color models, and masks may be skipped. The UI does not yet present the engine's per-image skip report.
- `pdf_manipulator` internally reconstructs some damaged xref data while opening, but provides no public repair diagnostics or dedicated recovery API. FileFlow does not expose Repair PDF or promise recovery. Structural validation here means the engine can reopen output and the app's checks match page count, dimensions and extracted text; it is not a full ISO conformance validator.
- Analysis reports only fields the engine exposes through its public API. It does not currently provide bookmark counts, full font inventory, exact object-level diagnostics, or a reliable structural validity verdict. Embedded-image counting is limited to images extractable by the engine.
- Metadata removal targets metadata supported by the engine sanitizer; this is not secure redaction, anonymization, or removal of attachments/old revisions. Digital signatures can be invalidated by rewrites.
- Batch compression is implemented on the existing Rust engine with automated unit coverage for sequential processing, cancellation, partial success and retry. Android batch selection and completion were exercised, but active cancellation was not accepted and one repeated 200-page compression duration was an unexplained 524,477 ms outlier. Large-file cancellation, peak memory, visual quality, and resource behavior remain uncharacterized. Flattening still needs representative Android form/annotation fixtures before preservation claims are made.
- The bundled `pdf_manipulator` Rust engine adds approximately 25.5 MB of ARM64 native code. The debug universal APK grew by about 60 MiB compared with the prior artifact. ABI-split release APKs measure 54.2 MB (ARM64), 45.5 MB (ARMv7), and 59.8 MB (x86_64). These are whole-app sizes, not the engine-only increase.

## Phase 4E acceptance additions (2026-12-01)

- Same-name output files are now reserved atomically. Same-process output directories use per-name counters; cross-isolate directory creation is not guaranteed to be exclusive.
- Initial parallel native test timeouts did not recur in six repeated post-fix parallel suite runs; the final serial suite passed all 32 tests. The original cause is unknown and native peak memory under concurrent load was not measured.
- Split, Rotate, Insert, Merge, Remove, Extract, basic organizer duplicate/undo/redo, and batch compression received offline emulator checks. Insert Pages failed with a generic PDF creation error; drag reorder did not produce a verifiable order change. Batch active cancellation and valid transient retry remain unverified.
- Synthetic organizer first-row exposure and 200-page scroll/output measurements are in `PDF_ORGANIZER_STRESS_TESTS.md`. No frame-time or peak-memory measurements were taken.
- The required 1/10/25/50/100 MB compression matrix across document classes and presets remains unavailable. The one repeated small synthetic Recommended run included an unexplained 524,477 ms duration outlier. No image-quality comparison was performed.
- Repair PDF and permanent qpdf integration are deferred. qpdf is not part of this branch's dependencies or production tools.

## Phase 4F update (2026-12-02)

- The Insert Pages secondary-source lifetime defect is fixed and passed the exact 10+50-page offline emulator case and a 50-page image/text/vector regression. The operation retains borrowed file readers until native rewrite completion; it does not load the whole secondary PDF into memory.
- The organizer drag handle is now an explicit drag-start target. One first-to-seventh Android reorder was verified through the exported PDF, including selectable text, page dimensions, undo and redo. Other drag paths and 200-page UI reordering still need manual acceptance.
- Compression elapsed time now uses monotonic `Stopwatch`; instrumentation logs stage durations in debug builds. The old 524,477 ms event remains unexplained until a controlled Android repeat is completed.
- Active batch cancellation on Android, valid retry, repeated batch timing/memory, representative 1/10/25/50/100 MB compression across content classes/presets, and visual quality comparison remain release blockers. No performance or quality claims are extrapolated from the tiny synthetic benchmark.

## Phase 4G acceptance gaps (2026-12-02)

- Batch cancellation on Android is accepted at the workflow level around the native stage (completed outputs and source retained; no cancelled output published); a mid-native-call interrupt is not demonstrated. Cancellation remains cooperative at native task boundaries.
- Android retry after a recoverable/transient processing failure remains unverified. Automated state tests do not establish picker, UI, or history behavior on device.
- The 200-page organizer drag did not achieve last-to-first; the exported marker sequence placed the source last page at position 186. Repeated middle moves and multi-step undo/redo on device remain unverified.
- Compression harness memory readings are periodic host-process RSS samples, not native peak memory; it does not perform PDFium visual comparisons or test form/annotation/link/signature preservation. No representative Phase 4G fixture matrix was run.
- The historical 524,477 ms reading remains unexplained and unreproduced: “Unreproduced historical timing anomaly; root cause unknown.”
