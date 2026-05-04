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

from fastapi import APIRouter, UploadFile, File, HTTPException, Depends, status, Form
from typing import List, Optional
from functools import lru_cache

from app.services.document_processor import DocumentProcessor
from app.services.quiz_generator import QuizGeneratorService
from app.services.session_manager import SessionManager
from app.RL.rl_state_builder import RLStateBuilder
from app.RL.rule_based_policy import RuleBasedPolicy
from app.RL.action_executor import ActionExecutor
from app.rag.vector_store import VectorStoreManager
from app.schemas.quiz_schema import Quiz, DocumentUploadResponse
from app.schemas.request_schema import QuizGenerationRequest, SessionNextRequest
from app.utils.logger import logger


# Create the router — this is registered in main.py
router = APIRouter()


# ── Dependency Injection Factories ────────────────────────────────────────────

def get_vector_store_manager() -> VectorStoreManager:
    """
    Dependency injection function to provide the shared VectorStoreManager.
    
    This is imported from main.py where it's initialized during app startup.
    Importing here to keep routes clean and centralized.
    
    NOTE: The actual implementation is in app.main.get_vector_store_manager()
    This is just a reference point for routes.
    """
    # Import here to avoid circular import
    from app.main import get_vector_store_manager as _get_vector_store_manager
    return _get_vector_store_manager()


@lru_cache()
def get_document_processor(vector_store_manager: VectorStoreManager = Depends(get_vector_store_manager)) -> DocumentProcessor:
    """
    Returns a singleton DocumentProcessor instance.
    Created once, reused across all requests.
    Injects the shared VectorStoreManager.
    """
    return DocumentProcessor(vector_store_manager=vector_store_manager)


@lru_cache()
def get_quiz_generator(vector_store_manager: VectorStoreManager = Depends(get_vector_store_manager)) -> QuizGeneratorService:
    """
    Returns a singleton QuizGeneratorService instance.
    Created once, reused across all requests.
    This also means the RAG agent and LLM are loaded only once.
    Injects the shared VectorStoreManager for retrieval.
    """
    return QuizGeneratorService(vector_store_manager=vector_store_manager)


@lru_cache()
def get_session_manager() -> SessionManager:
    """
    Returns a singleton SessionManager instance.
    Manages session lifecycle and KS persistence.
    """
    return SessionManager()


@lru_cache()
def get_rl_state_builder() -> RLStateBuilder:
    """
    Returns a singleton RLStateBuilder instance.
    Builds RL state vectors from KS + LSTM + FER.
    """
    return RLStateBuilder()


@lru_cache()
def get_rule_based_policy() -> RuleBasedPolicy:
    """
    Returns a singleton RuleBasedPolicy instance.
    Makes adaptation decisions based on state vectors.
    """
    return RuleBasedPolicy()


@lru_cache()
def get_action_executor() -> ActionExecutor:
    """
    Returns a singleton ActionExecutor instance.
    Coordinates execution of RL decisions.
    """
    return ActionExecutor()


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
    user_message: Optional[str] = Form(None, description="User's message accompanying the file"),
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
    summary="Generate starting questions for a quiz session",
    description=(
        "Generate 2 starting questions for a quiz session. "
        "Subsequent questions are generated on-demand via /session/next "
        "based on RL adaptation. "
        "Returns a quiz with exactly 2 questions."
    ),
)
async def generate_quiz(
    request: QuizGenerationRequest,
    generator: QuizGeneratorService = Depends(get_quiz_generator),
) -> Quiz:
    """
    POST /quiz/generate

    Triggers generation of 2 starting questions for a quiz session.
    The document must have been uploaded and indexed first.
    
    NEW ARCHITECTURE:
    - This endpoint generates exactly 2 starting questions
    - When user navigates to next question, /session/next generates it on-demand
    - This allows RL adaptation to be applied to each question
    """
    logger.info(
        f"Starting quiz generation request received | "
        f"document_id={request.document_id} | "
        f"difficulty={request.difficulty}"
    )

    try:
        quiz = await generator.generate_starting_questions(request)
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
        logger.error(f"Starting quiz generation failed: {e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=str(e)
        )
    except Exception as e:
        logger.error(f"Unexpected error during starting quiz generation: {e}")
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


@router.post(
    "/session/next",
    status_code=status.HTTP_200_OK,
    tags=["Session"],
    summary="Get next question with RL adaptation",
    description=(
        "Trigger the RL adaptation pipeline on each request. "
        "This generates one new question on-demand based on the user's state and RL policy. "
        "NEW ARCHITECTURE: Questions are generated per-request (not upfront). "
        "Returns next question, optional hint, and session status."
    ),
)
async def session_next(
    request: SessionNextRequest,
    state_builder: RLStateBuilder = Depends(get_rl_state_builder),
    policy: RuleBasedPolicy = Depends(get_rule_based_policy),
    executor: ActionExecutor = Depends(get_action_executor),
    session_manager: SessionManager = Depends(get_session_manager),
) -> dict:
    """
    POST /session/next

    NEW ARCHITECTURE: Adaptive Question Generation Per Request

    The RL adaptation pipeline runs on each call:
    1. Build RL state vector from KS + LSTM + FER
    2. Compute LSTM deltas (emotional trajectory)
    3. Run rule-based policy to get adaptation decision
    4. Generate ONE question on-demand (matching difficulty/type from policy)
    5. Write decision to Firestore for analytics
    6. Return response to Flutter

    This replaces the old model where full quiz was generated upfront.

    Request should include:
      - user_id, session_id: Session tracking
      - document_id: Which course to generate questions from
      - quiz_id: Quiz session ID for question registration
      - lstm_vector, lstm_prev: Affect states for emotional adaptation
      - fer_vector (optional): Facial emotions if camera available

    Response includes:
      - question: Single question dict with type, options, correct_answer, hint
      - hint: Pre-generated hint (from quiz generation LLM)
      - encouragement: Optional message
      - session_ended: Whether session terminated
      - quiz_id: Send with next /session/next request
      - adaptation_summary: How the system adapted (difficulty, question_type, etc)
    """
    user_id = request.user_id
    session_id = request.session_id

    logger.info(
        f"Session next request | user_id={user_id} | session_id={session_id}"
    )

    try:
        # ── Step 1: Get current knowledge state ──────────────────────────────
        from app.services.knowledge_state_service import get_knowledge_state_service
        ks_service = await get_knowledge_state_service()
        ks = await ks_service.get(user_id)

        if ks is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"No session found for user_id={user_id}. Initialize session first."
            )

        # ── Step 2: Build RL state vector ──────────────────────────────────
        state_result = state_builder.build_state_vector(
            ks=ks,
            lstm_vector=request.lstm_vector or {
                "CONCENTRATING": 0.25, "BORED": 0.25,
                "FRUSTRATED": 0.25, "CONFUSED": 0.25
            },
            fer_vector=request.fer_vector,
            lstm_prev=request.lstm_prev,
        )

        ks_metrics = state_builder.extract_ks_metrics_for_policy(ks)
        lstm_deltas = state_result["lstm_deltas"]
        mastery_zone = state_result["mastery_zone"]

        logger.debug(
            f"State vector built | dim={state_result['vector_dim']} | "
            f"zone={mastery_zone}"
        )

        # ── Step 3: Make policy decision ──────────────────────────────────
        action_bundle = policy.decide(
            ks_metrics=ks_metrics,
            lstm_deltas=lstm_deltas,
            fer_vector=request.fer_vector,
            mastery_zone=mastery_zone,
        )

        logger.debug(f"Policy decision made: {action_bundle}")

        # ── Step 4: Log decision to Firestore ──────────────────────────────
        await session_manager.log_rl_decision(
            user_id=user_id,
            session_id=session_id,
            action_bundle=action_bundle,
        )

        # ── Step 5: Execute the action ──────────────────────────────────────
        execution_result = await executor.execute_action(
            user_id=user_id,
            session_id=session_id,
            action_bundle=action_bundle,
            document_id=request.document_id,
            quiz_id=request.quiz_id,
        )

        logger.info(
            f"Session next completed | user_id={user_id} | "
            f"question_id={execution_result.get('question', {}).get('question_id') if execution_result.get('question') else None} | "
            f"session_ended={execution_result['session_ended']}"
        )

        # ── Step 6: Build response ────────────────────────────────────────
        response = {
            "question": execution_result.get("question"),
            "hint": execution_result.get("hint"),
            "encouragement": execution_result.get("encouragement"),
            "session_ended": execution_result["session_ended"],
            "quiz_id": request.quiz_id,  # Send back for next request
            "adaptation_summary": {
                "difficulty": action_bundle.get("difficulty"),
                "question_type": action_bundle.get("question_type"),
                "trigger_hint": action_bundle.get("trigger_hint"),
                "give_encouragement": action_bundle.get("give_encouragement"),
                "camera_used": action_bundle.get("camera_used"),
            },
        }

        return response

    except HTTPException:
        # Re-raise HTTPException as-is
        raise
    except ValueError as e:
        logger.warning(f"Validation error in session/next: {e}")
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(e)
        )
    except Exception as e:
        logger.error(f"Error in session/next: {e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Session adaptation failed: {str(e)}"
        )