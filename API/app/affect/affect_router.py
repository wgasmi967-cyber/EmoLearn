"""
app/affect/affect_router.py
---------------------------
FastAPI router for the affect detection and adaptive question flow.

New architecture:
  - POST /affect/log/action updates the LSTM state, runs RL, and prepares the next question
  - POST /affect/log/frames is optional legacy FER capture support
  - GET  /affect/health keeps module monitoring simple
  - POST /affect/session/reset clears the per-user affect buffers
"""

import asyncio
from datetime import datetime
from functools import lru_cache

from fastapi import APIRouter, Depends, HTTPException, status

from app.RL.action_executor import ActionExecutor
from app.RL.rl_state_builder import RLStateBuilder
from app.RL.rule_based_policy import RuleBasedPolicy
from app.affect.feature_extractor import extract_action_features
from app.affect.fer_store import FerStore
from app.affect.fusion import combine_fer_occasions
from app.affect.session_buffer import SessionBuffer
from app.schemas.affect_schema import ActionLog, FerLogResponse, FramesLog, LogResponse, PredictRequest
from app.services.affect_service import affect_model
from app.services.fer_service import FerServiceError, process_frames
from app.services.knowledge_state_service import get_knowledge_state_service
from app.services.question_registry import get_question_registry
from app.services.session_manager import SessionManager
from app.services.gamification_service import get_gamification_service
from app.services.learning_progress_service import get_learning_progress_service
from app.utils.logger import logger


router = APIRouter(prefix="/affect", tags=["Affect Detection"])

session_buffer = SessionBuffer()
_prefetch_tasks: set[asyncio.Task] = set()


def _get_fer_store() -> FerStore:
    from app.api.emotion_routes import get_fer_store
    return get_fer_store()


def _track_prefetch_task(task: asyncio.Task, user_id: str, question_id: str) -> None:
    _prefetch_tasks.add(task)

    def _on_done(done_task: asyncio.Task) -> None:
        _prefetch_tasks.discard(done_task)
        try:
            result = done_task.result()
            logger.info(
                f"QUESTION_PREFETCH_BACKGROUND_DONE | user_id={user_id} | question_id={question_id} | "
                f"next_question_ready={result.get('question') is not None if isinstance(result, dict) else False} | "
                f"session_ended={result.get('session_ended', False) if isinstance(result, dict) else False}"
            )
        except Exception as exc:
            logger.error(
                f"QUESTION_PREFETCH_BACKGROUND_ERROR | user_id={user_id} | question_id={question_id} | error={exc}"
            )

    task.add_done_callback(_on_done)


@lru_cache()
def get_rl_state_builder() -> RLStateBuilder:
    return RLStateBuilder()


@lru_cache()
def get_rule_based_policy() -> RuleBasedPolicy:
    return RuleBasedPolicy()


@lru_cache()
def get_action_executor() -> ActionExecutor:
    return ActionExecutor()


@lru_cache()
def get_session_manager() -> SessionManager:
    return SessionManager()


@router.get("/health", summary="Affect module health check")
async def affect_health():
    return {"status": "ok", "model": "affect_lstm_v1"}


@router.post("/log/action", response_model=LogResponse, summary="Log a learner action and prepare the next question")
async def log_action(
    payload: ActionLog,
    state_builder: RLStateBuilder = Depends(get_rl_state_builder),
    policy: RuleBasedPolicy = Depends(get_rule_based_policy),
    executor: ActionExecutor = Depends(get_action_executor),
    session_manager: SessionManager = Depends(get_session_manager),
) -> LogResponse:
    logger.info(
        f"LOG_ACTION_START | user_id={payload.user_id} | "
        f"question_id={payload.question_id} | correct={payload.correct} | hints={payload.hint_count} | attempts={payload.attempt_count}"
    )

    try:
        ts = datetime.fromisoformat(payload.end_time)
    except ValueError:
        ts = datetime.utcnow()
        logger.warning(
            f"Could not parse end_time='{payload.end_time}' for user {payload.user_id}. Using current UTC time."
        )

    current_len = session_buffer.buffer_length(payload.user_id)
    action_dict = payload.model_dump()
    action_dict["skill"] = "UNK"
    features = extract_action_features(
        action=action_dict,
        ohe=affect_model.ohe,
        action_idx=current_len,
        max_idx=current_len,
    )

    new_len = session_buffer.add_action(
        user_id=payload.user_id,
        features=features,
        timestamp=ts,
    )
    logger.debug(
        f"SESSION_BUFFER_UPDATED | user_id={payload.user_id} | buffer_length={new_len} | "
        f"feature_dim={len(features) if hasattr(features, '__len__') else 'n/a'}"
    )

    registry = await get_question_registry()
    question_meta = await registry.get(payload.question_id)

    if question_meta is None:
        logger.warning(
            f"QUESTION_META_MISSING | question_id={payload.question_id} | "
            "using fallback metadata for KS update and RL tracing"
        )
    else:
        logger.debug(
            f"QUESTION_META_RESOLVED | question_id={payload.question_id} | quiz_id={question_meta.quiz_id} | "
            f"course_id={question_meta.course_id} | skill={question_meta.skill} | difficulty={question_meta.difficulty} | "
            f"is_last_question={question_meta.is_last_question}"
        )

    ks_service = await get_knowledge_state_service()
    updated_ks = await ks_service.update_from_action(
        user_id=payload.user_id,
        skill=question_meta.skill if question_meta else "UNK",
        correct=bool(payload.correct),
        hint_count=int(payload.hint_count),
        attempt_count=int(payload.attempt_count),
        difficulty=question_meta.difficulty if question_meta else "medium",
        course_id=question_meta.course_id if question_meta else None,
        quiz_id=question_meta.quiz_id if question_meta else None,
    )

    gamification_result = None
    gam_service = None
    learning_result = None
    try:
        gam_service = await get_gamification_service()
        gamification_result = await gam_service.on_answer_submitted(
            user_id=payload.user_id,
            correct=bool(payload.correct),
            used_hint=(int(payload.hint_count) > 0),
            question_id=payload.question_id,
            skill=question_meta.skill if question_meta else "UNK",
        )
    except Exception as gam_err:
        logger.warning(f"Gamification answer update failed (non-critical): {gam_err}")

    if question_meta and question_meta.course_id:
        try:
            learning_service = await get_learning_progress_service()
            learning_result = await learning_service.record_quiz_answer(
                user_id=payload.user_id,
                course_id=question_meta.course_id,
                is_correct=bool(payload.correct),
            )
        except Exception as progress_err:
            logger.warning(f"Learning progress quiz update failed (non-critical): {progress_err}")

    if updated_ks is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"No session found for user_id={payload.user_id}. Initialize session first.",
        )
    logger.debug(
        f"KS_UPDATED | user_id={payload.user_id} | session_id={updated_ks.session_id} | "
        f"questions_completed={updated_ks.questions_completed} | mastery_estimate={getattr(updated_ks, 'mastery_estimate', 'n/a')} | "
        f"recent_accuracy={getattr(updated_ks, 'recent_accuracy', 'n/a')} | hint_rate_norm={getattr(updated_ks, 'hint_rate_norm', 'n/a')}"
    )

    sequence = session_buffer.get_sequence(payload.user_id)
    if sequence is None:
        lstm_vector = {
            "CONCENTRATING": 0.25,
            "BORED": 0.25,
            "FRUSTRATED": 0.25,
            "CONFUSED": 0.25,
        }
        logger.debug(
            f"LSTM_FALLBACK_USED | user_id={payload.user_id} | reason=insufficient_sequence | "
            f"probabilities={lstm_vector}"
        )
    else:
        lstm_vector = affect_model.predict(sequence)
        logger.debug(
            f"LSTM_PREDICTION | user_id={payload.user_id} | sequence_length={len(sequence)} | "
            f"probabilities={lstm_vector}"
        )

    fer_vector = None
    fer_source = "NONE"
    store = _get_fer_store()
    session_id = updated_ks.session_id if updated_ks else ""
    occ1, occ2 = store.get_occasions(payload.user_id, session_id, payload.question_id)

    if occ1 is not None or occ2 is not None:
        if occ1 is not None and occ2 is not None:
            combined = combine_fer_occasions(occ1, occ2)
            fer_source = "STORE_FUSED"
        elif occ2 is not None:
            combined = occ2
            fer_source = "STORE_OCC2_ONLY"
        else:
            combined = occ1
            fer_source = "STORE_OCC1_ONLY"
        fer_vector = {
            "happy": float(combined[0]),
            "neutral": float(combined[1]),
            "confused": float(combined[2]),
        }
        logger.debug(
            f"FER_FROM_STORE | user_id={payload.user_id} | source={fer_source} | fer_vector={fer_vector}"
        )
    elif payload.fer_vector:
        fer_vector = {
            "happy": float(payload.fer_vector.get("happy", 0.0)),
            "neutral": float(payload.fer_vector.get("neutral", 0.0)),
            "confused": float(payload.fer_vector.get("frustrated", payload.fer_vector.get("confused", 0.0))),
        }
        fer_source = "REQUEST_FALLBACK"
        logger.debug(
            f"FER_FROM_REQUEST | user_id={payload.user_id} | "
            f"nb_frames={payload.fer_vector.get('nb_frames', 0)} | fer_vector={fer_vector}"
        )
    else:
        logger.debug(f"FER_VECTOR_MISSING | user_id={payload.user_id} | using LSTM+KS only")

    state_result = state_builder.build_state_vector(
        ks=updated_ks,
        lstm_vector=lstm_vector,
        fer_vector=fer_vector,
        lstm_prev=None,
    )
    logger.debug(
        f"RL_STATE_BUILT | user_id={payload.user_id} | mastery_zone={state_result.get('mastery_zone')} | "
        f"state_vector={state_result.get('state_vector')} | lstm_deltas={state_result.get('lstm_deltas')}"
    )
    ks_metrics = state_builder.extract_ks_metrics_for_policy(updated_ks)
    action_bundle = policy.decide(
        ks_metrics=ks_metrics,
        lstm_deltas=state_result["lstm_deltas"],
        fer_vector=fer_vector,
        mastery_zone=state_result["mastery_zone"],
    )
    logger.info(
        f"RL_DECISION | user_id={payload.user_id} | difficulty={action_bundle.get('difficulty')} | "
        f"question_type={action_bundle.get('question_type')} | trigger_hint={action_bundle.get('trigger_hint')} | "
        f"end_session={action_bundle.get('end_session')} | give_encouragement={action_bundle.get('give_encouragement')} | "
        f"camera_used={action_bundle.get('camera_used')}"
    )

    await session_manager.log_rl_decision(
        user_id=payload.user_id,
        session_id=updated_ks.session_id,
        action_bundle=action_bundle,
    )

    document_id = question_meta.course_id if question_meta else (updated_ks.current_course_id or "")
    quiz_id = (
        updated_ks.current_quiz_id
        or (question_meta.quiz_id if question_meta and question_meta.quiz_id else "")
        or updated_ks.session_id
        or document_id
        or payload.question_id
    )
    if quiz_id and updated_ks.current_quiz_id != quiz_id:
        updated_ks.current_quiz_id = quiz_id
        await ks_service._save(updated_ks)
        logger.debug(
            f"KS_QUIZ_ID_BACKFILLED | user_id={payload.user_id} | session_id={updated_ks.session_id} | quiz_id={quiz_id}"
        )
    next_question_order = updated_ks.questions_completed + 1
    logger.info(
        f"QUESTION_PREFETCH_TARGET | user_id={payload.user_id} | quiz_id={quiz_id} | "
        f"document_id={document_id} | next_question_order={next_question_order} | "
        f"end_session={action_bundle.get('end_session', False)}"
    )

    active_pack_id = "classic_coach"
    try:
        if gam_service is None:
            gam_service = await get_gamification_service()
        player_state = await gam_service.get_player_state(payload.user_id)
        active_pack_id = player_state.active_encouragement_pack_id or "classic_coach"
    except Exception as pack_err:
        logger.warning(f"Active encouragement pack lookup failed (non-critical): {pack_err}")

    execution_task = asyncio.create_task(executor.execute_action(
        user_id=payload.user_id,
        session_id=updated_ks.session_id,
        action_bundle=action_bundle,
        document_id=document_id,
        quiz_id=quiz_id,
        question_id=payload.question_id,
        pack_id=active_pack_id,
    ))
    _track_prefetch_task(execution_task, payload.user_id, payload.question_id)

    store.clear_question(payload.user_id, session_id, payload.question_id)

    logger.info(
        f"LOG_ACTION_END | user_id={payload.user_id} | buffer_length={new_len} | "
        f"question_id={payload.question_id} | next_question_ready=background_pending | "
        "session_ended=background_pending"
    )

    new_badges = list(gamification_result.new_badges if gamification_result else [])
    completion_xp = learning_result.get("course_completion_xp") if isinstance(learning_result, dict) else None
    if completion_xp:
        for badge in completion_xp.new_badges:
            if badge not in new_badges:
                new_badges.append(badge)

    return LogResponse(
        status="logged",
        buffer_length=new_len,
        xp_earned=(
            (gamification_result.xp_earned if gamification_result else 0)
            + (completion_xp.xp_earned if completion_xp else 0)
        ),
        xp_total=completion_xp.xp_total if completion_xp else (gamification_result.xp_total if gamification_result else 0),
        level=completion_xp.level if completion_xp else (gamification_result.level if gamification_result else 1),
        new_badges=new_badges,
        course_completed=bool(learning_result and learning_result.get("completed_now")),
        course_id=question_meta.course_id if question_meta else None,
    )


@router.post(
    "/log/frames",
    response_model=FerLogResponse,
    summary="Process 5 face frames via FER API and store the emotion vector",
)
async def log_frames(payload: FramesLog) -> FerLogResponse:
    logger.info(
        f"FER frames received | user_id={payload.user_id} | occasion={payload.occasion} | frames={len(payload.frames_b64)}"
    )

    try:
        fer_vector = await process_frames(payload.frames_b64)
    except FerServiceError as exc:
        logger.error(f"FER failed for user {payload.user_id} occasion {payload.occasion}: {exc}")
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=(
                f"FER service unavailable for occasion {payload.occasion}: {str(exc)}. "
                "Fusion is not used in the new flow."
            ),
        )

    _get_fer_store().store_occasion(
        user_id=payload.user_id,
        session_id="legacy",
        question_id="legacy",
        occasion=payload.occasion,
        fer_vector=fer_vector,
    )

    fer_classes = ["happy", "neutral", "confused"]
    fer_dict = {cls: float(fer_vector[i]) for i, cls in enumerate(fer_classes[: len(fer_vector)])}
    top_emotion = max(fer_dict, key=fer_dict.get) if fer_dict else "neutral"

    return FerLogResponse(
        status="fer_logged",
        user_id=payload.user_id,
        occasion=payload.occasion,
        frames_processed=len(payload.frames_b64),
        top_emotion=top_emotion,
        fer_vector=fer_dict,
    )


@router.post("/session/reset", summary="Reset the LSTM session buffer for a user")
async def reset_session(request: PredictRequest):
    logger.info(f"Session reset | user_id={request.user_id}")
    session_buffer.clear(request.user_id)
    _get_fer_store().clear(request.user_id)
    return {"status": "reset", "user_id": request.user_id}
