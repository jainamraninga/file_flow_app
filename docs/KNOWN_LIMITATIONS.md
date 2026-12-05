# Known limitations

## Phase 6D.4.2 acceptance evidence (2026-12-05)

- A generated fixture corpus and Flutter `integration_test` now exercise deterministic editor imports without coordinates. Android ARM64 integration coverage passed for semi-transparent and fully transparent PNG stamps, JPEG import, resize/aspect ratio, boundary clamping, opacity, deletion, undo/redo, drawing, all-page text watermark preview/export, PDFium reopening, searchable source text, page dimensions, output annotations, one History record, and unchanged source SHA-256.
- The automated editor route uses an injectable `@visibleForTesting` controller to bypass Android's system picker. It is not provided by production routes. A separate production ARM64 release smoke passed actual PDF and PNG picker selection, image resize/opacity/export, text watermark preview/export, PDFium reopen and History offline. Share-sheet acceptance remains untested.
- The watermark preview test exposed and fixed a dialog controller lifetime defect: `Navigator.push` returned before the reverse transition completed. The dialog now waits for route completion before disposing its text controllers.
- The fixture corpus records exact size and SHA-256 for synthetic PDFs/images, including mixed page sizes, `/Rotate` values, forms/annotations, password protection, JPEG EXIF 1–8, alpha PNGs, malformed data and a generated-on-demand oversized image. Fixtures contain no personal content.
- Android build identity and sampled-PSS scripts were added. A PSS sample is a periodic observation, not a peak-memory measurement. The release APK was installed and launched; the clean-commit identity is captured in `ANDROID_RELEASE_ACCEPTANCE_IDENTITY.json`.

## Phase 6D.4 text watermark (2026-12-05)

- The feature branch now creates foreground PDF `/Watermark` annotations with a Helvetica appearance stream. This is not ordinary page-content text and automated extraction does not find the watermark string. It is not claimed to be searchable or selectable text.
- The Dart bridge does not transmit `PdfWatermarkStyle.fontName`; Helvetica is the only exposed font. Basic Latin single-line text is accepted; Unicode scripts, custom fonts, and multiline text are rejected.
- Current-page, all-page, and custom page ranges are implemented with duplicate page numbers coalesced. Automated offline ARM64 integration passed all-page 20-page export and current-page scope; the production release smoke verified a current-page preview/apply/save and PDFium reopen. On-device undo/redo, share-sheet, cancellation timing, and process memory remain unverified.
- The engine's background watermark path is not exposed. Image watermarks are gated on the outstanding image insertion/device acceptance and are not implemented. See `PHASE_6D4_IMPLEMENTATION.md`.
- A production ARM64 release smoke on build 8017 verified an offline current-page text-watermark preview, export, PDFium reopen, and History. A single current-page workflow does not replace broad preset/page-range/rotation device coverage. Automated tests cover presets/ranges and mixed dimensions; rotated-page visual alignment is verified by Android integration on the asymmetric image scenario, not by the release text-watermark smoke.
- Foreground `/Watermark` annotations are not permanent or tamper-proof. External PDF software that supports annotation editing can remove or change them; no external editor was tested. Rewriting may invalidate a digital signature.

## Phase 6D visual text addition (2026-12-04)

- Added text persists as a raster-backed Stamp annotation, not selectable/searchable text, vector page content, or a FreeText annotation. It cannot be edited as text after export.
- The current editor adds styled visual text with page-tap placement and shared undo/redo. Text object editing/movement/resize is available on the Phase 6D feature branch; arbitrary object rotation remains unavailable. Image insertion is implemented on that branch but still has unverified runtime cases; watermarks and numbering are unavailable.
- Text rendering uses Flutter's local font fallback. Hindi/Gujarati rendering has not been checked. Rotated-page and mixed-size page placement has not been visually accepted.
- Multi-line selection in the earlier Select Text tool was attempted on release but did not expand beyond a word; it remains unverified. See `PHASE_6D_IMPLEMENTATION.md`.

## Phase 6B drawing editor (2026-12-04)

- Freehand marks are raster-backed `/Stamp` annotations. Color, width, and opacity are captured per stroke; the strokes do not become editable vector Ink or semantic highlight, underline, or strikeout annotations.
- The generated automated fixture retained a Stamp, highlight, hyperlink annotation entry, form field, page text, and 90° rotation. Link destination actions were not independently parsed. This does not establish preservation of all annotation types, fields, attachments, tagged structure, XFA, or vendor-specific PDF features.
- The editor refuses PDFs that the engine identifies as encrypted. Password-protected file opening and decryption are unsupported. A password-encrypted fixture was not available for this validation.
- The editor warns when digital signatures are detected. Rewriting may invalidate their cryptographic signatures; no signed certificate fixture was tested, and no preservation claim is made.
- Annotation appearance targets 3 pixels per PDF point, capped at 4096 pixels per dimension and 16 megapixels per stroke image. Larger regions are rendered at lower effective resolution. Aggregate memory for many strokes is not profiled.
- Erase applies only to pending session strokes on the touched page. It does not remove original PDF content or pre-existing annotations. Undo history is in-memory and bounded to 100 actions.
- Pan/zoom and drawing use explicit modes so pointer gestures are not interpreted as both navigation and marks. Offline ARM64 emulator acceptance verified zoom, 90°/180°/270° rotated-page alignment, stroke erase/undo/redo, clear/undo/redo, PDFium preview, document-picker save, share-sheet opening, history, and an unchanged input hash. The encrypted-input viewer error and signed-fixture limits are in `PHASE_6C_IMPLEMENTATION.md`.
- Android runtime coverage is limited to the available ARM64 emulator; building ARMv7 and x86_64 artifacts is not runtime verification.

## Phase 6C capability review (2026-12-04)

- The installed viewer exposes text-selection APIs, character rectangles, selection ranges/handles, and copy operations, but FileFlow has not added a dedicated selection workflow to its editor.
- The current `pdf_manipulator` writer can create Highlight/Underline/StrikeOut markup only when writing new text with `PdfBuilder`; it cannot attach those native markup subtypes or explicit QuadPoints to existing page text during rewrite. Annotation-reading support is not annotation-writing support. FileFlow does not enable a raster Stamp fallback for text markup.
- Password-protected input was selected in the Android editor. The pdfrx viewer displayed an uncaught-looking raw `PdfException` and stack trace instead of a concise error. Export-time encrypted-file rejection was not reached. Treat encrypted opening as a user-facing error handling defect pending a focused fix.
- A real certificate-backed signed fixture was not available, so the digital-signature warning was not exercised on-device. Signature preservation is not promised.
- Follow-up 180°/270° drawing/export/PDFium preview and Android share-sheet checks passed for the noted local fixture; this is narrow manual evidence, not broad device or document coverage. Exact results are in `PHASE_6C_IMPLEMENTATION.md`.

## Phase 6C.1 editor reliability (2026-12-04)

- The drawing editor now offers text selection and copying through pdfrx's viewer delegate. Selection depends on the PDF having a usable text layer; scanned/image-only content cannot be selected and OCR is not implemented.
- Password-protected/encrypted PDFs cannot be edited. The editor rejects them before viewer setup and explains the limitation. Empty/malformed preflight has automated coverage; the malformed error/recovery UI was also verified on the emulator. Broad corruption variants and all Android storage providers were not manually exercised.
- Selection and copying are separate from persisted markup. Native Highlight, Underline, StrikeOut, and text-note annotations remain unavailable; drawn marks continue to export as raster-backed PDF Stamp appearances.
- Offline ARM64 emulator validation confirmed a word selection with handles, preview text, copy confirmation and Android clipboard overlay; selection-to-drawing mode transition preserved the pending stroke; image-only page messaging; encrypted and malformed-PDF friendly rejection with recovery; a word selection on a 90° rotated page; and new-file export/PDFium preview. Multi-line selection remains unverified in this milestone.

## Phase 6D.2 text object editing

- Added text exports as bounded raster-backed Stamp appearances. The appearance is not searchable, selectable, or editable after export; no native FreeText text writer is available in the current engine path.
- Text layout depends on Flutter/platform fonts. Hindi, Gujarati, emoji and other symbol/script shaping require visual device checks and are not guaranteed. Long text may clip if the selected bounds are too small.
- Text-object rotation is deferred because the current image-stamp API does not expose a verified appearance transform. Structural stamp output and stored page rotation are covered at page rotations 0/90/180/270; visual preview-to-export alignment on rotated pages must not be claimed unless the release device comparison is performed.
- Select Object mode disables direct viewer pan/zoom gestures while active. Users can switch to Pan and Zoom mode or use the zoom controls. The object selection workflow only targets pending FileFlow text objects, not pre-existing PDF text or annotations.

## Phase 6D.3 image insertion (2026-12-04)

- Local PNG/JPEG image import, preview, page placement, selection, movement, aspect-locked resize, opacity, delete, undo/redo and new-file Stamp export are implemented on `feature/phase-6a-pdf-editor`. Image bytes are copied into a session-owned temporary directory; undo snapshots contain only a path and small metadata. Assets are removed when the session closes or a successful export completes.
- Validation limits are 12 MiB per compressed file, 8 megapixels per image, 48 MiB combined imported bytes, and a conservative 64 MiB estimate for cumulative decoded RGBA pixel data. Format and dimensions are inspected before full decode. Oversized images are rejected; automatic downsampling is not implemented. This estimate does not measure transient native/PDFium peak memory.
- EXIF-oriented JPEGs are normalized to pixel orientation through the existing `image` package, requiring decode/re-encode at quality 95. EXIF 1–8 normalization and dimensions passed host/integration checks; release picker import of EXIF JPEG was not tested. PNG alpha was pixel-checked in Android integration; the release smoke imported a semitransparent PNG through the real picker.
- Images are visual PDF Stamp annotations with opacity. They do not become editable original page images. Rotation and replacement are not offered. The image overlay is painted above pending text, which defines image as the topmost selectable object in overlap; cross-type stack reordering is not offered. Rotated-page placement passed the Android integration render comparison. Mixed-size and multi-image process-memory stress remain unverified.
- A final offline ARM64 release interaction added a local PNG through the photo picker, changed opacity, resized with the 1.50 aspect ratio lock, exported and reopened in PDFium, and saved through Android SAF. A subsequent release run applied a current-page text watermark, saved, reopened in PDFium, and showed a History entry. The input PDF SHA-256 remained unchanged. Share-sheet was not opened in these final runs.

Phase 5 Office conversion work is deferred. No Office conversion engine experiment is active.

## Phase 4I release-candidate status (2026-12-03)

The 100-page release build was inspected on an offline ARM64/API 37 emulator. Drag handles are omitted above 50 pages and the UI displays the exact-position alternative. Exact-position movement was exercised on a numbered 50-page fixture with three middle-page moves, three undos, and three redos; exported final and restored PDFs were independently checked across all 50 page markers. Long-distance drag remains intentionally unavailable above the cutoff.

Compression quality was compared with PDFium on one Library of Congress photograph and one page from a Library of Congress scan, three runs per preset. This corpus is intentionally small: it does not cover 1–100 MB tiers, forms/annotations, many camera/scan variants, or cross-device quality. Extreme compression reduced the test photo substantially and made fine coast/tree textures visibly softer. Always inspect an output important to you; no fixed reduction or quality is guaranteed. See `COMPRESSION_BENCHMARKS.md`.

Release batch cancellation was observed at the next queued-document boundary: two earlier files completed; the queued 100 MB file was marked Cancelled before input/native stages, its hash remained unchanged, and no output was created. This confirms cooperative boundary cancellation and cleanup, not interruption during a native compression call. Successful retry after an injected transient failure was verified only in the isolated development target, not by injecting faults in the production release build.

The qpdf experiment remains deferred and isolated; no qpdf plugin, native library, dependency, or Repair PDF production tool is present. Phase 5 remains unstarted.

## Post-merge release status (2026-12-03)

Phase 4 is complete for the bounded approved scope and merged to `main`. Post-merge ARM64 release smoke confirmed text-to-PDF, compression preview/save/history, split, exact-position organizer move with undo/redo, insertion, and two-file batch compression/save. The separate development retry target also passed; retry injection is absent from production. The 100 MB queued-boundary cancellation and full 50-page multi-edit sequence evidence were collected before merge on the same release source and were not rerun post-merge.

These acceptance results do not close the following limits: no drag handle is available beyond 50 pages; native interruption during a Rust call is not guaranteed; no synchronized Android peak-memory profile or requested broad 1/10/25/50/100 MB matrix is available; the real photo/scan quality comparison is a small one-page corpus; forms, annotations and other complex PDF structures are not comprehensively validated; and the 524,477 ms timing remains unreproduced with unknown cause. qpdf and Repair PDF remain deferred. No Phase 5 conversion engine has been added.

- The offline Android proof screen checks each structural operation individually. The user-facing merge picker, preview and save flow also passed; the other operation-specific screen controls have integration coverage but have not each been manually clicked through.
- Text PDF generation currently uses standard PDF fonts. Their Unicode coverage is limited; some scripts, symbols, and emoji may not render. The UI discloses this before conversion.
- PDF-to-image output resolution affects memory and file size; very large source PDFs or high DPI settings may require substantial device memory.
- The six Phase 2 converters and Phase 1 picker have been manually exercised on one Android emulator with network access disabled. Broader physical-device and Android-version coverage remains pending.
- History deletion removes only the database record; it does not delete the corresponding output file. Users can remove files using Android Files.
- Debug and ABI-split release APKs have been built and measured; debug size is not representative of a release install.
- Structural PDF rewrites preserve selectable text, vector content, page boxes, ordering, and rotation in the tested fixture. A full rewrite can invalidate digital signatures; forms, annotations, bookmarks, embedded files, tagged PDF accessibility, encryption, and unusual vendor extensions have not been validated for preservation. Password-protected PDFs are currently reported as unsupported.
- Phase 4I added a three-repeat, four-preset PDFium comparison on one real LOC photograph and one real scanned page, each under 1 MB. The host-side check does not measure Android compression memory, and does not cover the 1/10/25/50/100 MB tiers, forms/annotations, signatures, or broader image/scan variations. Do not infer expected savings or memory needs from this small corpus.
- Compression uses tested engine presets; custom resolution/quality controls are not exposed. Unsupported image encodings, color models, and masks may be skipped. The UI does not yet present the engine's per-image skip report.
- `pdf_manipulator` internally reconstructs some damaged xref data while opening, but provides no public repair diagnostics or dedicated recovery API. FileFlow does not expose Repair PDF or promise recovery. Structural validation here means the engine can reopen output and the app's checks match page count, dimensions and extracted text; it is not a full ISO conformance validator.
- Analysis reports only fields the engine exposes through its public API. It does not currently provide bookmark counts, full font inventory, exact object-level diagnostics, or a reliable structural validity verdict. Embedded-image counting is limited to images extractable by the engine.
- Metadata removal targets metadata supported by the engine sanitizer; this is not secure redaction, anonymization, or removal of attachments/old revisions. Digital signatures can be invalidated by rewrites.
- Batch compression is implemented on the existing Rust engine with automated unit coverage for sequential processing, cancellation, partial success and retry. Offline release batch processing, Save All, History, and cancellation of a queued 100 MB item at the next document boundary were observed. This does not show native mid-call interruption. Android peak memory and form/annotation flattening preservation remain uncharacterized. The historical 524,477 ms reading remains unreproduced with unknown cause.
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
