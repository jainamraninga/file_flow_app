# Manual acceptance report

Phase 4I results at the end of this report supersede earlier pending/manual statuses only for workflows that were repeated there.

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

## Phase 4G targeted Android follow-up (2026-12-02)

Device: offline ARM64 Android API 37 emulator with 16 KB memory pages. A new batch run compressed the generated 10-page and 200-page synthetic mixed-content files; the UI reported both complete (10-page output 5.4 KB from 8.9 KB in 187 ms; 200-page output 83.2 KB from 119.6 KB in 429 ms). These debug-build observations are not representative compression benchmarks.

A 34,195,262-byte image-heavy copy was then added alongside the two successful batch items. Cancellation produced 2 completed / 0 failed / 1 cancelled, did not start the pending job, and preserved the copy at its original byte length. Logs show input preparation 405 ms, native compression 59 ms, and no output validation. No corresponding output appeared in the app output directory. This is an Android workflow-level cancellation/cleanup pass, but native interruption during active Rust execution is not proven. The app remained responsive. Deterministic service/runner tests cover pre-start cancellation, active-task cooperative cancellation, cancellation between items, output-validation cancellation cleanup, preserved completed output state, and retry bookkeeping.

A valid transient processing failure followed by a successful retry was **not** verified on Android. The picker did not expose the staged malformed file for the planned reproduction. Automated runner tests verify that retry targets failed entries and does not mutate completed entries, but cannot stand in for device acceptance. The 200-page drag attempt resulted in original page 200 at output page 186 rather than first; see the stress report. Last-to-first and multiple middle moves therefore remain unaccepted. The benchmark corpus, PDFium input/output visual comparison, batch retry on-device, and release APK offline workflow remain open.

The final split ARM64 release APK (build number 2003) was installed on the same emulator with Wi-Fi and mobile data disabled. The app launched, opened the Batch PDF compression screen, selected the staged 10-page local PDF, and completed compression offline. UI showed 1 complete / 0 failed and a 5.4 KB result from the 8.9 KB input (89 ms displayed). This is a release smoke test, not full release acceptance; no save/share or history route was repeated in that smoke test.

## Phase 4H Android acceptance (2026-12-03)

Device: `emulator-5554`, ARM64/API 37 with 16 KB memory pages. Wi-Fi and mobile data were both disabled. The final split ARM64 release APK (build number 4010) installed and launched.

| Flow | Result | Evidence |
|---|---|---|
| Exact move 200 → 1 | Pass | Organizer exported 200 pages; PDFium preview page 1 showed selectable `UNIQUE_PAGE_200`. |
| Exact move 1 → 200 | Pass | After undoing the prior move, organizer exported 200 pages; preview page 1 showed `UNIQUE_PAGE_2`; saved output page 200 showed `UNIQUE_PAGE_1`. |
| Insert Pages, release | Pass | Inserted a local 10-page PDF into a 10-page base; output preview reported 20 pages and showed selectable text. |
| Batch retry, debug-only injected transient error | Pass | First run: 1 completed, 1 failed with retry-safe message. Retry: 2 completed, 0 failed. Logs showed the prior success was not processed again. Output folder contained one output per input; History contained two completed entries. Android SAF Save All confirmed “Saved 2 of 2 PDFs.” |
| Offline release compression | Pass | A local 34.20 MB input completed in 947 ms; no network bytes were observed. This short single-file workload finished before a release cancellation tap could be made. |
| Source preservation | Pass | SHA-256 was recorded before/after for the insert source and 34.2 MB batch source; both matched (hashes in `PHASE_4_READINESS.md`). |
| Long-distance drag 200 → 1 | Not accepted | Earlier drag output placed original page 200 at page 186. Exact-position action is a separate verified fallback. |
| Release cancellation | Not verified | The 34.2 MB compression finished too quickly for a cancellation tap. Prior debug cancellation evidence and automated cooperative cancellation tests remain the available evidence. |

The transient failure injector is `tool/phase4h_retry_app.dart`, a separate development target. Production UI and normal compression behavior do not inject failures. Repeated middle moves and device undo/redo after multiple moves remain unverified.

## Phase 4I offline release acceptance (2026-12-03)

Device: `emulator-5554`, ARM64/API 37, 16 KB page size. Wi-Fi and mobile data settings were both `0`; Android reported no active default network. The release APK was installed from the `release/phase-4-stable` working tree.

| Flow | Result | Evidence |
|---|---|---|
| Long-document drag limit | Pass | On 100 pages, release UI displayed the cutoff message and exact-position control. Drag handles were absent. One PSS/RSS point sample was 127,349/249,536 KB; no peak was measured. |
| Multiple middle-page moves / undo / redo | Pass | On a numbered 50-page fixture: 20→10, 30→35, current 25→28; three undos and three redos. The redone export contained all 50 markers exactly once in the expected order; the undo export was exactly 1–50. Mixed A5/A4 dimensions followed page identity. |
| Insert Pages | Pass | Inserted a numbered 50-page source into a numbered 10-page base. Release preview reported 60 pages and showed selectable `UNIQUE_PAGE_1`; output was saved and a 60-page History entry appeared. |
| Release batch compression | Pass | Processed local 50.25 MB and 8.9 KB inputs sequentially using Recommended. Both completed (30.74 MB / 4,835 ms and 5.4 KB / 28 ms as displayed). |
| Cancellation at a document boundary | Pass, bounded | After two batch outputs completed, a queued 100.09 MB document was cancelled at the next document boundary before input preparation/native compression. It showed Cancelled; no compressed output appeared. The source SHA-256 remained `431fe35c115b6f7c322ed9ae905e76f91275e550d3e7d40a927561387edbca6b`. This is cooperative boundary cancellation, not mid-native-call interruption. |
| Batch Save All / history | Pass | Android confirmed “Saved 2 of 2 PDFs.” History contained both completed batch records. The inserted document was also saved and its 60-page entry appeared in History. |
| Retry | Pass in development target only | `tool/phase4h_retry_app.dart` injected a one-time failure for `recoverable_retry.pdf` in a separate debug target. First run showed one complete/one failed; Retry failed completed with two complete/zero failed. The previously completed item stayed complete. The production release APK contains no failure injector. |
| Source preservation | Pass, sampled inputs | The 100 MB cancellation fixture hash matched its host source and remained 104,953,122 B. Numbered organizer PDFs were separately retained; all operations exported new outputs. |

The retry fault injection was not run in the production release binary because it is deliberately a separate development target. No native interruption or cancellation during an active Rust call is claimed. This targeted follow-up did not repeat the other previously accepted Phase 4 workflows.

## Post-merge smoke check on `main` (2026-12-03)

Device: ARM64 emulator, Android 17/API 37. The split release APK was installed and launched with Wi-Fi and mobile data disabled.

| Flow | Post-merge result | Scope of check |
|---|---|---|
| Text to PDF | Pass | Entered local text; generated one-page preview showed the same text. |
| Compression | Pass | Recommended preset on a 2.1 KB one-page PDF; result preview showed 1.2 KB. Saved via Android document UI; History showed the record. No before/after source hash was captured in this rerun. |
| Split | Pass, smoke | 10-page input produced the app confirmation “Created 10 PDF files.” Outputs were not individually reopened in this rerun. |
| Exact-position move and history controls | Pass | Moved numbered page 1 to position 10. Export preview showed source page 2 first and source page 1 last. Undo and redo were activated before export. |
| Insert Pages | Pass, smoke | A 10-page source plus two one-page insertions previewed as 12 pages; the last page showed inserted text. This is not a repeated 10+50 structural comparison. |
| Batch compression / Save All | Pass | Two local inputs completed sequentially (2.1 KB→1.2 KB and 8.9 KB→5.4 KB, app-displayed 24 ms and 32 ms). Both destination dialogs completed and the app confirmed 2/2 saved. |
| Retry | Pass, development target only | Isolated retry target injected one transient failure and then completed that entry after Retry. Production was reinstalled afterward. |
| Cancellation | Not repeated post-merge | The 100 MB queued-boundary release cancellation pass is recorded above for the identical `4d2e24b` release source. This rerun did not repeat it; no native mid-call interruption is claimed. |

Automated post-merge regression, packaging, and exact results are recorded in `PHASE_4_READINESS.md` and `TESTING.md`.
