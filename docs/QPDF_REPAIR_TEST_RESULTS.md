# qpdf repair fixture results

Tests ran on the isolated qpdf Flutter example using an ARM64 Android emulator and its pdfrx/PDFium viewer. qpdf 12.4.2 operates offline. Each recovery writes a separate output; source files are preserved. A result is called repaired only if the output exists, qpdf reopens it without structural warnings, page count and ordered page boxes/rotation match, and the output can be reopened by PDFium. Text and annotation/form checks are reported separately.

Fixture generation and provenance are described in [`poc/qpdf_android/fixtures/README.md`](../poc/qpdf_android/fixtures/README.md). For comparison, the production Rust engine's `PdfOptimizationService.analyze` was run on the same files. That API has no structural warning/recovery result; “opened” means its analysis completed, not that it certified the file as valid.

| Fixture | qpdf input result | Recovery result | PDFium / preservation checks | Existing Rust analysis |
|---|---|---|---|---|
| `valid_text.pdf` | Valid; 1 page | Not needed | Opens; selectable text preserved | Opens; 1 page |
| `valid_vector.pdf` | Valid; 1 page | Not needed | Opens | Opens; 1 page |
| `valid_image_heavy.pdf` | Valid; 1 page | Not needed | Opens; image-only, text check N/A | Opens; 1 page |
| `valid_medium_60_pages.pdf` | Fixture generated; no recorded qpdf run | Not measured | Not measured | Not measured |
| `valid_medium_images_4_pages.pdf` (13.68 MB) | Valid; 4 pages | Not needed | PDFium opens; image-only | Not separately run in Rust comparison |
| `damaged_xref_offset.pdf` | Damaged; object offset mismatch | Recovered with warnings; output revalidated | PDFium opens; selectable text preserved | Opens for analysis, no diagnostics |
| `damaged_startxref_trailer.pdf` | Damaged; `startxref` missing/unlocatable | Recovered with warnings; output revalidated | PDFium opens; selectable text preserved | Opens for analysis, no diagnostics |
| `truncated.pdf` | Parser could see 1 page with warnings | Rejected: rewritten output failed strict validation (`/Size` missing); no output accepted | Not counted as repaired | Opens for analysis, no diagnostics |
| `invalid_random_bytes.pdf` | Unreadable; no trailer dictionary | No output | No output to open | Fails with `PdfCorrupted: Invalid cross-reference table` |
| `password_protected_upstream_qpdf.pdf` | Valid with password `623` | Rewritten and revalidated using same password | PDFium opens with password; text preserved | Fails without password: `PdfPasswordRequired` |
| `annotations_forms.pdf` | Valid | Not needed | PDFium opens; 2 annotations and 1 form field preserved; text preserved | Opens; 2 annotations, 1 field |
| `digitally_signed_self_signed.pdf` | Valid; signed | Rewrite is explicitly reported as signature-invalidating | PDFium opens; page/text and annotation/form counts preserved; signature cannot remain valid after rewrite | Opens; signature field detected |
| `mixed_page_sizes_rotations.pdf` | Valid; 3 pages | Not needed | Order, dimensions and rotations retained: 612×792/0°, 842×595/90°, 500×700/180°; text preserved | Not separately run in Rust comparison |
| `large_cancel_10_pages.pdf` (34.20 MB) | Valid; 10 pages | Controlled cancellation during native writer window | Cancellation waits for JNI return; partial output removed; no accepted output | Not separately run in Rust comparison |
| `damaged_xref_vector_font.pdf` | Damaged cross-reference; object offset mismatch | Recovered with warnings; output revalidated | PDFium opens and exact selectable text survives | Not rerun in this hardening pass |
| `damaged_xref_image.pdf` (3.42 MB) | Damaged cross-reference; object offset mismatch | Recovered with warnings; output revalidated | PDFium opens; image-bearing page retained | Not rerun in this hardening pass |
| `damaged_xref_forms_annotations.pdf` | Damaged cross-reference; object offset mismatch | Recovered with warnings; output revalidated | PDFium opens; 2 annotations and 1 form field preserved | Not rerun in this hardening pass |
| 32 MiB random malformed input | Unreadable; no trailer dictionary (1,134 ms on this run) | Rejected; no output or temp file | Not applicable | Not run |
| Missing / wrong password | Rejected explicitly as `password_required` / `incorrect_password` | No output | Not applicable | Not run |
| Correct password `623` | Encrypted input accepted | Rewritten and revalidated while retaining encryption | PDFium opens with the same password | Existing Rust engine reports password required without a password |

## Interpretation

qpdf provides useful explicit structural warnings and a controlled rewrite path for the two tested cross-reference damage patterns. The existing Rust parser completed analysis on those same cases, so qpdf does not unlock basic opening there; its observed added capability is actionable diagnostics and a separately revalidated recovered copy. The truncated fixture is a useful negative: input parsing alone did not imply a valid repaired output. Random bytes were rejected by both engines.

The annotation/form and page-geometry checks are narrow fixtures. They do not establish preservation for all PDF features. Signed PDFs must be treated as signature-invalidated after any rewrite, even when the signature widget remains present. The medium image and cancellation cases are performance/cancellation probes, not corruption-recovery cases.

No claim is made for unsupported/unrecorded fixtures, nor for all qpdf-recoverable damage classes.

## Hardening rerun (2026-11-30)

Six Android integration tests passed on `emulator-5554`, API 37 ARM64 Google Play 16 KB page-size image. The tested damaged xref variants above reopened through PDFium. The 32 MiB malformed random file was rejected in 1,134 ms without publishing a result. Missing and incorrect passwords returned distinct statuses, and correct-password output reopened with encryption intact. Cancellation during a test-only native writer hold waited for native return and removed both the output and temporary file. Existing destinations remained unchanged. The run printed repeated PSS deltas of `5,872, 5,168, 6,464, 6,688, 16 kB`; these are noisy process-wide sampled PSS deltas (Flutter + PDFium + app + native allocations), not qpdf heap measurements, and do not demonstrate a memory leak or prove its absence.
