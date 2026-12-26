"""Document ingestion pipeline.

Flow:
1. Extract text from the file (with page metadata)
2. Chunk the text (preserving page numbers)
3. Generate embeddings for each chunk
4. Save chunks to the database
5. Update the document status

This runs synchronously in the background after upload. For production we'd
move this to a proper task queue (Celery/RQ), but for now this is fine.
"""
import logging

from sqlalchemy.orm import Session

from app.models.chunk import Chunk
from app.models.document import Document
from app.services.chunking import chunk_pages
from app.services.embeddings import embed_texts
from app.services.extraction import extract_text

logger = logging.getLogger(__name__)


def ingest_document(document_id, db: Session) -> None:
    """Run the full ingestion pipeline for a document.

    Updates the document's status to 'processing' → 'ready' or 'failed'.
    """
    document = db.query(Document).filter(Document.id == document_id).first()
    if not document:
        logger.error(f"Document {document_id} not found")
        return

    try:
        document.status = "processing"
        db.commit()

        # 1. Extract
        logger.info(f"Extracting text from {document.filename}")
        full_text, pages = extract_text(document.file_path, document.content_type or "")
        if not full_text.strip():
            raise ValueError("No extractable text found in document")

        # 2. Chunk
        logger.info(f"Chunking {len(pages)} page(s)")
        chunks = chunk_pages(pages)
        if not chunks:
            raise ValueError("Chunking produced no chunks")
        logger.info(f"Produced {len(chunks)} chunks")

        # 3 + 4. Embed and save in batches, so large files do not exhaust memory
        BATCH = 32
        db.query(Chunk).filter(Chunk.document_id == document.id).delete()
        for start in range(0, len(chunks), BATCH):
            part = chunks[start:start + BATCH]
            texts = [c["content"].replace("\x00", "") for c in part]
            for c, text, vec in zip(part, texts, embed_texts(texts)):
                db.add(Chunk(document_id=document.id, chunk_index=c["chunk_index"],
                             content=text, page_number=c["page_number"],
                             char_start=c["char_start"], char_end=c["char_end"],
                             embedding=vec))
            document.status = f"processing {min(99, (start + len(part)) * 100 // len(chunks))}%"
            db.commit()

        document.status = "ready"
        db.commit()
        logger.info(f"Ingestion complete for {document.id}")

    except Exception as e:
        logger.exception(f"Ingestion failed for {document_id}: {e}")
        db.rollback()
        document.status = "failed"
        db.commit() 