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

# pyright: reportMissingImports=false, reportUnknownVariableType=false, reportUnknownMemberType=false, reportUnknownArgumentType=false        
import os
import uuid
from importlib import import_module

from ..rag.chunker import DocumentChunker
from ..rag.vector_store import VectorStoreManager
from .course_service import get_course_service
from .question_registry import (
    get_question_registry,
    infer_skill_from_question_text,
)
from ..schemas.quiz_schema import DocumentUploadResponse
from ..utils.config import settings

PdfReader = import_module("pypdf").PdfReader  # type: ignore[attr-defined]
logger = import_module("loguru").logger  # type: ignore[attr-defined]


class DocumentProcessor:
    """
    Orchestrates the full document ingestion pipeline:
    upload → parse → chunk → embed → index
    """

    def __init__(self, vector_store_manager: VectorStoreManager):
        """
        Initialize DocumentProcessor with injected VectorStoreManager.
        
        Args:
            vector_store_manager: Shared VectorStoreManager instance (injected via DI)
        """
        self.chunker: DocumentChunker = DocumentChunker()
        self.vector_store_manager: VectorStoreManager = vector_store_manager

        # Ensure upload directory exists
        os.makedirs(settings.UPLOAD_DIR, exist_ok=True)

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
            _ = f.write(file_bytes)

        logger.info(
            "PDF saved | document_id={} | filename={} | path={}",
            document_id,
            filename,
            file_path,
        )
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
        logger.info("Extracting text from PDF: {}", file_path)

        reader = PdfReader(file_path)

        if len(reader.pages) == 0:
            raise ValueError("PDF has no pages")

        # Extract text from each page and join with newlines
        all_text: list[str] = []
        for page_num, page in enumerate(reader.pages):
            page_text = page.extract_text()
            if page_text:
                all_text.append(page_text)
            else:
                logger.warning(
                    "Page {} returned no text (may be a scanned image)",
                    page_num + 1,
                )

        full_text = "\n\n".join(all_text)

        if not full_text.strip():
            raise ValueError(
                "Could not extract any text from this PDF. If it's a scanned document, OCR processing is required."
            )

        logger.info(
            "Text extraction complete | {} pages | {} characters extracted",
            len(reader.pages),
            len(full_text),
        )
        return full_text

    async def process_document(self, file_bytes: bytes, filename: str) -> DocumentUploadResponse:
        """
        Full document ingestion pipeline.

        This is the main entry point called by the API route.
        It coordinates all steps from raw bytes to indexed vector store
        and extracts course metadata.

        PIPELINE:
        raw bytes → save to disk → extract text → chunk → embed → index → extract metadata + pool → store in Firebase

        Args:
            file_bytes: Raw PDF file bytes from the HTTP request
            filename:   Original filename (for metadata)

        Returns:
            DocumentUploadResponse with document_id, course metadata, and chunk count
        """
        logger.info(
            "Starting document processing | filename={} | size={} bytes",
            filename,
            len(file_bytes),
        )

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

        # ── Step 5: Extract course metadata AND generate question pool ─────────────────────
        course_service = await get_course_service()
        metadata = await course_service.extract_metadata(
            document_id=document_id,
            text=text,
            filename=filename,
        )

        # ── Step 6: Store course metadata in Firebase ──────────────────────────
        _ = await course_service.store_metadata_in_firebase(metadata)

        # Register starter questions in question registry
        if metadata.starter_questions:
            registry = await get_question_registry()
            for idx, question in enumerate(metadata.starter_questions, start=1):
                _ = await registry.register(
                    question_id=question.question_id,
                    quiz_id=document_id,
                    course_id=document_id,
                    difficulty="medium",
                    skill=infer_skill_from_question_text(question.question),
                    question_order=idx,
                    question_payload=question.model_dump(),
                    is_last_question=question.is_last_question,
                )

        logger.info(
            "Document processing complete | document_id={} | {} chunks indexed | starter_questions={}",
            document_id,
            len(chunks),
            len(metadata.starter_questions),
        )

        return DocumentUploadResponse(
            document_id=document_id,
            filename=filename,
            num_chunks=len(chunks),
            course_id=metadata.course_id,
            course_name=metadata.course_title,
            instructor_name=metadata.course_instructor,
            category=(metadata.category.value if getattr(metadata, 'category', None) is not None else None),
            details=metadata.course_details,
            starter_questions=metadata.starter_questions,
            assistant_message=f"I verified your document '{filename}'. You can start the session now.",
        )
