# Compression benchmarks

Measurements below are from the Android ARM64 emulator with Wi-Fi and mobile data disabled. These are observations of the listed fixture only, not a general performance or savings estimate.

| Fixture / preset | Input | Output | Change | Duration | Pages | Validation |
|---|---:|---:|---:|---:|---:|---|
| Four-page text/vector structural proof, duplicate/reorder rewrite | 3,017 B | 2,127 B | 890 B smaller | 38 ms observed on the latest run (prior runs: 14–34 ms) | 4 | Engine reopened; selectable text and page geometry/order/rotation checked; PDFium rendered vector artwork. |
| Same four-page text/vector PDF, Recommended image/structure compression | 2,127 B | 2,124 B | 3 B smaller (0.14%) | 0.1 s, as shown in the result UI | 4 | FileFlow reopened it, checked page count/dimensions/selectable text, and displayed it in PDFium. |

The compression fixture is a tiny PDF generated for the engine proof; it contains selectable text and vector rectangles, not representative scans or photographs. No claim is made about image-heavy PDFs.

The compression result initially displayed the saving rounded up to kilobytes. This was corrected to report exact saved bytes and a one-decimal percentage; the recorded 3-byte difference is 0.14% of the original 2,127 bytes.

## Coverage still needed

Not measured: text-only production documents, vector-heavy larger files, image-heavy/scanned/mixed PDFs, already compressed PDFs, annotations, forms, 1/10/25/50/100 MB files, peak memory, or repeated/cancelled large compressions. No peak-memory instrumentation was available in this run. Compression may yield no savings; the engine retains the source bytes when its candidate is not smaller. Lossy presets can reduce image quality; lossless mode should preserve source image samples where supported.

## Phase 4C batch feature status

Batch compression now reuses the existing Rust compression service and shared presets, processes files sequentially, tracks per-file and overall state, supports cancellation, retains successful files after partial failure, retries failed/cancelled files, adds one history record per completed output, and exports successful outputs individually. Automated tests cover sequential execution, partial success/retry, preserving earlier successes, and cancel/resume. Android picker, progress, SAF export, and history flows still need emulator acceptance. These feature checks do not replace the missing corpus benchmarks above.

No 1/10/25/50/100 MB benchmark result is claimed in this revision. The only recorded optimization result remains the tiny 2,127-byte four-page text/vector fixture described above.

## Phase 4D emulator observation (2026-11-30)

With Wi-Fi and mobile data disabled, the batch screen selected two local documents with one shared Recommended preset. The app completed the valid four-page document and reported a qpdf-generated malformed fixture as failed (`PdfCorrupted`); the status showed 2 selected, 1 complete, 1 failed. Export reported “Saved 1 of 1 PDFs” and a compression history row appeared. The valid batch result was about 2.2 KB and the UI reported 32 ms. This is a single small-file UI observation, not a benchmark point for the 1 MB tier. Cancellation during active processing was not manually exercised.

The requested content × size matrix (text, image-heavy, scanned, vector-heavy, already-compressed × approximately 1/10/25/50/100 MB) remains **not run**. No performance, memory, or output-quality conclusions should be drawn for those classes. No peak-memory profiler was attached to the app run.
