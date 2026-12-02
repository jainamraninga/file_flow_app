# Compression benchmarks

Date: 2026-12-01. All measurements below came from the offline Android ARM64 API 37 emulator, unless noted. Inputs were synthetic functional fixtures, not representative customer documents.

## Phase 4F timing correction (2026-12-02)

Compression and structural-edit elapsed durations now use Dart `Stopwatch` instead of subtracting wall-clock `DateTime.now()` values. Batch debug diagnostics record queue wait, input preparation, native compression, output validation, file publication during export, history persistence, per-document total, and total batch time. This fixes a measurement defect that could produce a large duration if the system clock changed while work was active. It does **not** prove that a clock adjustment caused the previously observed 524,477 ms reading: that original event was not reproduced, and no controlled three-run batch with sampled memory was completed in this Phase 4F pass. The old result remains retained below and must not be averaged away.

## Offline Android repeat (2026-12-02)

One additional batch was run in the ARM64 API 37 release app with networking disabled. Eight byte-identical 200-page mixed PDFs (each app-reported 182.2 KB) used Recommended compression; all eight completed, each output was app-reported as 105.9 KB (about 41.9% smaller, rounded UI values). Per-document elapsed values from monotonic debug timing were 763, 693, 683, 692, 740, 673, 666, and 675 ms. Median: 687.5 ms; maximum: 763 ms; total batch elapsed: 5,610 ms. Stage logs showed input preparation 430–504 ms, native compression 62–72 ms, and output validation 169–183 ms per document. No errors or timeouts occurred. These are eight identical synthetic inputs in one run, not three independent representative repeats; quality comparison and synchronized memory sampling were not performed.

Two further single-document runs used the 32.61 MB `large_cancel_10_pages.pdf` image-heavy fixture and a byte-identical copy. Reported total durations were 1,079 ms and 1,173 ms; both outputs remained 32.61 MB (no measured reduction at displayed precision). Both completed before the cancellation tap could be verified, so neither demonstrates active cancellation. The second copy remains queued. No peak or synchronized process-memory sample, free-storage measurement, or visual comparison was recorded for these operations.

## Existing tiny vector/text fixture

| Preset / operation | Input | Output | Change | Duration | Validation |
|---|---:|---:|---:|---:|---|
| Structural rewrite | 3,017 B | 2,127 B | −890 B | 14–38 ms in earlier runs | Reopened; text, dimensions/order/rotation and vector rendering checked. |
| Recommended | 2,127 B | 2,124 B | −3 B (0.14%) | 0.1 s | Reopened in PDFium; page count, dimensions and selectable text checked. |

## Mixed-content 200-page batch run

The fixture contains selectable text, a repeated embedded raster image and vector rectangles, with mixed page sizes. Eight byte-identical 182.2 KB copies were processed in the batch UI using the **Recommended** preset. The app reported 105.9 KB output for each copy, an approximate 76.3 KB / 41.9% reduction based on rounded UI values.

| Copy | App-reported duration |
|---|---:|
| 12 | 897 ms |
| 11 | 779 ms |
| 10 | 1,054 ms |
| 9 | 1,197 ms |
| 8 | 971 ms |
| 7 | 524,477 ms |
| 6 | 822 ms |
| 5 | 755 ms |

The 524,477 ms reading is retained as observed. It may reflect a long stall or clock behavior; it was not reproduced in a controlled repeat. This outlier makes the run unsuitable as a stable performance estimate. The engine's output checks passed for these files, including page structure, dimensions and extracted text. The compressed outputs were not individually visually compared against originals, so image quality is not accepted.

Point process memory samples during organizer/batch activity ranged from 433,815–457,307 KB total PSS and 47,272–54,152 KB native heap PSS. No synchronized peak-memory sample was recorded during compression.

## Required matrix still pending

No benchmark result is claimed for the requested 1, 10, 25, 50, or 100 MB tiers or for text-heavy, vector-heavy, photo/image-heavy, scanned, already-compressed, mixed real-world, form, or annotation corpora. Only one of four presets was used in the 200-page repeated batch. The eight inputs were identical copies, not independent representative documents. The other three presets have not been benchmarked on this corpus. There was no three-run repeat of each content/size/preset combination, no quality score or pixel comparison, and no annotation/form preservation check.

These gaps are release blockers. Do not extrapolate savings or processing time from the tiny fixtures. Unsupported image filters, color spaces and masks may be preserved without recompression; FileFlow does not yet display the engine's full per-image skip report.

## Phase 4G deterministic harness and acceptance (2026-12-02)

A development-only harness is available at `test/compression_benchmark_harness_test.dart`. It uses the production `PdfOptimizationService`, records `Stopwatch` elapsed time plus service stage timings, periodically samples host-process RSS, and validates output by reopening it with the existing engine and comparing page count, page dimensions/rotation, and extracted text. It writes JSON records, including errors/timeouts, to a caller-selected path. It is not a PDFium visual comparison and does not check forms, annotations, links, signatures, or image quality. RSS samples every 20 ms can miss short peaks. Run it only with representative fixture files stored outside Git.

Example manifest (`/tmp/fileflow-bench-manifest.json`):

```json
{
  "fixtures": [
    {"id":"text-1mb","content_type":"text-heavy","path":"/tmp/fileflow-fixtures/text-1mb.pdf","repeats":3,"presets":["lossless","fast","recommended","maximum"],"timeout_seconds":900},
    {"id":"photo-25mb","content_type":"image-heavy","path":"/tmp/fileflow-fixtures/photo-25mb.pdf","repeats":3,"presets":["recommended","maximum"],"timeout_seconds":1800}
  ]
}
```

Reproduce with:

```bash
FILEFLOW_BENCHMARK_MANIFEST=/tmp/fileflow-bench-manifest.json \
FILEFLOW_BENCHMARK_RESULTS=/tmp/fileflow-bench-results.json \
flutter test test/compression_benchmark_harness_test.dart
```

The manifest is intentionally caller-supplied: no representative, legally usable 1/10/25/50/100 MB corpus was available in this acceptance pass. The harness was not run against the requested matrix. No Phase 4G reduction, timing, or quality results are claimed for those content classes, tiers, four presets, or triplicate repeats. Result JSON must be retained with the fixture manifest to make a run auditable.

### Phase 4G cancellation observation

On the offline ARM64 API 37/16 KB emulator, a 34,195,262-byte image-heavy copy was added to a batch that already contained two completed outputs. The user cancellation was issued while logs showed the item entering `native_compression`; the native stage returned after 59 ms and there was no output-validation stage or published compressed output. The existing outputs remained complete, the item showed Cancelled, the pending job did not start, the app stayed responsive, and the selected source copy remained byte-for-byte 34,195,262 bytes. This proves cancellation was accepted around the native stage and the operation did not publish an output. It does not prove that Rust was interrupted mid-kernel; the call may have completed near the cancellation request. Separate deterministic service tests cancel after native callback registration and after output validation, asserting original preservation and output cleanup.

The 524,477 ms historical timing remains retained. It was not reproduced in this pass: **Unreproduced historical timing anomaly; root cause unknown.**
