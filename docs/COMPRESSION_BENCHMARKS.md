# Compression benchmarks

Date: 2026-12-01. All measurements below came from the offline Android ARM64 API 37 emulator, unless noted. Inputs were synthetic functional fixtures, not representative customer documents.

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
