"""
app/services/document_processor.py
────────────────────────────────────────────────────────────
Document processing service.

Handles everything from raw PDF bytes to indexed vector store:
  1. Save the uploaded PDF to disk
  2. Extract text from the PDF
  3. Chunk the text into segments
  4. Index chunks into the vector store

WHY A SERVICE LAYER?
The service layer sits between the API routes (HTTP concerns)
and the RAG components (ML concerns).
It coordinates multiple components without either layer
needing to know about the other.
────────────────────────────────────────────────────────────
"""

import os
import uuid
from pathlib import Path

from pypdf import PdfReader

from app.rag.chunker import DocumentChunker
from app.rag.vector_store import VectorStoreManager
from app.schemas.quiz_schema import DocumentUploadResponse
from app.utils.config import settings
from app.utils.logger import logger


class DocumentProcessor:
    """
    Orchestrates the full document ingestion pipeline:
    upload → parse → chunk → embed → index
    """

    def __init__(self):
        self.chunker = DocumentChunker()
        self.vector_store_manager = VectorStoreManager()

        # Ensure upload directory exists
        os.makedirs(settings.UPLOAD_DIR, exist_ok=True)

    def _build_course_name(self, filename: str) -> str:
        stem = Path(filename).stem
        stem = stem.replace("_", " ").replace("-", " ").strip()
        if not stem:
            return "Untitled course"
        return " ".join(stem.split())

    def _save_pdf(self, file_bytes: bytes, filename: str) -> tuple[str, str]:
        """
        Save uploaded PDF bytes to disk with a unique document ID.

        Args:
            file_bytes: Raw bytes of the uploaded PDF
            filename:   Original filename from the upload

        Returns:
            Tuple of (document_id, file_path)
        """
        # Generate a unique ID for this document
        document_id = str(uuid.uuid4())

        # Save with a safe filename (document_id + .pdf)
        safe_filename = f"{document_id}.pdf"
        file_path = os.path.join(settings.UPLOAD_DIR, safe_filename)

        with open(file_path, "wb") as f:
            f.write(file_bytes)

        logger.info(f"PDF saved | document_id={document_id} | path={file_path}")
        return document_id, file_path

    def _extract_text_from_pdf(self, file_path: str) -> str:
        """
        Extract all text content from a PDF file.

        We use pypdf as the primary extractor.
        It handles most standard PDFs including multi-page documents.

        For scanned PDFs (images with no text layer), this will return
        empty string — OCR would be needed as a future enhancement.

        Args:
            file_path: Path to the saved PDF file

        Returns:
            Full extracted text as a single string

        Raises:
            ValueError: if PDF is empty or unreadable
        """
        logger.info(f"Extracting text from PDF: {file_path}")

        reader = PdfReader(file_path)

        if len(reader.pages) == 0:
            raise ValueError("PDF has no pages")

        # Extract text from each page and join with newlines
        all_text = []
        for page_num, page in enumerate(reader.pages):
            page_text = page.extract_text()
            if page_text:
                all_text.append(page_text)
            else:
                logger.warning(f"Page {page_num + 1} returned no text (may be a scanned image)")

        full_text = "\n\n".join(all_text)

        if not full_text.strip():
            raise ValueError(
                "Could not extract any text from this PDF. "
                "If it's a scanned document, OCR processing is required."
            )

        logger.info(
            f"Text extraction complete | {len(reader.pages)} pages | "
            f"{len(full_text)} characters extracted"
        )
        return full_text

    async def process_document(self, file_bytes: bytes, filename: str) -> DocumentUploadResponse:
        """
        Full document ingestion pipeline.

        This is the main entry point called by the API route.
        It coordinates all steps from raw bytes to indexed vector store.

        PIPELINE:
        raw bytes → save to disk → extract text → chunk → embed → index

        Args:
            file_bytes: Raw PDF file bytes from the HTTP request
            filename:   Original filename (for metadata)

        Returns:
            DocumentUploadResponse with document_id and chunk count
        """
        logger.info(f"Starting document processing | filename={filename} | size={len(file_bytes)} bytes")

        # ── Step 1: Save PDF to disk ───────────────────────────────────────────
        document_id, file_path = self._save_pdf(file_bytes, filename)

        # ── Step 2: Extract text from PDF ─────────────────────────────────────
        text = self._extract_text_from_pdf(file_path)

        # ── Step 3: Chunk the text ─────────────────────────────────────────────
        chunks = self.chunker.chunk_text(
            text=text,
            document_id=document_id,
            filename=filename,
        )

        if not chunks:
            raise ValueError("Document produced no text chunks after processing")

        # ── Step 4: Embed and index into vector store ──────────────────────────
        self.vector_store_manager.create_store(
            documents=chunks,
            document_id=document_id,
        )

        logger.info(
            f"Document processing complete | document_id={document_id} | "
            f"{len(chunks)} chunks indexed"
        )

        return DocumentUploadResponse(
            document_id=document_id,
            filename=filename,
            num_chunks=len(chunks),
            course_name=self._build_course_name(filename),
            instructor_name="Unknown instructor",
            details=[
                "Document processed successfully",
                "Ready for quiz generation",
            ],
            assistant_message="Here is your quiz:",
        )
