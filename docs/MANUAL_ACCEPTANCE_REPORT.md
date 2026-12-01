# Manual acceptance report

Date: 2026-12-01
Build tested: experiment branch `b35e6b8`; Android ARM64 emulator `emulator-5554`, API 37, 16 KB page size. Wi-Fi and mobile data were disabled.

## Completed

| Flow | Outcome | Observation |
|---|---|---|
| Merge PDF | Pass (prior session) | Output preview, save/share UI and History were exercised. |
| Split PDF | Pass | 10-page fixture split into two 5-page outputs; “Created 2 PDF files” appeared and both outputs appeared in History. |
| Rotate PDF | Pass | Rotated page one to 90°, created a new 10-page PDF, and viewed it in PDFium. Selectable text, image and vector content rendered. |
| Duplicate / undo / redo | Pass, basic | On the 10-page organizer fixture, duplicate showed Page 11; undo removed it and redo restored it. |
| Remove Pages | Pass (prior session) | Earlier three-page fixture produced a two-page output preview. |
| Extract Pages | Pass (prior session) | Two selected pages produced a two-page preview with selectable text. |
| Batch compression | Pass, partial | Eight 200-page mixed documents completed with 8/8 success. One timing outlier is documented in `COMPRESSION_BENCHMARKS.md`. |
| Partial success and retry | Partial (prior session) | A valid file succeeded beside a malformed fixture that failed; retrying the invalid document correctly remained failed. A valid transient failure was not available to retry. |
| Batch export / history | Partial (prior session) | SAF save-count confirmation and a compression history record were observed for one successful output. In the eight-item session the Save All flow was opened then canceled; 0 of 8 were saved in that attempt. |

## Failed or not accepted

| Flow | Outcome | Details |
|---|---|---|
| Insert Pages | Failed | Selected a 10-page base and a 50-page second PDF; creating the combined output returned “Could not create the PDF. The input may be encrypted, damaged, or unsupported.” No output was accepted. Cause not isolated. |
| Drag reorder | Not accepted | Multiple drag attempts on the visible row handle did not produce a verifiable change in page dimensions/order. |
| Organizer removal at scale | Not measured | The earlier standalone Remove Pages check passed, but selected-page removal in the 10/50/100/200-page stress sessions was not verified. |
| Active batch cancellation | Not accepted | The batch reached 8/8 complete before the cancellation control was successfully activated. No cancellation-cleanup result is claimed. |
| Batch export of all outputs | Not accepted | One multi-output Save All attempt was canceled at the Android save dialog; it displayed “Saved 0 of 8 PDFs.” |
| Remaining visual verification | Pending | No full per-page visual comparison, annotations/forms, links, signatures or bookmarks were checked. |

The separate prior checks are not repeated here unless listed. Service tests are not substitutes for failed or pending UI acceptance.
