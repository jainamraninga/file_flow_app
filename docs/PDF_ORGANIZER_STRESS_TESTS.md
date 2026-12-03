# PDF organizer stress tests

Date: 2026-12-01
Device: Android ARM64 emulator API 37, 16 KB page size; offline.

## Reproducible synthetic corpus

Four generated PDFs contain selectable text, one embedded 128×160 PNG image on each page, a vector rectangle, and alternating A4 portrait, A4 landscape, and 500×700 pt page formats. Text tokens use a fixed random seed. They are synthetic functional fixtures, not representative production documents.

| Pages | Fixture size |
|---:|---:|
| 10 | 63,755 B |
| 50 | 89,272 B |
| 100 | 121,872 B |
| 200 | 186,610 B |

The test-only generator was not added to the production branch. PDFs were copied to emulator Downloads during acceptance.

## Load, scrolling and output measurements

| Pages | Initial first-row exposure | Rows initially visible | Scroll observation | Output time to result screen | Result size / page count |
|---:|---:|---:|---|---:|---|
| 10 | Not timed precisely | 9 | No complete timed scroll run | Not measured | — |
| 50 | 2.31 s | 9 | Not fully timed | Not measured | — |
| 100 | 2.32 s | 9 | 12 gestures reached approximately page 98 in 7.13 s | 2.87 s | 100.4 KB / 100 pages |
| 200 | 2.34 s | 9 | 24 gestures reached page 182 in 11.66 s; four additional gestures reached page 200 | 2.52 s | 145.6 KB / 200 pages |

Initial exposure measures when the first page rows appeared, not when every thumbnail finished. Thumbnail images were visibly rendered in the organizer; full-corpus thumbnail completion latency was not instrumented. Swipe timings include adb command round trips and are not frame-time measurements.

Memory samples from `dumpsys meminfo` were: total process PSS 435,335 KB at the 100-page load, 433,815 KB after the 100-page scroll sample, 452,769 KB at the confirmed 200-page load, 451,884 KB after 24 200-page scrolls, and 457,307 KB after 200-page output. Native heap PSS samples ranged from 47,272 to 54,152 KB. These are point samples with mapped libraries included in total PSS, not peak profiling.

The 100-page input was 121,872 B and the output UI reported 100.4 KB. The 200-page input was 186,610 B and the output UI reported 145.6 KB. PDFium reopened both and showed text/image/vector content. The 200-page preview showed Page 1 of 200. Exact object/page comparison and all-page visual inspection were not performed.

## Editing results and limitations

- Duplicate on the 10-page organizer fixture increased the visible last page to Page 11. Undo removed the duplicate; redo restored it.
- Rotate and removal were manually exercised in separate tool screens; see `MANUAL_ACCEPTANCE_REPORT.md`.
- Drag reorder attempts did not produce a verifiable order change; reorder is **not accepted**.
- Organizer-level removal and duplicate/undo/redo at 50/100/200 pages were not measured.
- No low-memory physical device was available. No peak memory, thermal, jank/frame, temp-file high-water, or cleanup-under-cancel measurement was made.

## Phase 4F targeted drag check (2026-12-02)

The drag handle now uses an explicit `ReorderableDragStartListener`. On the offline ARM64 API 37 release emulator, dragging original page 1 to the visible seventh position changed row dimensions and produced a new PDF. The PDFium result preview showed original page 2 at output page 1 and original page 1 at output page 7; text remained selectable. Undo restored the original first-page dimensions and redo reapplied the move. This targeted 10-page interaction does not cover last-to-first, multiple middle moves, or drag reordering in the 200-page UI. Automated session tests cover a 200-page sequence and undo/redo, but do not substitute for that device check.

## Phase 4G generated fixture and Android observation (2026-12-02)

A test-only generator (`tool/generate_phase4g_fixtures.dart`) created separate 10/50/100/200-page PDFs with unique selectable page markers, vector rectangles, and alternating page formats. They were copied to the offline ARM64 API 37 emulator. The observed input sizes were 9,110 / 32,693 / 62,642 / 122,426 bytes. The generator output is synthetic and remains outside Git.

The 200-page organizer displayed its initial rows and scrolled to the final pages using repeated gestures. A single `dumpsys meminfo` point sample while the 200-page editor was open reported total PSS 363,760 KB, RSS 410,528 KB, and native heap PSS 37,848 KB. This is not a peak or a load-time measurement. No controlled loading/thumbnail latency was captured for these new fixtures, and no exact jank/frame-time or temp-storage high-water measure was made.

A last-to-first drag attempt changed the actual exported PDF order, but did not satisfy acceptance: unique text markers showed original page 200 at output page 186, not page 1. The resulting document retained 200 pages, unique text and mixed page dimensions, and opened in the PDF viewer. This is evidence of a partial reorder, not a successful last-to-first move. Multiple sequential middle-page moves and device undo/redo after multiple moves remain unverified. The earlier 10-page first-to-seventh reorder remains the only accepted device drag case.

## Phase 4H boundary move acceptance (2026-12-03)

The exact-position control was added alongside drag and calls the same `PdfEditingSession.movePage` operation. It validates the 1-based target against the current page count; session IDs remain stable and the normal undo/redo history is used. A model boundary bug was also corrected: `newIndex == pageCount` had been accepted and passed to `List.insert`, although valid final indices end at `pageCount - 1`.

On the offline ARM64/API 37 16 KB emulator using the split release APK:

- Exact position 200 → 1 generated a valid 200-page output; PDFium preview page 1 showed selectable `UNIQUE_PAGE_200`.
- After undo, exact position 1 → 200 generated another 200-page output; preview page 1 showed `UNIQUE_PAGE_2`. The saved output preview was advanced to page 200 and showed selectable `UNIQUE_PAGE_1`.
- A 10-page base plus a second 10-page source generated a 20-page output in the release app. The first page text remained selectable.
- Automated tests verify page identity/data through both boundary moves, reject `newIndex == pageCount`, negative indices and invalid source indices, exercise middle moves, insertion/removal ordering, and preserve the undo/redo sequence.

These tests establish the exact-position fallback and output order. They do **not** establish that long-distance drag autoscroll is reliable. The previously recorded drag still placed original page 200 at page 186. The long-drag gesture did not reach its requested target; available evidence is consistent with incomplete autoscroll/drop-target interaction, but does not conclusively distinguish gesture timing from a remaining UI callback issue. No claim that the drag issue is fixed is made. A short 10-page first-to-seventh drag remains the only successful drag export.

No new controlled 10/50/100/200-page timing, thumbnail-completion, memory-peak, jank, or temporary-storage high-water measurements were taken in Phase 4H. The existing Phase 4G point samples above are retained as historical observations and are not presented as new measurements.

## Phase 4I bounded drag and multi-edit acceptance (2026-12-03)

The organizer now omits drag handles when the loaded document has more than 50 pages and displays: “Drag reordering is disabled for documents over 50 pages. Use ‘Move page to position’ on a page instead.” The exact-position action remains available. This cutoff avoids presenting long-distance drag as reliable; drag remains enabled at 50 pages and below.

On the offline ARM64/API 37 emulator, the release build opened a numbered 100-page PDF. The disclosure appeared above the page list, the per-page exact-position control remained visible, and no drag-handle icon appeared beside pages. A `dumpsys meminfo` point sample while that 100-page screen was open reported PSS 127,349 KB and RSS 249,536 KB. It is one process sample, not a peak or a before/after measurement. No 100-page edit/export was performed in this check.

On a separate numbered 50-page release fixture, exact-position moves were performed in this order: page 20 → 10, page 30 → 35, then the current page 25 → 28. Undo was tapped three times and restored the original mixed A5/A4 page-size pattern; redo was tapped three times. Both the redone result and the all-undone result were exported and saved. A PDFium/Rust-engine read of every exported page marker confirmed:

- Redone page sequence: `1–9, 20, 10–19, 21–24, 26–28, 25, 29, 31–35, 30, 36–50`.
- All-undone page sequence: exactly `1–50`.
- Both outputs contained 50 pages, each unique source marker exactly once, with the original mixed dimensions represented in the corresponding marker order.

The full-page sequence check was run with a temporary verification test and its output was retained outside Git. Existing unit tests and a new combined insert/remove undo/redo regression also verify stable page identities. Phase 4I did not repeat the full 10/50/100/200 load/thumbnail/scroll stress matrix, collect frame timing, or measure temporary-storage high-water usage. The prior 200-page drag result (source page 200 landed at 186) remains historical evidence and is why drag is now bounded.
