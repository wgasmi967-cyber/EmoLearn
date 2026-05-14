from datetime import datetime, timezone

from fastapi import APIRouter, HTTPException, status

from app.schemas.emotion_schema import EmotionResultRequest, EmotionResultResponse
from app.services.firebase_client import get_db
from app.services.gamification_service import get_gamification_service
from app.utils.logger import logger


router = APIRouter(prefix="/emotion", tags=["Emotion"])


@router.post(
    "/result",
    response_model=EmotionResultResponse,
    status_code=status.HTTP_200_OK,
    summary="Store on-device emotion session result",
)
async def post_emotion_result(payload: EmotionResultRequest) -> EmotionResultResponse:
    logger.info(
        "EMOTION_RESULT_RECEIVED | user_id=%s | session_id=%s | question_id=%s | trigger=%s | no_face=%s | frames=%d/%d",
        payload.userId,
        payload.sessionId,
        getattr(payload, 'questionId', 'N/A'),
        getattr(payload, 'trigger', 'N/A'),
        payload.noFaceDetected,
        payload.framesWithFace,
        payload.totalFramesProcessed,
    )
    vector = payload.vector.to_dict()

    server_dominant = max(vector, key=vector.get)
    client_dominant = payload.dominantEmotion

    if payload.framesWithFace > 0:
        total = payload.vector.total()
        if abs(total - 1.0) > 0.01:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail=f"vector must sum to 1.0 (+/-0.01), got {total:.4f}",
            )

    if payload.framesWithFace > 0 and client_dominant != server_dominant:
        logger.warning(
            "EMOTION_DOMINANT_MISMATCH | user_id=%s | session_id=%s | client=%s | server=%s",
            payload.userId,
            payload.sessionId,
            client_dominant,
            server_dominant,
        )

    badges_unlocked: list[str] = []
    status_value = "processed"

    if payload.noFaceDetected:
        status_value = "no_face"
    else:
        try:
            gam_service = await get_gamification_service()
            badges_unlocked = await gam_service.evaluate_emotion_performance(
                user_id=payload.userId,
                vector=vector,
                frames_with_face=payload.framesWithFace,
                dominant_emotion=server_dominant,
            )
        except Exception as exc:
            logger.warning(
                "EMOTION_BADGE_EVAL_FAILED | user_id=%s | session_id=%s | error=%s",
                payload.userId,
                payload.sessionId,
                exc,
            )

    db = get_db()
    doc_ref = (
        db.collection("users")
        .document(payload.userId)
        .collection("emotionSessions")
        .document(payload.sessionId)
    )

    stored_record = {
        "userId": payload.userId,
        "sessionId": payload.sessionId,
        "vector": vector,
        "dominantEmotion": server_dominant,
        "clientDominantEmotion": client_dominant,
        "framesWithFace": payload.framesWithFace,
        "totalFramesProcessed": payload.totalFramesProcessed,
        "noFaceDetected": payload.noFaceDetected,
        "durationSeconds": payload.durationSeconds,
        "status": status_value,
        "badgesUnlocked": badges_unlocked,
        "createdAt": datetime.now(timezone.utc).isoformat(),
    }
    doc_ref.set(stored_record, merge=True)

    return EmotionResultResponse(
        success=True,
        status=status_value,
        dominantEmotion=server_dominant,
        badgesUnlocked=badges_unlocked,
        sessionId=payload.sessionId,
    )
