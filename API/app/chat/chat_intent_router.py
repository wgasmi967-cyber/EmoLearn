from __future__ import annotations

from typing import Optional, Union
from app.chat.schemas import ChatConversationState
from app.utils.logger import logger
from app.utils.config import settings


class ChatIntentRouter:
    """Lightweight, rule-based intent classifier for the chat subsystem.
        Repurposed as a lightweight pre-retrieval classifier.

        Returns a dict with keys:
            - `mode`: "knowledge" | "smalltalk" (keeps semantic meaning for callers)
            - `needs_retrieval`: bool indicating whether to run the vector retriever
    """

    def classify(self, similarity_score_or_message: Union[float, str], state: Optional[ChatConversationState] = None) -> dict:
        """Classify whether retrieval should be used based on a similarity score.

        New behaviour: callers should pass a numeric `similarity_score` (float).
        The router compares the score against a single configurable threshold
        (`settings.RETRIEVER_CONFIDENCE_THRESHOLD`), defaulting to 0.45 when
        not set. For backward compatibility, if a string message is passed,
        the method logs a deprecation warning and returns a safe default
        indicating no retrieval.

        Returns a dict: {"mode": "knowledge"|"smalltalk", "needs_retrieval": bool}
        """

        # Try to coerce numeric input (score)
        try:
            similarity_score = float(similarity_score_or_message)
        except Exception:
            # Backwards compatibility: called with message string
            logger.warning(
                "IntentRouter.classify called with a message string — router now expects a similarity score."
            )
            return {"mode": "smalltalk", "needs_retrieval": False}

        threshold = getattr(settings, "RETRIEVER_CONFIDENCE_THRESHOLD", 0.45)
        needs_retrieval = similarity_score >= threshold
        mode = "knowledge" if needs_retrieval else "smalltalk"

        logger.info(
            f"IntentRouter.classify_by_score | score={similarity_score:.4f} | threshold={threshold} | needs_retrieval={needs_retrieval}"
        )

        return {"mode": mode, "needs_retrieval": needs_retrieval}


async def get_chat_intent_router() -> ChatIntentRouter:
    return ChatIntentRouter()
