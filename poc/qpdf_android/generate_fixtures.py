#!/usr/bin/env python3
"""Generate deterministic, locally created qpdf POC PDFs; no network inputs."""

from pathlib import Path
import random

from PIL import Image

OUT = Path(__file__).parent / "fixtures"
OUT.mkdir(parents=True, exist_ok=True)


def pdf(objects: dict[int, bytes]) -> bytes:
    data = bytearray(b"%PDF-1.7\n%\xe2\xe3\xcf\xd3\n")
    offsets = [0] * (max(objects) + 1)
    for number, body in sorted(objects.items()):
        offsets[number] = len(data)
        data.extend(f"{number} 0 obj\n".encode())
        data.extend(body)
        data.extend(b"\nendobj\n")
    xref = len(data)
    data.extend(f"xref\n0 {len(offsets)}\n".encode())
    data.extend(b"0000000000 65535 f \n")
    for offset in offsets[1:]:
        data.extend(f"{offset:010d} 00000 n \n".encode())
    data.extend(
        f"trailer\n<< /Size {len(offsets)} /Root 1 0 R >>\n"
        f"startxref\n{xref}\n%%EOF\n".encode()
    )
    return bytes(data)


def text_pdf(page_count: int = 1, vector: bool = False,
             page_specs: list[tuple[int, int, int]] | None = None) -> bytes:
    if page_specs is not None:
        page_count = len(page_specs)
    objects: dict[int, bytes] = {
        1: b"<< /Type /Catalog /Pages 2 0 R >>",
        2: (f"<< /Type /Pages /Kids [{' '.join(f'{3 + i * 2} 0 R' for i in range(page_count))}] "
            f"/Count {page_count} >>").encode(),
        1000: b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
    }
    for index in range(page_count):
        page_id = 3 + index * 2
        content_id = page_id + 1
        lines = [
            "BT /F1 20 Tf 72 740 Td (FILEFLOW SELECTABLE TEXT PAGE %03d) Tj ET" % (index + 1),
        ]
        if vector:
            lines += ["0.1 0.3 0.8 RG 2 w", "72 700 m 520 700 l S", "1 0 0 rg 72 600 80 80 re f"]
            for line in range(40):
                y = 580 - line * 10
                lines.append(f"0.2 0.2 0.2 RG {72 + line} {y} m {500 - line} {y - 6} l S")
        stream = ("\n".join(lines) + "\n").encode()
        width, height, rotation = page_specs[index] if page_specs else (612, 792, 0)
        objects[page_id] = (
            f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 {width} {height}] /Rotate {rotation} ".encode()
            + b"/Resources << /Font << /F1 1000 0 R >> >> "
            + f"/Contents {content_id} 0 R >>".encode()
        )
        objects[content_id] = f"<< /Length {len(stream)} >>\nstream\n".encode() + stream + b"endstream"
    return pdf(objects)


def image_pdf(page_count: int = 1) -> bytes:
    objects: dict[int, bytes] = {
        1: b"<< /Type /Catalog /Pages 2 0 R >>",
        2: f"<< /Type /Pages /Kids [{' '.join(f'{3 + i * 3} 0 R' for i in range(page_count))}] /Count {page_count} >>".encode(),
    }
    for index in range(page_count):
        rng = random.Random(4217 + index)
        image = Image.frombytes("RGB", (1600, 2200), rng.randbytes(1600 * 2200 * 3))
        image_path = OUT / "_image.jpg"
        image.save(image_path, format="JPEG", quality=92)
        jpeg = image_path.read_bytes()
        image_path.unlink()
        page_id, content_id, image_id = 3 + index * 3, 4 + index * 3, 5 + index * 3
        content = b"q 612 0 0 792 0 0 cm /Im0 Do Q\n"
        objects[page_id] = (
            f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources "
            f"<< /XObject << /Im0 {image_id} 0 R >> >> /Contents {content_id} 0 R >>".encode()
        )
        objects[content_id] = f"<< /Length {len(content)} >>\nstream\n".encode() + content + b"endstream"
        objects[image_id] = (
            f"<< /Type /XObject /Subtype /Image /Width 1600 /Height 2200 /ColorSpace /DeviceRGB "
            f"/BitsPerComponent 8 /Filter /DCTDecode /Length {len(jpeg)} >>\nstream\n".encode()
            + jpeg + b"\nendstream"
        )
    return pdf(objects)


def form_pdf() -> bytes:
    content = b"BT /F1 18 Tf 72 740 Td (FORM AND ANNOTATION TEST) Tj ET\n"
    return pdf({
        1: b"<< /Type /Catalog /Pages 2 0 R /AcroForm << /Fields [6 0 R] /NeedAppearances true >> >>",
        2: b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        3: b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 5 0 R >> >> /Contents 4 0 R /Annots [6 0 R 7 0 R] >>",
        4: f"<< /Length {len(content)} >>\nstream\n".encode() + content + b"endstream",
        5: b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
        6: b"<< /Type /Annot /Subtype /Widget /FT /Tx /T (SampleField) /V (KEEP_THIS_FORM_VALUE) /Rect [72 680 250 710] /P 3 0 R /F 4 >>",
        7: b"<< /Type /Annot /Subtype /Text /Rect [280 680 300 700] /Contents (KEEP_THIS_ANNOTATION) /Name /Comment >>",
    })


def damage_first_xref_offset(source: bytes, delta: int = 777) -> bytes:
    damaged = bytearray(source)
    xref_pos = damaged.index(b"xref\n")
    first_entry = damaged.index(
        b"\n", damaged.index(b"\n", xref_pos + 5) + 1
    ) + 1
    first_object_offset = int(damaged[first_entry:first_entry + 10])
    damaged[first_entry:first_entry + 10] = f"{first_object_offset + delta:010d}".encode()
    return bytes(damaged)


def signed_pdf() -> bytes:
    from datetime import datetime, timezone
    from cryptography import x509
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import rsa
    from cryptography.hazmat.primitives.serialization import pkcs7
    from cryptography.x509.oid import NameOID

    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "FileFlow POC Self-Signed Test")])
    now = datetime.now(timezone.utc)
    cert = (x509.CertificateBuilder().subject_name(name).issuer_name(name).public_key(key.public_key())
            .serial_number(x509.random_serial_number()).not_valid_before(now).not_valid_after(now.replace(year=now.year + 1))
            .sign(key, hashes.SHA256()))
    content = b"BT /F1 18 Tf 72 740 Td (SIGNED PDF TEST) Tj ET\n"
    objects = {
        1: b"<< /Type /Catalog /Pages 2 0 R /AcroForm << /Fields [6 0 R] /SigFlags 3 >> >>",
        2: b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        3: b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 5 0 R >> >> /Contents 4 0 R /Annots [6 0 R] >>",
        4: f"<< /Length {len(content)} >>\nstream\n".encode() + content + b"endstream",
        5: b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
        6: b"<< /Type /Annot /Subtype /Widget /FT /Sig /T (SelfSignedSignature) /Rect [72 680 250 710] /P 3 0 R /V 7 0 R >>",
        7: b"<< /Type /Sig /Filter /Adobe.PPKLite /SubFilter /adbe.pkcs7.detached /ByteRange [0000000000 0000000000 0000000000 0000000000] /Contents <" + b"0" * 8192 + b"> >>",
    }
    raw = bytearray(pdf(objects))
    marker = b"/ByteRange [0000000000 0000000000 0000000000 0000000000]"
    br_start = raw.index(marker) + len(b"/ByteRange [")
    content_start = raw.index(b"<" + b"0" * 8192 + b">", br_start)
    content_end = content_start + 8194
    ranges = (0, content_start, content_end, len(raw) - content_end)
    br = " ".join(f"{n:010d}" for n in ranges).encode()
    raw[br_start:br_start + len(br)] = br
    signed_data = bytes(raw[:content_start] + raw[content_end:])
    cms = (pkcs7.PKCS7SignatureBuilder().set_data(signed_data).add_signer(cert, key, hashes.SHA256())
           .sign(serialization.Encoding.DER, [pkcs7.PKCS7Options.DetachedSignature, pkcs7.PKCS7Options.Binary]))
    if len(cms) > 4096:
        raise RuntimeError("CMS signature exceeds reserved PDF signature space")
    raw[content_start + 1:content_start + 1 + len(cms) * 2] = cms.hex().upper().encode()
    return bytes(raw)


small = text_pdf()
(OUT / "valid_text.pdf").write_bytes(small)
(OUT / "valid_vector.pdf").write_bytes(text_pdf(vector=True))
(OUT / "damaged_xref_vector_font.pdf").write_bytes(
    damage_first_xref_offset(text_pdf(vector=True)))
(OUT / "valid_medium_60_pages.pdf").write_bytes(text_pdf(page_count=60, vector=True))
(OUT / "mixed_page_sizes_rotations.pdf").write_bytes(
    text_pdf(vector=True, page_specs=[(612, 792, 0), (842, 595, 90), (500, 700, 180)]))
(OUT / "valid_image_heavy.pdf").write_bytes(image_pdf())
(OUT / "damaged_xref_image.pdf").write_bytes(
    damage_first_xref_offset(image_pdf()))
(OUT / "valid_medium_images_4_pages.pdf").write_bytes(image_pdf(page_count=4))
(OUT / "large_cancel_10_pages.pdf").write_bytes(image_pdf(page_count=10))
(OUT / "annotations_forms.pdf").write_bytes(form_pdf())
(OUT / "damaged_xref_forms_annotations.pdf").write_bytes(
    damage_first_xref_offset(form_pdf()))
(OUT / "digitally_signed_self_signed.pdf").write_bytes(signed_pdf())

(OUT / "damaged_xref_offset.pdf").write_bytes(damage_first_xref_offset(small))

bad_startxref = small.rsplit(b"startxref\n", 1)[0] + b"startxref\n0\n%%EOF\n"
(OUT / "damaged_startxref_trailer.pdf").write_bytes(bad_startxref)
(OUT / "truncated.pdf").write_bytes(small[:-36])
(OUT / "invalid_random_bytes.pdf").write_bytes(bytes(random.Random(80).randrange(256) for _ in range(2048)))
print("Generated:", *(f"{p.name}={p.stat().st_size}" for p in sorted(OUT.glob("*.pdf"))), sep="\n  ")
