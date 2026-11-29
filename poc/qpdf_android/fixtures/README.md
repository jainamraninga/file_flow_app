# POC fixture provenance

The generated PDF fixtures in this directory are test-only, created by `../generate_fixtures.py` using synthetic text, vector shapes, generated image patterns, and standard PDF structures. The script creates the damaged cross-reference/trailer, truncation, random-byte, annotation/form, mixed-page geometry and self-signed signature cases locally. The self-signed certificate and signature are synthetic and have no real identity or trust.

`password_protected_upstream_qpdf.pdf` is copied from qpdf 12.4.2's official test data (`encrypted-40-bit-R3.pdf`), distributed with qpdf's source under the project license. Its fixture user password is `623`. The qpdf source archive checksum and license are recorded in [`docs/QPDF_ANDROID_POC.md`](../../../docs/QPDF_ANDROID_POC.md).

Fixtures are deliberately small except the named medium/large image files. They cover selected behaviors and are not a representative corpus of production PDFs.
