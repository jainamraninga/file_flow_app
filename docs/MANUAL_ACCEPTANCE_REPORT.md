# Manual acceptance report

Date: 2026-12-02
Build tested: `release/phase-4-stable` working tree after the Phase 4F targeted fixes; Android ARM64 emulator `emulator-5554`, API 37, 16 KB page size. Wi-Fi and mobile data were disabled.

## Completed

| Flow | Outcome | Observation |
|---|---|---|
| Merge PDF | Pass (prior session) | Output preview, save/share UI and History were exercised. |
| Split PDF | Pass | 10-page fixture split into two 5-page outputs; “Created 2 PDF files” appeared and both outputs appeared in History. |
| Rotate PDF | Pass | Rotated page one to 90°, created a new 10-page PDF, and viewed it in PDFium. Selectable text, image and vector content rendered. |
| Duplicate / undo / redo | Pass, basic | On the 10-page organizer fixture, duplicate showed Page 11; undo removed it and redo restored it. |
| Insert Pages | Pass, targeted | Inserted a 50-page mixed-size image/text/vector source after a 10-page base. Android produced a 60-page PDF in 2.8 s (139,898 B). It reopened in PDFium. A host-side PDFium/Rust check matched all 60 extracted page texts and dimensions to the input order. |
| Visual drag reorder | Pass, targeted | Explicit drag handle moved source Page 1 from the first position to position 7. Export preview showed source Page 2 first and source Page 1 at output page 7. The moved dimensions followed the page; undo restored the original first-page dimensions and redo restored the reordered dimensions. |
| Remove Pages | Pass (prior session) | Earlier three-page fixture produced a two-page output preview. |
| Extract Pages | Pass (prior session) | Two selected pages produced a two-page preview with selectable text. |
| Batch compression | Pass, partial | On the offline release app, eight 182.2 KB synthetic 200-page inputs completed in 5.61 s (8/8); UI showed 105.9 KB per output. Two 32.61 MB image-heavy inputs each completed in about 1.1 s with no size reduction shown. See `COMPRESSION_BENCHMARKS.md` for stage timing. |
| Partial success and retry | Partial (prior session) | A valid file succeeded beside a malformed fixture that failed; retrying the invalid document correctly remained failed. A valid transient failure was not available to retry. |
| Batch export / history | Partial (prior session) | SAF save-count confirmation and a compression history record were observed for one successful output. In the eight-item session the Save All flow was opened then canceled; 0 of 8 were saved in that attempt. |

## Failed or not accepted

| Flow | Outcome | Details |
|---|---|---|
| Insert Pages | Fixed for reproduced case | Original failure was `PdfIoFailed: IO error: host read failed` when the editor later read a secondary source whose owning file reader had already been released. Passing a borrowed `FileSource` and retaining it through rewrite completion fixed the exact 10+50-page reproduction and a 50-page image-bearing automated regression. |
| Drag reorder | Pass, targeted | Explicit `ReorderableDragStartListener` on the visible handle now recognizes the Android gesture. Verified one first-to-seventh move through output text, page dimensions, undo and redo. Last-to-first and 200-page UI reordering remain unverified. |
| Organizer removal at scale | Not measured | The earlier standalone Remove Pages check passed, but selected-page removal in the 10/50/100/200-page stress sessions was not verified. |
| Active batch cancellation | Not accepted | The 8-file run and both 32.61 MB single-file runs finished before cancellation could be verified; the observed active-state tap attempt completed the operation. No runtime cancellation/cleanup result is claimed. |
| Batch export of all outputs | Not accepted | One multi-output Save All attempt was canceled at the Android save dialog; it displayed “Saved 0 of 8 PDFs.” |
| Remaining visual verification | Pending | No full per-page visual comparison, annotations/forms, links, signatures or bookmarks were checked. |

The new insertion regression also verifies a 50-page appendix with embedded images, text and vectors, alternating A4/A5 dimensions, extracted text order, output rendering and unchanged input length. Automated session tests cover 200-page reorder plus undo/redo, but 200-page drag interaction on Android is still pending. Service tests do not substitute for remaining manual batch and compression acceptance.
