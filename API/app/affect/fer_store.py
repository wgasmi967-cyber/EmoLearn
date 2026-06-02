"""
app/affect/fer_store.py
In-memory store for per-question FER occasion vectors.

Keyed by (user_id, session_id, question_id) so FER never bleeds across
questions within a session or across concurrent sessions.

Occasion 1: captured when question is shown
Occasion 2: captured when result is shown
"""

import numpy as np

from app.utils.logger import logger


class FerStore:
    """
    Per-question storage for FER occasion vectors.

    Stores up to 2 vectors per (user, session, question) composite key.
    Cleared per-question after fusion handoff, or per-user on session reset.
    """

    def __init__(self):
        self._store: dict[tuple[str, str, str], dict] = {}

    def store_occasion(
        self,
        user_id: str,
        session_id: str,
        question_id: str,
        occasion: int,
        fer_vector: np.ndarray,
    ) -> None:
        key = (user_id, session_id, question_id)
        if key not in self._store:
            self._store[key] = {"occasion_1": None, "occasion_2": None}

        self._store[key][f"occasion_{occasion}"] = fer_vector

        logger.info(
            f"FER stored | user={user_id} | session={session_id} | "
            f"question={question_id} | occasion={occasion} | "
            f"top={self._top_emotion(fer_vector)}"
        )

    def get_occasions(
        self,
        user_id: str,
        session_id: str,
        question_id: str,
    ) -> tuple[np.ndarray | None, np.ndarray | None]:
        key = (user_id, session_id, question_id)
        if key not in self._store:
            return None, None
        entry = self._store[key]
        return entry.get("occasion_1"), entry.get("occasion_2")

    def clear_question(self, user_id: str, session_id: str, question_id: str) -> None:
        key = (user_id, session_id, question_id)
        self._store.pop(key, None)
        logger.debug(f"FER cleared | user={user_id} | question={question_id}")

    def clear(self, user_id: str) -> None:
        keys_to_remove = [k for k in self._store if k[0] == user_id]
        for k in keys_to_remove:
            del self._store[k]
        logger.debug(f"FER store cleared for user={user_id} ({len(keys_to_remove)} entries)")

    def _top_emotion(self, fer_vector: np.ndarray) -> str:
        fer_classes = ["happy", "neutral", "confused"]
        return fer_classes[int(np.argmax(fer_vector))]
