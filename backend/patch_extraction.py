"""One-time patch: make DOCX extraction read tables, not just paragraphs.

Run from the backend folder:  python patch_extraction.py
Makes a backup at app/services/extraction.py.bak and is safe to run twice.
"""
import py_compile
import shutil
import sys
from pathlib import Path

TARGET = Path("app/services/extraction.py")
src = TARGET.read_text()

if "_docx_block_lines" in src:
    print("Already patched. Nothing to do.")
    sys.exit(0)

IMPORT_ANCHOR = "from docx import Document as DocxDocument"
OLD_BODY = (
    "    paragraphs = [p.text for p in doc.paragraphs if p.text.strip()]\n"
    '    text = "\\n\\n".join(paragraphs)\n'
)
NEW_BODY = (
    '    text = "\\n\\n".join(_docx_block_lines(doc))\n'
    "    if not text.strip():\n"
    '        raise ValueError("No extractable text found in DOCX")\n'
)
FUNC_ANCHOR = "def _extract_docx("

for name, anchor in [("import line", IMPORT_ANCHOR), ("old body", OLD_BODY), ("function", FUNC_ANCHOR)]:
    if anchor not in src:
        print(f"STOP: could not find the {name} in extraction.py. File not changed.")
        sys.exit(1)

IMPORTS = 'from docx.table import Table as DocxTable\nfrom docx.text.paragraph import Paragraph as DocxParagraph\n'
HELPERS = 'def _iter_docx_blocks(parent):\n    """Yield paragraphs and tables of a document or table cell, in reading order."""\n    root = parent._tc if hasattr(parent, "_tc") else parent.element.body\n    for child in root.iterchildren():\n        if child.tag.endswith("}p"):\n            yield DocxParagraph(child, parent)\n        elif child.tag.endswith("}tbl"):\n            yield DocxTable(child, parent)\n\n\ndef _docx_table_lines(table) -> list:\n    """One line per table row; cells joined with \' | \'. Merged cells are counted once.\n    A row where every cell holds a single character (a word spelled out cell by cell)\n    is joined into plain text, with an empty cell read as a space."""\n    lines = []\n    for row in table.rows:\n        seen, texts = [], []\n        for cell in row.cells:\n            if any(cell._tc is s for s in seen):\n                continue\n            seen.append(cell._tc)\n            texts.append(" ".join(l.strip() for l in _docx_block_lines(cell)))\n        if len(texts) >= 5 and all(len(t) <= 1 for t in texts):\n            line = "".join(t if t else " " for t in texts).strip()\n        else:\n            line = " | ".join(t for t in texts if t)\n        if line:\n            lines.append(line)\n    return lines\n\n\ndef _docx_block_lines(parent) -> list:\n    out = []\n    for block in _iter_docx_blocks(parent):\n        if isinstance(block, DocxParagraph):\n            if block.text.strip():\n                out.append(block.text)\n        else:\n            out.extend(_docx_table_lines(block))\n    return out\n'

shutil.copy(TARGET, TARGET.with_suffix(".py.bak"))
src = src.replace(IMPORT_ANCHOR, IMPORT_ANCHOR + "\n" + IMPORTS.rstrip("\n"), 1)
src = src.replace(FUNC_ANCHOR, HELPERS + "\n\n" + FUNC_ANCHOR, 1)
src = src.replace(OLD_BODY, NEW_BODY, 1)
TARGET.write_text(src)
py_compile.compile(str(TARGET), doraise=True)
print("Patched OK. Backup saved as extraction.py.bak. Restart the backend now.")
