# Roadmap

1. Foundation: navigation, themes, tool catalogue, file selection, and storage — complete.
2. Basic offline conversions: Image to PDF, PDF to JPG/PNG, Text to PDF, and PNG/JPG format conversion — implemented and manually checked offline; see `DEVELOPMENT_STATUS.md`.
3. PDF organization: structural implementation and engine proof passed. Stress tests now measure synthetic 10/50/100/200-page organizer loads and output, but drag reorder and broad visual/fidelity checks are not accepted. Insert Pages UI failed; see `MANUAL_ACCEPTANCE_REPORT.md`.
4. PDF analysis/compression/metadata/flattening and batch compression: implemented on the existing engine. Phase 4 release is on hold pending Insert Pages diagnosis, verified organizer reorder, active batch cancellation, and the real-world compression matrix. See `PHASE_4_READINESS.md`.
5. Office conversion engine evaluation and proofs of concept (not started; Phase 4 remains open).
6. PDF annotations and editing.
7. PDF security and metadata tools.
8. Scanning and OCR.
9. Optional local AI.
10. Release hardening, performance, accessibility, and broader device validation.

Repair PDF is deferred. Permanent qpdf integration is deferred and remains isolated on the experiment branch. Phase 4 is not complete; Phase 5 has not started.
