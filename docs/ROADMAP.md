# Roadmap

1. Foundation: navigation, themes, tool catalogue, file selection, and storage — complete.
2. Basic offline conversions: Image to PDF, PDF to JPG/PNG, Text to PDF, and PNG/JPG format conversion — implemented and manually checked offline; see `DEVELOPMENT_STATUS.md`.
3. PDF organization: implementation and offline engine proof passed. Emulator checks remain for each user-facing tool flow and organizer stress sizes (10–200 pages); forms/annotations/signature preservation remain unverified.
4. PDF analysis/compression/metadata/flattening and batch compression: implemented using the existing engine APIs. Batch flow has automated unit coverage. Phase 4 remains incomplete pending Android batch UI acceptance, the compression benchmark matrix, memory/performance measurements, and outstanding Phase 3 UI/stress checks. See `PHASE_4_READINESS.md`.
5. Office conversion engine evaluation and proofs of concept (not started; Phase 4 acceptance remains open).
6. PDF annotations and editing.
7. PDF security and metadata tools.
8. Scanning and OCR.
9. Optional local AI.
10. Release hardening, performance, accessibility, and broader device validation.

Phase 4 is not complete; Phase 5 has not started.
