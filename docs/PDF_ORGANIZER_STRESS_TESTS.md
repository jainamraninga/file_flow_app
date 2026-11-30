# PDF organizer stress tests

Date: 2026-11-30

## Evidence available

The structural service tests cover merge, split, extract, remove, rotate, reorder, duplicate, and insert. Editing-session tests cover undo, redo, and clearing redo history after a new edit. The Android ARM64 proof previously performed a 200-page structural operation and cancelled it with temporary-output cleanup. That is an engine cancellation proof, not a visual organizer stress test.

On the offline Android ARM64 API 37 emulator (16 KB page size), the current manual session loaded a three-page mixed-size/rotation PDF. Page labels showed 612 × 792 pt at 0°, 842 × 595 pt at 90°, and 500 × 700 pt at 180°. Duplicate changed the count from three to four; undo and redo changed it back and forward. Rotation and its undo/redo restored the displayed rotation. Merge, remove and extract outputs reopened in the existing PDFium preview. The organizer presents text-and-control rows, not rendered page thumbnails, so thumbnail decode/cache behavior was not part of this check.

## Required matrix — not run

| Pages | Organizer UI open/scroll/reorder | Undo/redo | Duration | Peak memory | Status |
|---:|---|---|---|---|---|
| 10 | Not measured | Not measured | — | — | Pending |
| 50 | Not measured | Not measured | — | — | Pending |
| 100 | Not measured | Not measured | — | — | Pending |
| 200 | Not measured in organizer UI | Engine cancellation only, separate proof | — | — | Pending |

The 10/50/100/200-page requirements remain unverified. No UI responsiveness, memory, reorder, or visual quality claims are made for those sizes. The single emulator does not cover physical low-memory devices.
