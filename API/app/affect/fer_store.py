"""
app/affect/fer_store.py
────────────────────────────────────────────────────────────
In-memory store for per-user FER occasion vectors.

RESPONSIBILITY:
  Holds the two FER vectors per user per question episode:
    - occasion_1: captured when question is shown
    - occasion_2: captured when result is shown

  Both vectors are held until /affect/fuse is called,
  at which point they are consumed and cleared.

DESIGN:
  - Pure in-memory dict — no Redis, no DB
  - Keyed by user_id
  - Stores numpy arrays directly
  - Cleared after fusion to prevent stale FER data
    from contaminating the next question episode
────────────────────────────────────────────────────────────
"""

import numpy as np

from app.utils.logger import logger


class FerStore:
    """
    Per-user storage for FER occasion vectors.

    Stores up to 2 vectors per user (occasion 1 and occasion 2).
    Both are consumed and cleared when fusion is triggered.
    """

    def __init__(self):
        # user_id → {"occasion_1": np.ndarray | None, "occasion_2": np.ndarray | None}
        self._store: dict[str, dict] = {}

    def store_occasion(
        self,
        user_id:    str,
        occasion:   int,          # 1 or 2
        fer_vector: np.ndarray,
    ) -> None:
        """
        Store a FER vector for a given occasion.

        Args:
            user_id:    learner identifier
            occasion:   1 (question shown) or 2 (result shown)
            fer_vector: normalized FER probability vector (7,)
        """
        if user_id not in self._store:
            self._store[user_id] = {"occasion_1": None, "occasion_2": None}

        key = f"occasion_{occasion}"
        self._store[user_id][key] = fer_vector

        logger.info(
            f"FER stored | user_id={user_id} | "
            f"occasion={occasion} | "
            f"top_emotion={self._top_emotion(fer_vector)}"
        )

    def get_occasions(
        self,
        user_id: str,
    ) -> tuple[np.ndarray | None, np.ndarray | None]:
        """
        Retrieve both occasion vectors for a user.

        Args:
            user_id: learner identifier

        Returns:
            Tuple (occasion_1_vector, occasion_2_vector)
            Either can be None if that occasion hasn't been logged yet.
        """
        if user_id not in self._store:
            return None, None

        entry = self._store[user_id]
        return entry.get("occasion_1"), entry.get("occasion_2")

    def clear(self, user_id: str) -> None:
        """
        Clear both occasion vectors for a user after fusion.

        Called by /affect/fuse after the fused vector is returned
        so stale FER data doesn't affect the next question episode.

        Args:
            user_id: learner identifier
        """
        self._store.pop(user_id, None)
        logger.debug(f"FER store cleared | user_id={user_id}")

    def _top_emotion(self, fer_vector: np.ndarray) -> str:
        """Return the name of the highest-probability emotion for logging."""
        fer_classes = ["angry", "disgust", "fear", "happy", "neutral", "sad", "surprise"]
        return fer_classes[int(np.argmax(fer_vector))]