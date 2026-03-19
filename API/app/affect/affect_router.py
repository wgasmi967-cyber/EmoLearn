"""
app/affect/affect_router.py
────────────────────────────────────────────────────────────
FastAPI router for the Affect Detection module.

PREFIX:  /affect
TAG:     Affect Detection

ENDPOINTS:
  POST /affect/log/action    → Log one learner action into the session buffer
  POST /affect/predict       → Run LSTM inference, return soft probability vector
  POST /affect/session/reset → Clear the buffer for a user
  GET  /affect/health        → Confirm affect module is running
────────────────────────────────────────────────────────────
"""

from datetime import datetime

from fastapi import APIRouter, HTTPException, status

from app.affect.feature_extractor import extract_action_features
from app.affect.session_buffer import SessionBuffer
from app.schemas.affect_schema import (
    ActionLog,
    AffectResponse,
    LogResponse,
    PredictRequest,
)
from app.services.affect_service import affect_model
from app.utils.logger import logger


# ── Router ────────────────────────────────────────────────────────────────────

router = APIRouter(
    prefix="/affect",
    tags=["Affect Detection"],
)


# ── Shared buffer singleton ───────────────────────────────────────────────────

session_buffer = SessionBuffer()


# ── Endpoints ─────────────────────────────────────────────────────────────────

@router.get("/health", summary="Affect module health check")
async def affect_health():
    return {"status": "ok", "model": "affect_lstm_v1"}


@router.post(
    "/log/action",
    response_model=LogResponse,
    summary="Log a learner action into the session buffer",
)
async def log_action(payload: ActionLog) -> LogResponse:
    logger.info(f"Logging action | user_id={payload.user_id} | skill={payload.skill}")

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
    action_dict = payload.model_dump()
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
    return LogResponse(status="logged", buffer_length=new_len)


@router.post(
    "/predict",
    response_model=AffectResponse,
    summary="Predict affect state — returns soft probability vector",
)
async def predict_affect(request: PredictRequest) -> AffectResponse:
    """
    POST /affect/predict

    Runs LSTM inference on the buffered action sequence.
    Returns the raw normalized probability vector over the 4 affect classes.
    No argmax, no confidence, no intervention — just the distribution.
    Requires at least 2 logged actions.
    """
    logger.info(f"Predict request | user_id={request.user_id}")

    # ── Get buffered sequence ─────────────────────────────────────────────────
    sequence = session_buffer.get_sequence(request.user_id)

    if sequence is None:
        buffered = session_buffer.buffer_length(request.user_id)
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=(
                f"Not enough actions logged for user '{request.user_id}' "
                f"(need ≥ 2, have {buffered}). "
                f"Call POST /affect/log/action at least twice first."
            ),
        )

    logger.info(
        f"Running LSTM inference | user_id={request.user_id} | "
        f"sequence_length={sequence.shape[0]}"
    )

    # ── Run inference — returns soft probability vector only ──────────────────
    try:
        probabilities = affect_model.predict(sequence)
    except Exception as exc:
        logger.error(f"LSTM inference failed for user {request.user_id}: {exc}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Affect model inference failed: {str(exc)}",
        )

    logger.info(
        f"Prediction complete | user_id={request.user_id} | "
        f"probs={probabilities}"
    )

    # ── Return raw probability vector ─────────────────────────────────────────
    return AffectResponse(
        user_id=request.user_id,
        sequence_length=sequence.shape[0],
        probabilities=probabilities,
    )


@router.post("/session/reset", summary="Reset the session buffer for a user")
async def reset_session(request: PredictRequest):
    logger.info(f"Session reset | user_id={request.user_id}")
    session_buffer.clear(request.user_id)
    return {"status": "reset", "user_id": request.user_id}