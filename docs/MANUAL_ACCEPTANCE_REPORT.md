# Manual acceptance report

Date: 2026-11-30
Device: Android ARM64 emulator `emulator-5554`, API 37, 16 KB memory page size. Wi-Fi and mobile data were disabled during offline checks.

## Completed in this acceptance session

| Flow | Result | Evidence |
|---|---|---|
| Merge PDF | Pass, partial flow | Merged output preview, four-page label, SAF save, share chooser and history entry displayed. |
| Visual organizer | Pass, basic actions only | Mixed page dimensions/rotation displayed; duplicate, rotate, undo and redo changed/restored state. |
| Remove Pages | Pass | Selected one page from three; output preview showed two pages. |
| Extract Pages | Pass | Selected two pages; `Extracted pages.pdf` output preview showed two pages and selectable text. |
| Batch compression | Pass, partial success | Selected two PDFs; one completed and one malformed input failed with `PdfCorrupted`. Retry action was exercised on the invalid input and appropriately remained failed. |
| Batch export/history | Pass, partial | SAF reported one successful PDF saved; compression history entry appeared. |
| Final debug APK | Pass | Built, installed, and launched on the offline emulator. |

A generated malformed qpdf fixture was intentionally not treated as a successful compression document. Original inputs were selected through Android's system document picker. No source overwrite was requested.

## Not accepted yet

Split, Insert Pages and the standalone Rotate PDF screen were not individually completed in this manual session. Drag reorder was not manually verified. Batch active cancellation/progress interruption and retry of a valid transient failure were not exercised. Batch export was checked by the SAF saved-count confirmation; reopening every exported artifact from the destination was not completed. This report therefore does not claim all eight Phase 3 tools are manually accepted.

Automated service tests and the prior engine proof provide separate coverage; they do not replace these user-facing checks. Stress sizes 10/50/100/200 pages and the large compression benchmark matrix remain pending.
