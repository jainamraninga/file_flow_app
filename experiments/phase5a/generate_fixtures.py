"""Generate self-authored, deterministic DOCX fixtures for Phase 5A.

All artwork is original and generated locally; no third-party document samples are used.
"""
from __future__ import annotations

import struct
import zlib
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile


ROOT = Path(__file__).parent / "fixtures"


def xml_escape(value: str) -> str:
    return (value.replace("&", "&amp;").replace("<", "&lt;")
            .replace(">", "&gt;").replace('"', "&quot;"))


def png_bytes(width: int = 320, height: int = 140) -> bytes:
    """Create an original, simple RGB color-block image used as an image-placement probe."""
    rows = []
    for y in range(height):
        row = bytearray([0])
        for x in range(width):
            if x < width // 2:
                row.extend((35, 105 + (y * 80 // height), 180))
            else:
                row.extend((230, 175 - (y * 60 // height), 55))
        rows.append(bytes(row))

    def chunk(kind: bytes, data: bytes) -> bytes:
        return (struct.pack(">I", len(data)) + kind + data
                + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF))

    return (b"\x89PNG\r\n\x1a\n"
            + chunk(b"IHDR", struct.pack(">2I5B", width, height, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(b"".join(rows), 9))
            + chunk(b"IEND", b""))


def run_xml() -> str:
    return '<w:r><w:rPr><w:rFonts w:ascii="Aptos" w:hAnsi="Aptos"/><w:sz w:val="22"/></w:rPr><w:t xml:space="preserve">' \
        + xml_escape("FileFlow DOCX fixture paragraph: selectable source text, mixed formatting, and a repeatable layout probe. " * 3) \
        + "</w:t></w:r>"


def make_docx(path: Path, complex_doc: bool) -> None:
    body = []
    body.append('<w:p><w:pPr><w:pStyle w:val="Title"/></w:pPr><w:r><w:t>FileFlow DOCX → PDF Feasibility Fixture</w:t></w:r></w:p>')
    body.append('<w:p><w:pPr><w:pStyle w:val="Heading1"/></w:pPr><w:r><w:t>Plain text, headings, and font fallback</w:t></w:r></w:p>')
    body.append('<w:p><w:r><w:rPr><w:b/><w:color w:val="1F4E79"/></w:rPr><w:t>Bold blue lead.</w:t></w:r><w:r><w:t xml:space="preserve"> Regular text follows to test run boundaries and wrapping in a deliberately uninstalled Aptos font.</w:t></w:r></w:p>')
    if complex_doc:
        body.append('<w:p><w:pPr><w:pStyle w:val="Heading1"/></w:pPr><w:r><w:t>Table and image content</w:t></w:r></w:p>')
        rows = []
        for row in (("Field", "Expected content", "Check"),
                    ("Heading", "Heading 1", "Blue/bold"),
                    ("Table", "Three columns with borders", "Readable cells"),
                    ("Image", "Original generated artwork", "Image placement"),
                    ("Header/footer", "Both on each page", "Repeated")):
            cells = "".join(f'<w:tc><w:tcPr><w:tcW w:w="3200" w:type="dxa"/></w:tcPr><w:p><w:r><w:t>{xml_escape(cell)}</w:t></w:r></w:p></w:tc>' for cell in row)
            rows.append(f"<w:tr>{cells}</w:tr>")
        table = ('<w:tbl><w:tblPr><w:tblBorders><w:top w:val="single" w:sz="8"/><w:left w:val="single" w:sz="8"/><w:bottom w:val="single" w:sz="8"/><w:right w:val="single" w:sz="8"/><w:insideH w:val="single" w:sz="6"/><w:insideV w:val="single" w:sz="6"/></w:tblBorders></w:tblPr>'
                 '<w:tblGrid><w:gridCol w:w="2400"/><w:gridCol w:w="4800"/><w:gridCol w:w="2400"/></w:tblGrid>'
                 + "".join(rows) + "</w:tbl>")
        body.append(table)
        body.append('<w:p><w:r><w:t>Image immediately below the table:</w:t></w:r></w:p>')
        body.append('<w:p><w:r><w:drawing><wp:inline><wp:extent cx="4572000" cy="2000250"/><wp:docPr id="1" name="Original color block"/><a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture"><pic:pic><pic:nvPicPr><pic:cNvPr id="0" name="fixture.png"/><pic:cNvPicPr/></pic:nvPicPr><pic:blipFill><a:blip r:embed="rId3"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill><pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="4572000" cy="2000250"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>')
        body.append('<w:p><w:pPr><w:pStyle w:val="Heading1"/></w:pPr><w:r><w:t>Multiple page and mixed formatting probe</w:t></w:r></w:p>')
        for page in range(1, 4):
            if page > 1:
                body.append('<w:p><w:r><w:br w:type="page"/></w:r></w:p>')
            body.append(f'<w:p><w:r><w:rPr><w:b/></w:rPr><w:t>Section {page}</w:t></w:r></w:p>')
            body.append(f'<w:p>{run_xml()}</w:p>')
            body.append(f'<w:p><w:r><w:rPr><w:i/><w:color w:val="7030A0"/></w:rPr><w:t>Italic purple line for run formatting check — page {page}.</w:t></w:r></w:p>')
    else:
        body.append('<w:p><w:r><w:t>This short fixture should remain a single page, with selectable text and no special dependencies.</w:t></w:r></w:p>')

    sect = '<w:sectPr><w:headerReference w:type="default" r:id="rId1"/><w:footerReference w:type="default" r:id="rId2"/><w:pgSz w:w="12240" w:h="15840"/><w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134" w:header="567" w:footer="567" w:gutter="0"/></w:sectPr>'
    document = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
        'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
        'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"><w:body>'
        + "".join(body) + sect + '</w:body></w:document>')
    rels = ('<?xml version="1.0" encoding="UTF-8"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/header" Target="header1.xml"/>'
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/footer" Target="footer1.xml"/>'
        + ('<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/fixture.png"/>' if complex_doc else '')
        + '</Relationships>')
    content_types = ('<?xml version="1.0" encoding="UTF-8"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        + ('<Default Extension="png" ContentType="image/png"/>' if complex_doc else '')
        + '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
        '<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
        '<Override PartName="/word/header1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml"/>'
        '<Override PartName="/word/footer1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml"/>'
        '</Types>')
    styles = ('<?xml version="1.0" encoding="UTF-8"?>'
        '<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
        '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/><w:rPr><w:rFonts w:ascii="Aptos" w:hAnsi="Aptos"/><w:sz w:val="22"/></w:rPr></w:style>'
        '<w:style w:type="paragraph" w:styleId="Title"><w:name w:val="Title"/><w:pPr><w:spacing w:after="300"/></w:pPr><w:rPr><w:b/><w:sz w:val="34"/><w:color w:val="17365D"/></w:rPr></w:style>'
        '<w:style w:type="paragraph" w:styleId="Heading1"><w:name w:val="heading 1"/><w:basedOn w:val="Normal"/><w:pPr><w:keepNext/></w:pPr><w:rPr><w:b/><w:sz w:val="28"/><w:color w:val="1F4E79"/></w:rPr></w:style>'
        '</w:styles>')
    header = ('<?xml version="1.0" encoding="UTF-8"?>'
        '<w:hdr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:p><w:r><w:rPr><w:i/><w:color w:val="666666"/></w:rPr><w:t>FileFlow Phase 5A self-authored fixture · header</w:t></w:r></w:p></w:hdr>')
    footer = ('<?xml version="1.0" encoding="UTF-8"?>'
        '<w:ftr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:p><w:pPr><w:jc w:val="center"/></w:pPr><w:r><w:t>Reference conversion check · footer</w:t></w:r></w:p></w:ftr>')
    with ZipFile(path, "w", ZIP_DEFLATED) as archive:
        archive.writestr("[Content_Types].xml", content_types)
        archive.writestr("_rels/.rels", '<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>')
        archive.writestr("word/document.xml", document)
        archive.writestr("word/_rels/document.xml.rels", rels)
        archive.writestr("word/styles.xml", styles)
        archive.writestr("word/header1.xml", header)
        archive.writestr("word/footer1.xml", footer)
        if complex_doc:
            archive.writestr("word/media/fixture.png", png_bytes())


def main() -> None:
    ROOT.mkdir(parents=True, exist_ok=True)
    make_docx(ROOT / "basic-text-heading.docx", complex_doc=False)
    make_docx(ROOT / "complex-table-image-multipage.docx", complex_doc=True)
    (ROOT / "invalid-not-a-docx.docx").write_bytes(b"not a ZIP package or Word document\x00\xff")
    (ROOT / "README.md").write_text(
        "# Phase 5A fixture provenance\n\n"
        "These DOCX files and the embedded color-block PNG are authored locally by "
        "`../generate_fixtures.py` for this feasibility experiment. They contain no "
        "third-party content. `Aptos` is an intentional font-substitution probe.\n",
        encoding="utf-8",
    )


if __name__ == "__main__":
    main()
