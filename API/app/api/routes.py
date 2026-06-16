"""
app/api/routes.py
------------------
FastAPI API routes for the EmoLearn backend.

Current flow:
  - POST /documents/upload seeds course metadata and the first two starter questions
  - POST /session/start initializes the learner session on course selection and seeds the question queue
  - POST /affect/log/action updates KS, runs RL, and appends the next question to the queue
  - GET /health reports service health
  - GET /session/next pops the next queued question
"""

from functools import lru_cache
import json
from typing import Optional

from fastapi import APIRouter, Depends, File, Form, HTTPException, Query, UploadFile, status

from app.rag.vector_store import VectorStoreManager
from app.schemas.course_schema import CourseMetadata
from app.schemas.affect_schema import HintUnlockRequest, HintUnlockResponse
from app.schemas.quiz_schema import (
    DocumentUploadResponse,
    DocumentUploadResponse,
)
from app.schemas.request_schema import (
    ClassroomPdfActionRequest,
    CourseSummaryRequest,
    FlashcardProgressRequest,
    FlashcardRequest,
    SessionStartRequest,
)
from app.chat.chat_study_service import ChatStudyService
from app.services.course_service import get_course_service
from app.services.course_summary_service import get_course_summary_service
from app.services.document_processor import DocumentProcessor
from app.services.flashcard_service import get_flashcard_service
from app.services.knowledge_state_service import get_knowledge_state_service
from app.services.question_registry import get_question_registry, infer_skill_from_question_text
from app.services.course_service import CourseService
from app.services.question_delivery_service import get_delivery_service
from app.services.redis_client import get_redis, TTL_QUIZ_REGISTRY, TTL_SESSION
from app.services.session_manager import SessionManager
from app.services.gamification_service import get_gamification_service
from app.services.learning_progress_service import get_learning_progress_service
from app.utils.logger import logger


router = APIRouter()


def get_vector_store_manager() -> VectorStoreManager:
    """Return the shared vector store manager created in app.main."""
    from app.main import get_vector_store_manager as _get_vector_store_manager

    return _get_vector_store_manager()


def _build_hint_two(question_payload: dict | None) -> str:
    payload = question_payload or {}
    explanation = str(payload.get("explanation") or "").strip()
    correct_answer = payload.get("correct_answer")

    if explanation:
        if correct_answer not in (None, ""):
            return f"{explanation}\n\nCorrect answer: {correct_answer}"
        return explanation

    if correct_answer not in (None, ""):
        return f"Focus on the key concept and work toward this answer: {correct_answer}"

    return "Review the important idea behind the question and eliminate the weakest choices first."


@lru_cache()
def get_document_processor(
    vector_store_manager: VectorStoreManager = Depends(get_vector_store_manager),
) -> DocumentProcessor:
    return DocumentProcessor(vector_store_manager=vector_store_manager)


@router.get("/health", tags=["System"])
async def health_check():
    from app.main import app as fastapi_app

    return {
        "status": "ok",
        "service": "RAG Quiz Generation Service",
        "vector_store_backend": getattr(fastapi_app.state, "vector_store_backend", "unknown"),
    }


@router.get("/courses")
async def list_courses():
    """Return all course documents (with their Firestore docId) for the course catalog."""
    from app.services.firebase_client import get_db

    courses: list[dict] = []
    for doc in get_db().collection("courses").stream():
        data = doc.to_dict()
        if isinstance(data, dict):
            courses.append({**data, "docId": doc.id})
    return {"courses": courses}


@router.get("/courses/{course_id}")
async def get_course(course_id: str):
    """Return a single course document (with its docId), or 404 if not found."""
    from app.services.firebase_client import get_db

    doc = get_db().collection("courses").document(course_id).get()
    if not getattr(doc, "exists", False):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Course not found.",
        )
    data = doc.to_dict()
    data = data if isinstance(data, dict) else {}
    return {"course": {**data, "docId": doc.id}}


@router.post("/courses/{course_id}/visitors/increment")
async def increment_course_visitors(
    course_id: str,
    service: CourseService = Depends(get_course_service),
):
    await service.increment_visitors(course_id)
    return {"status": "ok"}


@router.post("/courses/{course_id}/learners/increment")
async def increment_course_learners(
    course_id: str,
    user_id: str,
    service: CourseService = Depends(get_course_service),
):
    await service.increment_learners(course_id, user_id)
    return {"status": "ok"}


@router.post(
    "/session/start",
    status_code=status.HTTP_200_OK,
    tags=["Session"],
    summary="Initialize a learner session for a selected course",
    description=(
        "Called when the learner selects a course. It loads the full question pool "
        "into session context, initializes the knowledge state, and pre-seeds the queue "
        "with 2 calibration questions (medium multiple_choice)."
    ),
)
async def session_start(
    request: SessionStartRequest,
) -> dict:
    logger.info(
        f"SESSION_START | user_id={request.user_id} | session_id={request.session_id} | "
        f"course_id={request.course_id} | quiz_id={request.quiz_id}"
    )

    ks_service = await get_knowledge_state_service()
    session_manager = SessionManager()

    await session_manager.initialize_session(
        user_id=request.user_id,
        session_id=request.session_id,
        initial_course_id=request.course_id,
    )

    try:
        learning_service = await get_learning_progress_service()
        await learning_service.start_course(
            user_id=request.user_id,
            course_id=request.course_id,
            module="quiz",
            course_data={
                "course_title": request.course_title or request.course_id,
                "course_description": request.course_description or "",
                "course_details": request.course_details,
            },
        )
    except Exception as progress_err:
        logger.warning(f"Learning progress course start failed (non-critical): {progress_err}")

    ks = await ks_service.get(request.user_id)
    if ks is None:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to initialize session for user_id={request.user_id}.",
        )

    ks.current_course_id = request.course_id
    ks.current_quiz_id = request.quiz_id or request.session_id
    await ks_service._save(ks)

    course_service = await get_course_service()
    course_schema = await course_service.get_metadata_from_firebase(request.course_id)
    if course_schema is None:
        if request.course_title:
            course_schema = CourseMetadata(
                course_id=request.course_id,
                course_title=request.course_title,
                course_instructor=None,
                course_description=request.course_description or request.course_title,
                course_details=request.course_details,
                starter_questions=[],
            )
        else:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Course schema not found for course_id={request.course_id}.",
            )

    redis_client = await get_redis()
    queue_key = f"qsess:{request.session_id}"
    await redis_client.delete(queue_key)
    
    delivery_service = await get_delivery_service()
    
    queue_initialized = await delivery_service.initialize_queue(
        session_id=request.session_id,
        user_id=request.user_id,
    )
    
    if not queue_initialized:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to initialize question queue.",
        )
    
    registry = await get_question_registry()
    queued_count = 0
    for index, question in enumerate(course_schema.starter_questions[:2], start=1):
        question_payload = question.model_dump(mode="json")
        question_id = question_payload.get("question_id") or question.question_id
        is_last_question = bool(question_payload.get("is_last_question", False))
        queued_question = {
            "question_order": index,
            "question_id": question_id,
            "question_payload": question_payload,
            "is_last_question": is_last_question,
        }
        await registry.register(
            question_id=question_id,
            quiz_id=ks.current_quiz_id,
            course_id=course_schema.course_id,
            difficulty="medium",
            skill=infer_skill_from_question_text(question_payload.get("question", "")),
            question_order=index,
            question_payload=question_payload,
            is_last_question=is_last_question,
        )
        await redis_client.rpush(
            queue_key,
            json.dumps(queued_question),
            ttl=TTL_QUIZ_REGISTRY,
        )
        queued_count += 1
    
    return {
        "status": "started",
        "user_id": request.user_id,
        "session_id": request.session_id,
        "course_id": course_schema.course_id,
        "quiz_id": ks.current_quiz_id,
        "current_difficulty": ks.current_difficulty,
        "queued_question_count": queued_count,
    }


@router.post(
    "/api/courses/{course_id}/summary",
    tags=["Courses"],
    summary="Generate or load a course cheatsheet summary",
    description=(
        "Builds a smart cheatsheet from the stored course content, caches it in Firestore, "
        "and returns the structured summary response used by the mobile app."
    ),
)
async def create_course_summary(
    course_id: str,
    request: CourseSummaryRequest,
) -> dict:
    if request.course_id and request.course_id != course_id:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Path course_id and request courseId must match.",
        )

    summary_service = await get_course_summary_service()
    metadata_override = None
    if request.course_id and request.user_id:
        # If Firebase metadata is unavailable, the route can still work when the
        # frontend sends a fallback payload.
        if hasattr(request, "course_title") and request.course_title:
            metadata_override = CourseMetadata(
                course_id=course_id,
                course_title=request.course_title,
                course_instructor=None,
                course_description=getattr(request, "course_description", None) or request.course_title,
                course_details=list(getattr(request, "course_details", []) or []),
                starter_questions=[],
            )

    try:
        summary = await summary_service.get_summary(
            course_id=course_id,
            user_id=request.user_id,
            language=request.language,
            force_regenerate=request.force_regenerate,
            metadata_override=metadata_override,
        )
        return summary.model_dump(by_alias=True)
    except FileNotFoundError as e:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(e))
    except Exception as e:
        logger.error(f"Course summary generation failed | course_id={course_id} | error={e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Could not generate course summary.",
        )


@router.post(
    "/api/courses/{course_id}/flashcards",
    tags=["Courses"],
    summary="Generate or load course flashcards",
    description=(
        "Builds a flashcard deck from the stored course content, caches it in Firestore, "
        "and returns the structured response used by the mobile app."
    ),
)
async def create_course_flashcards(
    course_id: str,
    request: FlashcardRequest,
) -> dict:
    if request.course_id and request.course_id != course_id:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Path course_id and request courseId must match.",
        )

    flashcard_service = await get_flashcard_service()
    metadata_override = None
    if request.course_id and request.user_id:
        if hasattr(request, "course_title") and request.course_title:
            metadata_override = CourseMetadata(
                course_id=course_id,
                course_title=request.course_title,
                course_instructor=None,
                course_description=getattr(request, "course_description", None) or request.course_title,
                course_details=list(getattr(request, "course_details", []) or []),
                starter_questions=[],
            )

    try:
        flashcards = await flashcard_service.get_flashcards(
            course_id=course_id,
            user_id=request.user_id,
            language=request.language,
            difficulty=request.difficulty,
            force_regenerate=request.force_regenerate,
            metadata_override=metadata_override,
        )
        return flashcards.model_dump(by_alias=True)
    except FileNotFoundError as e:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(e))
    except Exception as e:
        logger.error(f"Flashcard generation failed | course_id={course_id} | error={e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Could not generate flashcards.",
        )


@router.post(
    "/api/classroom/{classroom_id}/pdf/{pdf_id}/flashcards/generate",
    tags=["Courses"],
    summary="Generate or load classroom PDF flashcards",
    description=(
        "Compatibility endpoint for classroom PDFs. It reuses the existing course flashcard cache/generation logic."
    ),
)
async def generate_classroom_pdf_flashcards(
    classroom_id: str,
    pdf_id: str,
    request: ClassroomPdfActionRequest,
) -> dict:
    flashcard_service = await get_flashcard_service()
    learning_service = await get_learning_progress_service()

    metadata_override = None
    if request.course_title:
        metadata_override = CourseMetadata(
            course_id=pdf_id,
            course_title=request.course_title,
            course_instructor=None,
            course_description=request.course_description or request.course_title,
            course_details=list(request.course_details or []),
            starter_questions=[],
        )

    # Track in My Learning
    try:
        await learning_service.start_course(
            user_id=request.user_id,
            course_id=pdf_id,
            module="flashcards",
            course_data={
                "course_title": request.course_title or pdf_id,
                "course_description": request.course_description or "",
                "course_details": list(request.course_details or []),
            },
        )
    except Exception as progress_err:
        logger.warning(f"Learning progress flashcard start failed (non-critical): {progress_err}")

    candidate_course_ids = [pdf_id]
    if classroom_id not in candidate_course_ids:
        candidate_course_ids.append(classroom_id)

    last_error: Exception | None = None
    for course_id in candidate_course_ids:
        try:
            flashcards = await flashcard_service.get_flashcards(
                course_id=course_id,
                user_id=request.user_id,
                force_regenerate=request.force_regenerate,
                metadata_override=metadata_override,
            )
            payload = flashcards.model_dump(by_alias=True)
            payload["classroom_id"] = classroom_id
            payload["pdf_id"] = pdf_id
            return payload
        except FileNotFoundError as e:
            last_error = e

    raise HTTPException(
        status_code=status.HTTP_404_NOT_FOUND,
        detail=str(last_error) if last_error else f"Flashcards not found for pdf_id={pdf_id}.",
    )


@router.post(
    "/api/classroom/{classroom_id}/pdf/{pdf_id}/summary/generate",
    tags=["Courses"],
    summary="Generate or load classroom PDF summary",
    description=(
        "Compatibility endpoint for classroom PDFs. It reuses the existing course summary cache/generation logic."
    ),
)
async def generate_classroom_pdf_summary(
    classroom_id: str,
    pdf_id: str,
    request: ClassroomPdfActionRequest,
) -> dict:
    summary_service = await get_course_summary_service()
    learning_service = await get_learning_progress_service()

    metadata_override = None
    if request.course_title:
        metadata_override = CourseMetadata(
            course_id=pdf_id,
            course_title=request.course_title,
            course_instructor=None,
            course_description=request.course_description or request.course_title,
            course_details=list(request.course_details or []),
            starter_questions=[],
        )

    # Track in My Learning
    try:
        await learning_service.start_course(
            user_id=request.user_id,
            course_id=pdf_id,
            module="summary",
            course_data={
                "course_title": request.course_title or pdf_id,
                "course_description": request.course_description or "",
                "course_details": list(request.course_details or []),
            },
        )
    except Exception as progress_err:
        logger.warning(f"Learning progress summary start failed (non-critical): {progress_err}")

    candidate_course_ids = [pdf_id]
    if classroom_id not in candidate_course_ids:
        candidate_course_ids.append(classroom_id)

    last_error: Exception | None = None
    for course_id in candidate_course_ids:
        try:
            summary = await summary_service.get_summary(
                course_id=course_id,
                user_id=request.user_id,
                force_regenerate=request.force_regenerate,
                metadata_override=metadata_override,
            )
            payload = summary.model_dump(by_alias=True)
            payload["classroom_id"] = classroom_id
            payload["pdf_id"] = pdf_id
            return payload
        except FileNotFoundError as e:
            last_error = e

    raise HTTPException(
        status_code=status.HTTP_404_NOT_FOUND,
        detail=str(last_error) if last_error else f"Summary not found for pdf_id={pdf_id}.",
    )


@router.post(
    "/api/courses/{course_id}/flashcards/progress",
    tags=["Courses"],
    summary="Store flashcard session progress",
    description=(
        "Persists per-user flashcard progress and marks the session complete when the learner finishes."
    ),
)
async def store_flashcard_progress(
    course_id: str,
    request: FlashcardProgressRequest,
) -> dict:
    if request.course_id and request.course_id != course_id:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Path course_id and request courseId must match.",
        )

    flashcard_service = await get_flashcard_service()

    try:
        record = await flashcard_service.store_progress(
            course_id=course_id,
            user_id=request.user_id,
            known_cards=request.known_cards,
            learning_cards=request.learning_cards,
            session_completed=request.session_completed,
            total_cards_reviewed=request.total_cards_reviewed,
            total_cards=request.total_cards,
        )
        payload = record.model_dump(by_alias=True)

        if request.session_completed:
            completion = await flashcard_service.complete_session(
                course_id=course_id,
                user_id=request.user_id,
                known_cards=request.known_cards,
                learning_cards=request.learning_cards,
                total_cards_reviewed=request.total_cards_reviewed,
                total_cards=request.total_cards,
            )
            payload["completion"] = completion

        return payload
    except Exception as e:
        logger.error(f"Flashcard progress save failed | course_id={course_id} | error={e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Could not store flashcard progress.",
        )


@router.post(
    "/documents/upload",
    response_model=DocumentUploadResponse,
    status_code=status.HTTP_201_CREATED,
    tags=["Documents"],
    summary="Upload and index a PDF course document",
    description=(
        "Upload a PDF file. The system extracts course metadata and generates a full "
        "30-question adaptive pool, stores everything in Firebase, and indexes "
        "the document in the vector store."
    ),
)
async def upload_document(
    user_id: str = Form(..., description="Uploader user identifier"),
    file: UploadFile = File(..., description="PDF course document to upload"),
    user_message: Optional[str] = Form(None, description="User's message accompanying the file"),
    conversation_id: Optional[str] = Form(None, description="Optional chat conversation identifier"),
    processor: DocumentProcessor = Depends(get_document_processor),
) -> DocumentUploadResponse:
    if not file.filename.lower().endswith(".pdf"):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Only PDF files are supported. Please upload a .pdf file.",
        )

    if file.content_type not in ["application/pdf", "application/octet-stream"]:
        logger.warning(f"Unexpected content type: {file.content_type}")

    logger.info(f"Received upload request | user_id={user_id} | filename={file.filename}")

    try:
        file_bytes = await file.read()
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Failed to read uploaded file: {str(e)}",
        )

    if len(file_bytes) == 0:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Uploaded file is empty",
        )

    try:
        result = await processor.process_document(
            file_bytes=file_bytes,
            filename=file.filename,
        )

        try:
            gam_service = await get_gamification_service()
            await gam_service.on_document_uploaded(user_id)
        except Exception as gam_err:
            logger.warning(f"Gamification document upload failed (non-critical): {gam_err}")

        if conversation_id:
            try:
                study_service = ChatStudyService()
                await study_service.register_uploaded_document(
                    conversation_id=conversation_id,
                    document_id=result.document_id,
                    filename=result.filename,
                    course_title=result.course_name,
                )
            except Exception as chat_err:
                logger.warning(
                    f"Chat upload registration failed (non-critical) | "
                    f"conversation_id={conversation_id} | error={chat_err}"
                )

        return result
    except ValueError as e:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(e),
        )
    except Exception as e:
        logger.error(f"Document processing failed: {e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Document processing failed: {str(e)}",
        )


@router.get(
    "/session/next",
    status_code=status.HTTP_200_OK,
    tags=["Session"],
    summary="Get the next already-prepared question",
    description=(
        "Called after the learner submits the current question. Returns the "
        "already-prepared next question from the Redis queue. If the queue is "
        "temporarily empty at startup, it can fallback to starter questions only. "
        "No generation happens here."
    ),
)
async def session_next(
    user_id: str = Query(..., description="Learner identifier"),
    session_id: str = Query(..., description="Session identifier"),
    document_id: Optional[str] = Query(None, description="Course document ID"),
    quiz_id: Optional[str] = Query(None, description="Quiz session ID"),
) -> dict:
    logger.info(
        f"SESSION_NEXT_START | user_id={user_id} | session_id={session_id} | document_id={document_id} | quiz_id={quiz_id}"
    )

    ks_service = await get_knowledge_state_service()
    ks = await ks_service.get(user_id)
    if ks is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"No session found for user_id={user_id}. Initialize session first.",
        )

    session_context_changed = False
    if document_id and not ks.current_course_id:
        ks.current_course_id = document_id
        session_context_changed = True
    if quiz_id and not ks.current_quiz_id:
        ks.current_quiz_id = quiz_id
        session_context_changed = True
    if session_context_changed:
        await ks_service._save(ks)

    course_service = await get_course_service()
    course_id = ks.current_course_id or document_id
    if not course_id:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Missing course_id/document_id for this session.",
        )

    course_schema = await course_service.get_metadata_from_firebase(course_id)
    if course_schema is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Course schema not found for course_id={course_id}.",
        )

    question_order = ks.questions_completed + 1
    redis_client = await get_redis()
    raw_queued_question = await redis_client.lpop(f"qsess:{session_id}")
    queued_question = None
    if raw_queued_question:
        try:
            queued_question = json.loads(raw_queued_question)
        except json.JSONDecodeError:
            logger.warning(
                f"SESSION_NEXT_QUEUE_DECODE_ERROR | user_id={user_id} | session_id={session_id}"
            )
    question_payload = queued_question.get("question_payload") if queued_question else None
    if queued_question and queued_question.get("question_order") is not None:
        question_order = int(queued_question["question_order"])

    if queued_question:
        logger.info(
            f"SESSION_NEXT_QUEUED_QUESTION | user_id={user_id} | session_id={session_id} | "
            f"question_order={queued_question.get('question_order')} | "
            f"question_id={queued_question.get('question_id')} | "
            f"type={question_payload.get('type') if question_payload else None} | "
            f"options={question_payload.get('options') if question_payload else None} | "
            f"is_last_question={queued_question.get('is_last_question')}"
        )
        if question_payload and question_payload.get("options") is None:
            logger.warning(
                f"SESSION_NEXT_NO_OPTIONS | user_id={user_id} | session_id={session_id} | "
                f"question_id={queued_question.get('question_id')} | "
                f"type={question_payload.get('type')} | question={question_payload.get('question')}"
            )

    if question_payload is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=(
                f"Question order {question_order} is not ready yet for course_id={course_id}."
            ),
        )

    hint = question_payload.get("hint")
    encouragement = None
    if question_payload.get("is_last_question"):
        encouragement = "Great effort! You've completed this session."

    # Get pool status
    delivery_service = await get_delivery_service()

    return {
        "user_id": user_id,
        "session_id": session_id,
        "course_id": course_schema.course_id,
        "quiz_id": ks.current_quiz_id or quiz_id or ks.session_id or course_id,
        "question_order": question_order,
        "question": question_payload,
        "hint": hint,
        "encouragement": encouragement,
        "current_difficulty": ks.current_difficulty,
        "course_title": course_schema.course_title,
        "course_description": course_schema.course_description,
        "course_details": course_schema.course_details,
    }


@router.post(
    "/session/hint/unlock",
    response_model=HintUnlockResponse,
    status_code=status.HTTP_200_OK,
    tags=["Session"],
    summary="Unlock a secondary hint for the current question",
)
async def unlock_hint(request: HintUnlockRequest) -> HintUnlockResponse:
    redis_client = await get_redis()
    cache_key = f"hint2:{request.user_id}:{request.session_id}:{request.question_id}"

    cached_hint = await redis_client.get(cache_key)
    gam_service = await get_gamification_service()
    player_state = await gam_service.get_player_state(request.user_id)
    remaining_credits = player_state.extra_hint_credits

    if cached_hint:
        return HintUnlockResponse(
            question_id=request.question_id,
            hint_2=cached_hint,
            remaining_hint_credits=remaining_credits,
            already_unlocked=True,
        )

    if remaining_credits <= 0:
        raise HTTPException(
            status_code=status.HTTP_402_PAYMENT_REQUIRED,
            detail="No extra hint credits available.",
        )

    registry = await get_question_registry()
    question_meta = await registry.get(request.question_id)
    question_payload = question_meta.question_payload if question_meta else None

    if not question_payload:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Question payload not found for question_id={request.question_id}.",
        )

    hint_two = _build_hint_two(question_payload)
    consumed, remaining_after = await gam_service.consume_hint_credit(request.user_id)
    if not consumed:
        raise HTTPException(
            status_code=status.HTTP_402_PAYMENT_REQUIRED,
            detail="No extra hint credits available.",
        )

    await redis_client.set(cache_key, hint_two, ttl=TTL_SESSION)
    return HintUnlockResponse(
        question_id=request.question_id,
        hint_2=hint_two,
        remaining_hint_credits=remaining_after,
        already_unlocked=False,
    )


@router.post(
    "/session/end",
    status_code=status.HTTP_200_OK,
    tags=["Session"],
    summary="End a learning session",
    description=(
        "Finalize the session, flush gamification data from SessionKnowledgeState "
        "to PlayerState, and return XP earned and badges unlocked."
    ),
)
async def session_end(
    user_id: str = Query(..., description="Learner identifier"),
    session_id: str = Query(..., description="Session identifier"),
) -> dict:
    """
    End session and trigger gamification flush.
    Returns XP earned and badges unlocked.
    """
    logger.info(f"SESSION_END | user_id={user_id} | session_id={session_id}")

    session_manager = SessionManager()
    final_action_bundle = {"_session_duration_minutes": "0"}

    result = await session_manager.finalize_session(
        user_id=user_id,
        final_action_bundle=final_action_bundle,
    )

    if result is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"No active session found for user_id={user_id}",
        )

    return {
        "status": "completed",
        "user_id": user_id,
        "xp_earned": result.get("xp_earned", 0),
        "xp_total": result.get("xp_total", 0),
        "level": result.get("level", 1),
        "level_up": result.get("level_up", False),
        "new_badges": result.get("new_badges", []),
    }
