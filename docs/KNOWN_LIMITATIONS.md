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
- Batch compression is implemented on the existing Rust engine with automated unit coverage for sequential processing, cancellation, partial success and retry. Android picker/progress/export/history acceptance is pending. Flattening needs representative Android form/annotation fixtures and manual acceptance before preservation claims are made. Large-file cancellation, peak memory, and resource behavior are not yet characterized.
- The bundled `pdf_manipulator` Rust engine adds approximately 25.5 MB of ARM64 native code. The debug universal APK grew by about 60 MiB compared with the prior artifact. ABI-split release APKs measure 54.2 MB (ARM64), 45.5 MB (ARMv7), and 59.8 MB (x86_64). These are whole-app sizes, not the engine-only increase.

## Phase 4D acceptance additions (2026-11-30)

- Same-name output files are now reserved atomically. Same-process output directories use per-name counters; cross-isolate directory creation is not guaranteed to be exclusive.
- Initial parallel native test timeouts did not recur in six repeated post-fix parallel suite runs; the final serial suite passed all 32 tests. The original cause is unknown and native peak memory under concurrent load was not measured.
- Merge, basic organizer actions, remove, extract and partial batch compression received offline emulator checks. Other individual management screens, organizer stress at 10/50/100/200 pages, active batch cancellation, and valid transient retry remain unverified.
- Compression measurements for image-heavy, scanned, vector-heavy, already-compressed and approximately 1/10/25/50/100 MB documents remain unavailable. No peak-memory measurements were taken.
