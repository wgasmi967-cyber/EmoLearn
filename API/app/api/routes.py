"""
app/api/routes.py
────────────────────────────────────────────────────────────
FastAPI API routes — the HTTP interface of the service.

ENDPOINTS:
  POST /documents/upload    → Upload & index a PDF
  POST /quiz/generate       → Generate a quiz from an indexed document
  GET  /quiz/{quiz_id}      → Retrieve a previously generated quiz
  GET  /health              → Health check

DEPENDENCY INJECTION:
FastAPI's Depends() system is used to inject shared service instances.
This means:
  - Services are created once and reused (efficient)
  - Easy to mock in tests
  - Clean separation of concerns

ERROR HANDLING:
All errors are caught and returned as proper HTTP responses:
  400 Bad Request   → invalid input
  404 Not Found     → document or quiz not found
  422 Unprocessable → validation errors (handled by FastAPI/Pydantic)
  500 Internal Error → unexpected failures
────────────────────────────────────────────────────────────
"""

from fastapi import APIRouter, UploadFile, File, HTTPException, Depends, status
from functools import lru_cache

from app.services.document_processor import DocumentProcessor
from app.services.quiz_generator import QuizGeneratorService
from app.schemas.quiz_schema import Quiz, DocumentUploadResponse
from app.schemas.request_schema import QuizGenerationRequest
from app.utils.logger import logger


# Create the router — this is registered in main.py
router = APIRouter()


# ── Dependency Injection Factories ────────────────────────────────────────────

@lru_cache()
def get_document_processor() -> DocumentProcessor:
    """
    Returns a singleton DocumentProcessor instance.
    Created once, reused across all requests.
    """
    return DocumentProcessor()


@lru_cache()
def get_quiz_generator() -> QuizGeneratorService:
    """
    Returns a singleton QuizGeneratorService instance.
    Created once, reused across all requests.
    This also means the RAG agent and LLM are loaded only once.
    """
    return QuizGeneratorService()


# ── Routes ────────────────────────────────────────────────────────────────────

@router.get("/health", tags=["System"])
async def health_check():
    """
    Simple health check endpoint.
    Used by load balancers and monitoring tools to verify the service is running.
    """
    return {"status": "ok", "service": "RAG Quiz Generation Service"}


@router.post(
    "/documents/upload",
    response_model=DocumentUploadResponse,
    status_code=status.HTTP_201_CREATED,
    tags=["Documents"],
    summary="Upload and index a PDF course document",
    description=(
        "Upload a PDF file. The system will extract text, chunk it, "
        "generate embeddings, and store them in the vector database. "
        "Returns a document_id used for quiz generation."
    ),
)
async def upload_document(
    file: UploadFile = File(..., description="PDF course document to upload"),
    processor: DocumentProcessor = Depends(get_document_processor),
) -> DocumentUploadResponse:
    """
    POST /documents/upload

    Accepts a PDF file upload, processes it through the full
    ingestion pipeline, and returns a document_id.

    The document_id is required for the quiz generation endpoint.
    """
    # ── Validate file type ─────────────────────────────────────────────────────
    if not file.filename.lower().endswith(".pdf"):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Only PDF files are supported. Please upload a .pdf file."
        )

    if file.content_type not in ["application/pdf", "application/octet-stream"]:
        logger.warning(f"Unexpected content type: {file.content_type}")
        # Don't block — some clients send wrong content-type for PDFs

    logger.info(f"Received upload request | filename={file.filename}")

    # ── Read file bytes ────────────────────────────────────────────────────────
    try:
        file_bytes = await file.read()
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Failed to read uploaded file: {str(e)}"
        )

    if len(file_bytes) == 0:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Uploaded file is empty"
        )

    # ── Process the document ───────────────────────────────────────────────────
    try:
        result = await processor.process_document(
            file_bytes=file_bytes,
            filename=file.filename,
        )
        return result

    except ValueError as e:
        # Known errors: empty PDF, no extractable text, etc.
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(e)
        )
    except Exception as e:
        logger.error(f"Document processing failed: {e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Document processing failed: {str(e)}"
        )


@router.post(
    "/quiz/generate",
    response_model=Quiz,
    status_code=status.HTTP_201_CREATED,
    tags=["Quiz"],
    summary="Generate a quiz from an indexed document",
    description=(
        "Generate quiz questions using RAG. "
        "The system retrieves relevant chunks from the vector store, "
        "constructs a prompt, and uses the LLM to generate questions. "
        "Returns a full quiz in JSON format."
    ),
)
async def generate_quiz(
    request: QuizGenerationRequest,
    generator: QuizGeneratorService = Depends(get_quiz_generator),
) -> Quiz:
    """
    POST /quiz/generate

    Triggers the full RAG quiz generation pipeline for a given document.
    The document must have been uploaded and indexed first.
    """
    logger.info(
        f"Quiz generation request received | "
        f"document_id={request.document_id} | "
        f"difficulty={request.difficulty} | "
        f"num_questions={request.num_questions}"
    )

    try:
        quiz = await generator.generate_quiz(request)
        return quiz

    except FileNotFoundError as e:
        # Document not indexed yet
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=str(e)
        )
    except ValueError as e:
        # Invalid request parameters
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(e)
        )
    except RuntimeError as e:
        # Generation failed after all retries
        logger.error(f"Quiz generation failed: {e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=str(e)
        )
    except Exception as e:
        logger.error(f"Unexpected error during quiz generation: {e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"An unexpected error occurred: {str(e)}"
        )


@router.get(
    "/quiz/{quiz_id}",
    response_model=Quiz,
    tags=["Quiz"],
    summary="Retrieve a previously generated quiz",
    description="Fetch a quiz by its ID. Quizzes are cached in memory after generation.",
)
async def get_quiz(
    quiz_id: str,
    generator: QuizGeneratorService = Depends(get_quiz_generator),
) -> Quiz:
    """
    GET /quiz/{quiz_id}

    Returns a previously generated quiz by its UUID.
    Quizzes are stored in memory and available until server restart.
    """
    logger.info(f"Quiz retrieval request | quiz_id={quiz_id}")

    quiz = generator.get_quiz(quiz_id)

    if quiz is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Quiz with id '{quiz_id}' not found. "
                   f"It may have expired or never been generated."
        )

    return quiz