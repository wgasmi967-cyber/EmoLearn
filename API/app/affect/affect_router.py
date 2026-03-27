"""
app/affect/affect_router.py
────────────────────────────────────────────────────────────
FastAPI router for the Affect Detection module.

PREFIX:  /affect
TAG:     Affect Detection

ENDPOINTS:
  ── Existing (LSTM only) ──────────────────────────────────
  GET  /affect/health          → module health check
  POST /affect/log/action      → buffer one LSTM action
  POST /affect/predict         → LSTM-only prediction
  POST /affect/session/reset   → clear LSTM buffer

  ── New (FER + Fusion) ────────────────────────────────────
  POST /affect/log/frames      → process 5 frames via FER API, store vector
  POST /affect/fuse            → LSTM predict + FER combine → fused state vector

CALL ORDER PER QUESTION EPISODE (Flutter):
  1. Question shown  → POST /affect/log/frames  (occasion=1)
  2. Learner answers → POST /affect/log/action
  3. Result shown    → POST /affect/log/frames  (occasion=2)
  4. Fuse            → POST /affect/fuse        → returns (11,) state vector to RL
────────────────────────────────────────────────────────────
"""

from datetime import datetime

from fastapi import APIRouter, HTTPException, status

from app.affect.feature_extractor import extract_action_features
from app.services.fer_service import FerServiceError, process_frames
from app.affect.fer_store import FerStore
from app.affect.fusion import fuse
from app.affect.session_buffer import SessionBuffer
from app.schemas.affect_schema import (
    ActionLog,
    AffectResponse,
    FerLogResponse,
    FramesLog,
    FusionRequest,
    FusionResponse,
    LogResponse,
    PredictRequest,
)
from app.services.affect_service import affect_model
from app.services.question_registry import get_question_registry
from app.services.knowledge_state_service import get_knowledge_state_service
from app.utils.logger import logger


# ── Router ────────────────────────────────────────────────────────────────────

router = APIRouter(
    prefix="/affect",
    tags=["Affect Detection"],
)


# ── Shared singletons ─────────────────────────────────────────────────────────
# Both are in-memory, per-user, shared across all requests.

session_buffer = SessionBuffer()   # LSTM action sequences
fer_store      = FerStore()        # FER occasion vectors


# ── Existing endpoints (LSTM only — unchanged) ────────────────────────────────

@router.get("/health", summary="Affect module health check")
async def affect_health():
    return {"status": "ok", "model": "affect_lstm_v1"}


@router.post(
    "/log/action",
    response_model=LogResponse,
    summary="Log a learner action into the LSTM session buffer",
)
async def log_action(payload: ActionLog) -> LogResponse:
    logger.info(f"Logging action | user_id={payload.user_id} | question_id={payload.question_id}")

    # ── Parse timestamp for gap detection ─────────────────────────────────────
    try:
        ts = datetime.fromisoformat(payload.end_time)
    except ValueError:
        ts = datetime.utcnow()
        logger.warning(
            f"Could not parse end_time='{payload.end_time}' "
            f"for user {payload.user_id}. Using current UTC time."
        )

    # ── Compute position index before appending ───────────────────────────────
    current_len = session_buffer.buffer_length(payload.user_id)
    idx         = current_len
    denom       = current_len

    # ── Extract feature vector ────────────────────────────────────────────────
    # For LSTM, we still need a skill — use "UNK" since skill is now resolved from registry
    action_dict = payload.model_dump()
    action_dict["skill"] = "UNK"  # LSTM doesn't use skill directly
    features = extract_action_features(
        action=action_dict,
        ohe=affect_model.ohe,
        action_idx=idx,
        max_idx=denom,
    )

    # ── Append to session buffer ──────────────────────────────────────────────
    new_len = session_buffer.add_action(
        user_id=payload.user_id,
        features=features,
        timestamp=ts,
    )

    logger.info(f"Action logged | user_id={payload.user_id} | buffer_length={new_len}")

    # ── Update Knowledge State via Redis ─────────────────────────────────────
    # Look up question metadata from registry to resolve skill, difficulty, course_id, quiz_id
    try:
        registry = await get_question_registry()
        ks_service = await get_knowledge_state_service()

        metadata = await registry.get(payload.question_id)
        if metadata:
            # Resolve fields from registry
            skill = metadata.skill
            difficulty = metadata.difficulty
            course_id = metadata.course_id
            quiz_id = metadata.quiz_id

            await ks_service.update_from_action(
                user_id=payload.user_id,
                skill=skill,
                correct=payload.correct,
                hint_count=int(payload.hint_count),
                attempt_count=int(payload.attempt_count),
                difficulty=difficulty,
                course_id=course_id,
                quiz_id=quiz_id,
            )
            logger.debug(
                f"Knowledge state updated | user={payload.user_id} | "
                f"question_id={payload.question_id} | skill={skill}"
            )
        else:
            logger.warning(
                f"Question {payload.question_id} not found in registry. "
                f"Knowledge state not updated."
            )
    except Exception as e:
        # Non-critical — don't fail the request if KS update fails
        logger.error(f"Failed to update knowledge state: {e}")

    return LogResponse(status="logged", buffer_length=new_len)


@router.post(
    "/predict",
    response_model=AffectResponse,
    summary="LSTM-only affect prediction (no FER)",
)
async def predict_affect(request: PredictRequest) -> AffectResponse:
    """
    POST /affect/predict
    LSTM-only. Returns soft probability vector over 4 affect classes.
    Use /affect/fuse for the full LSTM + FER fused state vector.
    """
    logger.info(f"LSTM predict | user_id={request.user_id}")

    sequence = session_buffer.get_sequence(request.user_id)

    if sequence is None:
        buffered = session_buffer.buffer_length(request.user_id)
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=(
                f"Not enough actions logged for user '{request.user_id}' "
                f"(need ≥ 2, have {buffered})."
            ),
        )

    try:
        probabilities = affect_model.predict(sequence)
    except Exception as exc:
        logger.error(f"LSTM inference failed for user {request.user_id}: {exc}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Affect model inference failed: {str(exc)}",
        )

    return AffectResponse(
        user_id=request.user_id,
        sequence_length=sequence.shape[0],
        probabilities=probabilities,
    )


@router.post("/session/reset", summary="Reset the LSTM session buffer for a user")
async def reset_session(request: PredictRequest):
    logger.info(f"Session reset | user_id={request.user_id}")
    session_buffer.clear(request.user_id)
    fer_store.clear(request.user_id)
    return {"status": "reset", "user_id": request.user_id}


# ── New endpoints (FER + Fusion) ──────────────────────────────────────────────

@router.post(
    "/log/frames",
    response_model=FerLogResponse,
    summary="Process 5 face frames via FER API and store the emotion vector",
    description=(
        "Called twice per question episode. "
        "Occasion 1: when the question is shown. "
        "Occasion 2: when the result is shown after the learner answers. "
        "Each call sends 5 base64-encoded frames to the HuggingFace FER API, "
        "aggregates results using confidence-weighted frequency, "
        "and stores the resulting emotion vector for fusion."
    ),
)
async def log_frames(payload: FramesLog) -> FerLogResponse:
    """
    POST /affect/log/frames

    Processes frames through dima806/facial_emotions_image_detection on HuggingFace.
    Stores the resulting FER vector keyed by user_id and occasion number.
    The stored vector is consumed by POST /affect/fuse.
    """
    logger.info(
        f"FER frames received | user_id={payload.user_id} | "
        f"occasion={payload.occasion} | frames={len(payload.frames_b64)}"
    )

    # ── Call FER API for all frames ───────────────────────────────────────────
    try:
        fer_vector = await process_frames(payload.frames_b64)
    except FerServiceError as exc:
        # All frames failed — FER unavailable for this occasion
        # Do NOT raise 500 — FER is optional, log and return error info
        logger.error(f"FER failed for user {payload.user_id} occasion {payload.occasion}: {exc}")
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=(
                f"FER service unavailable for occasion {payload.occasion}: {str(exc)}. "
                f"Fusion will proceed without FER for this episode."
            ),
        )

    # ── Store FER vector for this occasion ────────────────────────────────────
    fer_store.store_occasion(
        user_id=payload.user_id,
        occasion=payload.occasion,
        fer_vector=fer_vector,
    )

    # ── Build response ────────────────────────────────────────────────────────
    fer_classes = ["angry", "disgust", "fear", "happy", "neutral", "sad", "surprise"]
    fer_dict    = {cls: float(fer_vector[i]) for i, cls in enumerate(fer_classes)}
    top_emotion = max(fer_dict, key=fer_dict.get)

    logger.info(
        f"FER stored | user_id={payload.user_id} | "
        f"occasion={payload.occasion} | top={top_emotion}"
    )

    return FerLogResponse(
        status="fer_logged",
        user_id=payload.user_id,
        occasion=payload.occasion,
        frames_processed=len(payload.frames_b64),
        top_emotion=top_emotion,
        fer_vector=fer_dict,
    )


@router.post(
    "/fuse",
    response_model=FusionResponse,
    summary="Fuse LSTM + FER into the RL engine state vector",
    description=(
        "Called once per question episode, after both /affect/log/frames occasions "
        "and /affect/log/action have been called. "
        "Runs LSTM inference on the buffered action sequence, "
        "combines the two FER occasion vectors using temporal weighting (0.3/0.7), "
        "and concatenates both into the 11-dimensional fused state vector. "
        "If FER is unavailable, returns the 4-dimensional LSTM-only vector."
    ),
)
async def fuse_affect(request: FusionRequest) -> FusionResponse:
    """
    POST /affect/fuse

    The main endpoint for the RL engine integration.
    Returns the full fused state vector every question episode.

    Fused vector layout (when FER available):
      [CONCENTRATING, BORED, FRUSTRATED, CONFUSED,
       angry, disgust, fear, happy, neutral, sad, surprise]
      → 11 floats, RL engine receives this as its state input
    """
    logger.info(f"Fusion request | user_id={request.user_id}")

    # ── Step 1: Run LSTM inference ────────────────────────────────────────────
    sequence = session_buffer.get_sequence(request.user_id)

    if sequence is None:
        buffered = session_buffer.buffer_length(request.user_id)
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=(
                f"Not enough actions for LSTM (need ≥ 2, have {buffered}). "
                f"Call POST /affect/log/action at least twice first."
            ),
        )

    try:
        lstm_vector = affect_model.predict(sequence)
    except Exception as exc:
        logger.error(f"LSTM inference failed during fusion for {request.user_id}: {exc}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"LSTM inference failed: {str(exc)}",
        )

    logger.info(f"LSTM inference done | user_id={request.user_id}")

    # ── Step 2: Retrieve stored FER occasion vectors ──────────────────────────
    # FER is optional — if missing, fuse() returns LSTM-only vector
    fer_vector_1, fer_vector_2 = fer_store.get_occasions(request.user_id)

    if fer_vector_1 is None:
        logger.warning(f"Fusion: FER occasion 1 missing for {request.user_id}")
    if fer_vector_2 is None:
        logger.warning(f"Fusion: FER occasion 2 missing for {request.user_id}")

    # ── Step 3: Fuse LSTM + FER ───────────────────────────────────────────────
    fusion_result = fuse(
        lstm_vector=lstm_vector,
        fer_vector_1=fer_vector_1,
        fer_vector_2=fer_vector_2,
    )

    # ── Step 4: Clear FER store after fusion ──────────────────────────────────
    # Prevents stale FER data from contaminating the next question episode.
    # LSTM buffer is NOT cleared — it accumulates across the full session.
    fer_store.clear(request.user_id)

    logger.info(
        f"Fusion complete | user_id={request.user_id} | "
        f"dim={fusion_result['vector_dim']} | "
        f"fer_available={fusion_result['fer_available']}"
    )

    return FusionResponse(
        user_id=request.user_id,
        fused_vector=fusion_result["fused_vector"],
        lstm_vector=fusion_result["lstm_vector"],
        fer_vector=fusion_result["fer_vector"],
        fer_available=fusion_result["fer_available"],
        vector_dim=fusion_result["vector_dim"],
        sequence_length=int(sequence.shape[0]),
    )