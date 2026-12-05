# Roadmap

1. Foundation: navigation, themes, tool catalogue, file selection, and storage — complete.
2. Basic offline conversions: Image to PDF, PDF to JPG/PNG, Text to PDF, and PNG/JPG format conversion — implemented and manually checked offline; see `DEVELOPMENT_STATUS.md`.
3. PDF organization: structural editing is implemented. Insert Pages and exact-position moves pass targeted Android checks; drag reordering is disabled above 50 pages because long-distance placement was unreliable. Prior synthetic organizer measurements remain in `PDF_ORGANIZER_STRESS_TESTS.md`.
4. PDF analysis/compression/metadata/flattening and batch compression: complete for the approved bounded Phase 4 scope on the existing engine; merged to `main`. Undeveloped edge cases and untested matrices remain listed in `PHASE_4_READINESS.md`, `COMPRESSION_BENCHMARKS.md`, and `KNOWN_LIMITATIONS.md`.
5. Office conversion development is deferred; no Office engine experiment or implementation is active.
6. PDF annotations and editing: Phase 6A/6B freehand drawing, Phase 6C.1 text selection/copy, Phase 6D.2 visual text objects, Phase 6D.3 image insertion/manipulation, and Phase 6D.4 text watermarks are implemented on `feature/phase-6a-pdf-editor`. Phase 6D.4.2 generated local fixtures, added deterministic Flutter/Android integration coverage, build-identity and memory-sampling scripts, and passed the bounded offline ARM64 production-picker/image-resize/text-watermark/export/PDFium/History smoke. Share-sheet and broader device/document coverage remain unverified. Image watermarks are implemented on `feature/phase-6a-pdf-editor` in Phase 6D.4.3: foreground, removable visual Stamp annotations with PNG/JPEG selection, transparency, opacity, placement presets, page ranges, preview and shared undo/redo. The bounded offline ARM64 release smoke verified picker, custom pages 2 and 4, page-2 PDFium preview, export, Android save, unchanged input SHA-256 and one History row. Final-release manual undo/redo, share sheet, cancellation and background execution remain not tested. Page numbering, arbitrary object rotation, and native text markup remain unavailable.
7. PDF security and metadata tools.
8. Scanning and OCR.
9. Optional local AI.
10. Release hardening, performance, accessibility, and broader device validation.

Repair PDF is deferred. Permanent qpdf integration is deferred and remains isolated on the experiment branch. Phase 4 is complete for its bounded approved scope; Phase 5 Office conversion work is deferred. Phase 6D.3/6D.4 remain on the feature branch and have not been merged to `main`; see `PHASE_6D3_IMPLEMENTATION.md`, `PHASE_6D3_1_VALIDATION.md`, `PHASE_6D4_IMPLEMENTATION.md`, `PHASE_6D4_1_ACCEPTANCE.md`, and `PHASE_6D4_2_ACCEPTANCE_INFRASTRUCTURE.md`. Do not start Phase 6D.5 before approval.

## Phase 4G status (2026-12-02)

Final deterministic acceptance remains **RELEASE ON HOLD**. The Android large-item cancellation workflow now has one observed pass around native compression, with source/original outputs preserved and no cancelled output published; native mid-call interruption is not proven. Android retry after a recoverable transient error remains unverified. The 200-page last-to-first drag did not reach the requested first position, and repeated middle moves plus multi-move undo/redo are outstanding. A repeatable development-only benchmark harness exists, but the representative content/size/preset matrix, three-run measurements, and PDFium visual quality checks were not executed. Phase 5 remains not started.

## Phase 4I release-candidate status (2026-12-03)

Phase 4 is merged to `main` as `9f085b2` and complete for the bounded approved scope. Drag reordering is disabled above 50 pages; exact-position moves and undo/redo remain available. Offline release acceptance covered batch save/history, boundary cancellation, insertion and multi-edit organizer ordering. A small legally reusable real-photo/scanned-page corpus completed all four presets in three repeats with PDFium comparisons. The measured corpus does not cover large-file size tiers or forms/annotations and does not provide universal quality guarantees. qpdf/Repair PDF remain deferred. Office conversion planning is prepared; implementation has not started. See `PHASE_4_READINESS.md` for final validation and limitations.
