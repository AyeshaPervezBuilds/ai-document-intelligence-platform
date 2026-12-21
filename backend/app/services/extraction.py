"""Text extraction from PDF, DOCX, and TXT files.

Each extractor returns a list of "pages" — each page has:
- page_number: 1-indexed page number (or None for formats without pages)
- text: the raw text content of that page
- char_start / char_end: position in the full concatenated text

Preserving page numbers is what enables citation-grounded answers later.
"""
from pathlib import Path
from typing import TypedDict

from docx import Document as DocxDocument
from docx.table import Table as DocxTable
from docx.text.paragraph import Paragraph as DocxParagraph
from pypdf import PdfReader


class ExtractedPage(TypedDict):
    page_number: int | None
    text: str
    char_start: int
    char_end: int


def extract_text(file_path: str, content_type: str) -> tuple[str, list[ExtractedPage]]:
    """Extract text from a document.

    Returns:
        (full_text, pages) where full_text is the concatenation of all pages,
        and pages is a list of ExtractedPage dicts with character offsets.
    """
    path = Path(file_path)
    if not path.exists():
        raise FileNotFoundError(f"File not found: {file_path}")

    if content_type == "application/pdf":
        return _extract_pdf(path)
    elif content_type == "text/plain":
        return _extract_txt(path)
    elif content_type == (
        "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
    ):
        return _extract_docx(path)
    else:
        raise ValueError(f"Unsupported content type: {content_type}")


def _extract_pdf(path: Path) -> tuple[str, list[ExtractedPage]]:
    """Extract text from PDF, one entry per page."""
    reader = PdfReader(str(path))
    pages: list[ExtractedPage] = []
    full_parts: list[str] = []
    cursor = 0

    for i, page in enumerate(reader.pages, start=1):
        text = page.extract_text() or ""
        if not text.strip():
            continue  # skip empty pages
        # add a page separator to keep chunks from bleeding across pages
        if full_parts:
            full_parts.append("\n\n")
            cursor += 2
        start = cursor
        full_parts.append(text)
        cursor += len(text)
        pages.append(
            ExtractedPage(
                page_number=i,
                text=text,
                char_start=start,
                char_end=cursor,
            )
        )

    return "".join(full_parts), pages


def _extract_txt(path: Path) -> tuple[str, list[ExtractedPage]]:
    """Extract text from plain text file (treated as a single page)."""
    text = path.read_text(encoding="utf-8", errors="ignore")
    pages: list[ExtractedPage] = [
        ExtractedPage(
            page_number=None,
            text=text,
            char_start=0,
            char_end=len(text),
        )
    ]
    return text, pages


def _iter_docx_blocks(parent):
    """Yield paragraphs and tables of a document or table cell, in reading order."""
    root = parent._tc if hasattr(parent, "_tc") else parent.element.body
    for child in root.iterchildren():
        if child.tag.endswith("}p"):
            yield DocxParagraph(child, parent)
        elif child.tag.endswith("}tbl"):
            yield DocxTable(child, parent)


def _docx_table_lines(table) -> list:
    """One line per table row; cells joined with ' | '. Merged cells are counted once.
    A row where every cell holds a single character (a word spelled out cell by cell)
    is joined into plain text, with an empty cell read as a space."""
    lines = []
    for row in table.rows:
        seen, texts = [], []
        for cell in row.cells:
            if any(cell._tc is s for s in seen):
                continue
            seen.append(cell._tc)
            texts.append(" ".join(l.strip() for l in _docx_block_lines(cell)))
        if len(texts) >= 5 and all(len(t) <= 1 for t in texts):
            line = "".join(t if t else " " for t in texts).strip()
        else:
            line = " | ".join(t for t in texts if t)
        if line:
            lines.append(line)
    return lines


def _docx_block_lines(parent) -> list:
    out = []
    for block in _iter_docx_blocks(parent):
        if isinstance(block, DocxParagraph):
            if block.text.strip():
                out.append(block.text)
        else:
            out.extend(_docx_table_lines(block))
    return out


def _extract_docx(path: Path) -> tuple[str, list[ExtractedPage]]:
    """Extract text from DOCX. DOCX has no page concept, so treated as one page."""
    doc = DocxDocument(str(path))
    text = "\n\n".join(_docx_block_lines(doc))
    if not text.strip():
        raise ValueError("No extractable text found in DOCX")
    pages: list[ExtractedPage] = [
        ExtractedPage(
            page_number=None,
            text=text,
            char_start=0,
            char_end=len(text),
        )
    ]
    return text, pages  