# Roadmap

1. Foundation: navigation, themes, tool catalogue, file selection, and storage — complete.
2. Basic offline conversions: Image to PDF, PDF to JPG/PNG, Text to PDF, and PNG/JPG format conversion — implemented and manually checked offline; see `DEVELOPMENT_STATUS.md`.
3. PDF organization: structural editing is implemented. Insert Pages and exact-position moves pass targeted Android checks; drag reordering is disabled above 50 pages because long-distance placement was unreliable. Prior synthetic organizer measurements remain in `PDF_ORGANIZER_STRESS_TESTS.md`.
4. PDF analysis/compression/metadata/flattening and batch compression: implemented on the existing engine. A bounded Phase 4 release candidate is prepared; its measured scope and remaining untested cases are in `PHASE_4_READINESS.md` and `COMPRESSION_BENCHMARKS.md`.
5. Office conversion engine evaluation and proofs of concept (not started; Phase 4 remains open).
6. PDF annotations and editing.
7. PDF security and metadata tools.
8. Scanning and OCR.
9. Optional local AI.
10. Release hardening, performance, accessibility, and broader device validation.

Repair PDF is deferred. Permanent qpdf integration is deferred and remains isolated on the experiment branch. Phase 4 is not complete; Phase 5 has not started.

## Phase 4G status (2026-12-02)

Final deterministic acceptance remains **RELEASE ON HOLD**. The Android large-item cancellation workflow now has one observed pass around native compression, with source/original outputs preserved and no cancelled output published; native mid-call interruption is not proven. Android retry after a recoverable transient error remains unverified. The 200-page last-to-first drag did not reach the requested first position, and repeated middle moves plus multi-move undo/redo are outstanding. A repeatable development-only benchmark harness exists, but the representative content/size/preset matrix, three-run measurements, and PDFium visual quality checks were not executed. Phase 5 remains not started.

## Phase 4I release-candidate status (2026-12-03)

Phase 4 is prepared as a bounded release candidate on `release/phase-4-stable`. Drag reordering is disabled above 50 pages; exact-position moves and undo/redo remain available. Offline release acceptance covered batch save/history, boundary cancellation, insertion and multi-edit organizer ordering. A small legally reusable real-photo/scanned-page corpus completed all four presets in three repeats with PDFium comparisons. The measured corpus does not cover large-file size tiers or forms/annotations and does not provide universal quality guarantees. qpdf/Repair PDF remain deferred; no Phase 5 work has started. See `PHASE_4_READINESS.md` for final validation and the release recommendation.
