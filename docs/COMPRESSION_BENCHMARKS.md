# Compression benchmarks

Historical sections retain prior synthetic and incomplete runs. The current real-content Phase 4I measurements and their limitations are in the final section; that evidence supersedes earlier “no visual comparison” statements only for the two stated one-page fixtures.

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

## Phase 4H generated-corpus results (2026-12-03)

The existing harness was run against 8 deterministic, legally generated local fixtures outside Git. It produced 59 successful runs; there were no processing errors, invalid outputs, page-count changes, page dimension/rotation changes, or selectable-text mismatches. Times below are medians of the executed repeats, in milliseconds. Input and output byte counts are exact. The harness samples the **host macOS test process**, not Android memory, every 20 ms; short-lived peaks may be missed.

The implementation's actual preset names are Lossless, High quality, Recommended, and Extreme. The prompt's “Fast” and “Maximum” labels do not exist in this application; the measured High quality and Extreme presets are reported by their actual UI names, with no inferred equivalence.

| Fixture | Exact input bytes | Preset | Output bytes | Reduction | Median time | Sampled peak host RSS |
|---|---:|---|---:|---:|---:|---:|
| Text-heavy (fixture ID `text_forms_1mb`; no forms) | 74,332 | Lossless | 18,634 | 74.93% | 53 | 268,484,608 B |
| same | 74,332 | High quality | 18,634 | 74.93% | 69 | 240,451,584 B |
| same | 74,332 | Recommended | 18,634 | 74.93% | 60 | 241,221,632 B |
| same | 74,332 | Extreme | 18,634 | 74.93% | 58 | 256,229,376 B |
| Vector-heavy | 9,826,299 | Lossless | 3,487,085 | 64.51% | 3,660 | 294,944,768 B |
| same | 9,826,299 | High quality | 3,487,085 | 64.51% | 3,319 | 288,243,712 B |
| same | 9,826,299 | Recommended | 3,487,085 | 64.51% | 3,383 | 299,614,208 B |
| same | 9,826,299 | Extreme | 3,487,085 | 64.51% | 3,278 | 301,236,224 B |
| Image-heavy procedural texture | 1,162,900 | Lossless | 1,161,993 | 0.08% | 17 | 303,955,968 B |
| same | 1,162,900 | High quality | 1,161,993 | 0.08% | 22 | 306,495,488 B |
| same | 1,162,900 | Recommended | 1,161,993 | 0.08% | 15 | 303,808,512 B |
| same | 1,162,900 | Extreme | 123,832 | 89.35% | 43 | 315,326,464 B |
| Mixed content | 11,406,205 | Lossless | 11,404,627 | 0.01% | 113 | 349,896,704 B |
| same | 11,406,205 | High quality | 11,404,627 | 0.01% | 124 | 346,439,680 B |
| same | 11,406,205 | Recommended | 7,321,846 | 35.81% | 206 | 354,484,224 B |
| same | 11,406,205 | Extreme | 441,327 | 96.13% | 269 | 345,980,928 B |
| Photo-like procedural texture | 27,371,739 | Lossless | 27,369,004 | 0.01% | 248 | 344,571,904 B |
| same | 27,371,739 | High quality | 27,369,004 | 0.01% | 263 | 379,486,208 B |
| same | 27,371,739 | Recommended | 15,123,057 | 44.75% | 499 | 378,372,096 B |
| same | 27,371,739 | Extreme | 948,882 | 96.53% | 2,656 | 364,134,400 B |
| Procedural scanned-page texture, 262 pages | 52,692,023 | Recommended | 32,236,065 | 38.82% | 3,617 | 352,337,920 B |
| same | 52,692,023 | Extreme | 5,441,517 | 89.67% | 36,872 | 391,839,744 B |
| Already-compressed procedural image-heavy PDF | 104,953,122 | Recommended | 58,205,849 | 44.54% | 1,660 | 408,453,120 B |
| same | 104,953,122 | Extreme | 2,975,126 | 97.17% | 2,589 | 578,682,880 B |
| Forms and annotations, 32 of each | 20,596 | Lossless | 13,995 | 32.05% | 13 | 253,526,016 B |

## Phase 4I real-content quality check (2026-12-03)

This small corpus supplements the generated Phase 4H functional fixtures. These are host macOS measurements from the existing `PdfOptimizationService` benchmark harness, not Android performance or memory measurements. Every preset/fixture pair ran three times. The harness reopened each output, checked one-page count, dimensions/rotation, extracted text equality, and generated PDFium input/output renders. Both inputs are one-page raster-image PDFs; therefore extracted text is empty on both sides and the equality check does **not** demonstrate selectable text. The visible scan lettering is part of the bitmap.

### Fixture provenance

- **Photograph:** Carol M. Highsmith, “Spectacular California coast and coastal mountains,” Library of Congress item 2011634296. LOC’s Rights Advisory says “No known restrictions on publication”; the item page also explains that researchers are responsible for assessing restrictions. [LOC item record](https://www.loc.gov/item/2011634296/) · [downloaded LOC JPEG](https://tile.loc.gov/storage-services/service/pnp/highsm/16100/16103v.jpg). The 1024×804 JPEG was embedded as a single-page PDF. Input PDF SHA-256: `19d23635f274c7b339f51ae4554652cb38111757c83bec1d2e1f86a9cb764473`.
- **Scanned page:** page 12 (printed page 6) of *The new picture reading-book* (Boston, Henry Hoyt, 1872), a Library of Congress book record whose collection rights statement says public domain and free to use and reuse. [LOC item record](https://www.loc.gov/item/ca17002913/) · [downloaded full 330-page scan mirror](https://upload.wikimedia.org/wikipedia/commons/2/21/The_new_picture_reading-book._%28IA_newpicturereadin00unse%29.pdf). The source scan PDF SHA-256 is `4be46de333339a4c78b82663d8277eed3aff5f1c634c5ba200c6127be6957ff6`; the selected page was rendered at 1144×1800 and embedded as one raster page. Input PDF SHA-256: `04368d8915306a3d9559d91367b60c431354e7bf42ff296f92059d8070f41216`.

Derived fixture files, raw source files, manifests, result JSON, and PNGs were stored under `/tmp/fileflow-phase4i`; they are not committed. The photo PDF was 604,423 B and the scanned-page PDF was 655,114 B. This sample is intentionally modest and says nothing about large files, multiple-page scale, annotations, or forms.

### Three-run results

Times are the three individual observed durations in milliseconds; reduction is exact-byte arithmetic rounded to two decimals. Sampled peak is the host benchmark process RSS sampled every 20 ms; it includes Flutter test/PDFium process state, is not memory attributable to a single operation, and may miss short peaks.

| Content | Preset | Input → output bytes | Reduction | Three durations (ms), median | Max sampled host RSS | PDFium RGB MAE (0–255) |
|---|---|---:|---:|---:|---:|---:|
| LOC coast photo | Lossless | 604,423 → 604,423 | 0.00% | 25, 16, 13; **16** | 278,724,608 B | 0.000 |
| LOC coast photo | High quality | 604,423 → 604,423 | 0.00% | 13, 14, 13; **13** | 292,126,720 B | 0.000 |
| LOC coast photo | Recommended | 604,423 → 604,423 | 0.00% | 12, 15, 12; **12** | 297,762,816 B | 0.000 |
| LOC coast photo | Extreme | 604,423 → 117,575 | 80.55% | 23, 23, 23; **23** | 306,036,736 B | 5.131 |
| LOC scanned page 12 | Lossless | 655,114 → 548,864 | 16.22% | 458, 458, 468; **458** | 336,363,520 B | 0.000 |
| LOC scanned page 12 | High quality | 655,114 → 349,405 | 46.67% | 118, 114, 113; **114** | 287,031,296 B | 0.602 |
| LOC scanned page 12 | Recommended | 655,114 → 201,875 | 69.18% | 109, 109, 108; **109** | 279,478,272 B | 1.024 |
| LOC scanned page 12 | Extreme | 655,114 → 139,814 | 78.66% | 107, 108, 108; **108** | 281,133,056 B | 1.919 |

All 24 runs completed successfully. Each output reopened; page count stayed 1; page dimensions and rotation matched; there were no annotations or form fields before or after. Rendered scan page retained the printed heading and all visible text lines with no missing content or layout change in the inspected PDFium render. The photo’s main scene remained present at every preset. Extreme photo output was visibly softer in fine forest/coast textures; its much smaller size came with a perceptible quality tradeoff. The scan remains visually legible in the inspected full-page render, but this single scan page cannot guarantee readability for other scans or smaller text. No preset is promised to reach a given reduction or quality score.

The three lossless/high/recommended photo outputs matched the original PDFium render exactly because this already-JPEG-encoded image was not reduced by those policies. The scan outputs had small but nonzero pixel deltas for lossy presets. MAE is only a descriptive pixel statistic, not a human quality score. PDFium input/output images and machine results live in `/tmp/fileflow-phase4i/results.json` and `/tmp/fileflow-phase4i/results.json.renders` for this run.

Extreme preset policy targets 96 DPI/JPEG quality 45 and can cause substantial image-quality loss. Users should review important outputs before sharing or archiving. No 1/10/25/50/100 MB matrix, Android compression-memory profile, image-heavy forms/annotations sample, or multi-page scan corpus was executed in Phase 4I; those results remain unavailable rather than failed.
| same | 20,596 | High quality | 13,995 | 32.05% | 12 | 231,882,752 B |
| same | 20,596 | Recommended | 13,995 | 32.05% | 12 | 235,225,088 B |

The four small/mid fixtures (text, vector, 1.16 MB image, mixed) were run three times per preset. The 27.4 MB fixture ran once with all four presets; the 52.7 MB and 105 MB workloads ran once each with Recommended and Extreme only. Forms/annotations ran once with Lossless, High quality and Recommended. The 74,332-byte text fixture does not meet the nominal 1 MB tier. Thus, the generated corpus covers inputs near the requested 10/25/50/100 MB tiers, but not every requested content type/preset/size combination.

### Integrity, forms and visual checks

PDFium rendered before/after sample pages. Text- and vector-heavy pages had 0.0 RGB mean absolute difference. Procedural image-heavy lossy examples differed: the 1.16 MB Extreme fixture had page-1 MAE 13.01/255; the 27.4 MB image fixture samples ranged from 7.59 to 12.96 for rendered lossy pages; the 105 MB Extreme fixture was about 12.96. These numbers describe the generated raster patterns only. The image input visually consists of colorful random texture, not a natural photo; the “scanned” 262-page fixture uses repeated dash patterns and is not a real scanned document. No customer-photo or real scan visual-quality conclusion follows from these comparisons. Lossless/high-quality visual samples were unchanged in the rendered pages checked; recommended varies by fixture (0 to 7.23/255 in sampled pages).

The forms fixture began and ended with 32 annotations and 32 form fields for the three tested presets. This is a structural count check, not a full form interaction, annotation appearance, link, signature, or bookmark preservation audit. Page counts, page dimensions, rotations, selectable page text, and PDFium open/render validity passed for every benchmark record.

The highest 20 ms sampled host RSS was 578,682,880 B (about 552 MiB) on the 105 MB Extreme run; the corresponding Recommended run sampled 408,453,120 B. These are serialized host-test-process readings with PDFium loaded and cannot be interpreted as Android device memory use or a guaranteed process peak. Small process RSS samples were already above 230 MB, so the absolute level includes harness/runtime overhead.

Generated manifest, JSON and comparison PNGs were kept under `/tmp/fileflow-phase4h/` and are not committed. Reproduce with the generator and harness already in the repository; the current generated manifest used seed 20261203. The 524,477 ms historical timing remains: **Unreproduced historical timing anomaly; root cause unknown.**
