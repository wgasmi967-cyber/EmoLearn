"""
app/affect/session_buffer.py
────────────────────────────────────────────────────────────
In-memory session buffer for per-user action feature sequences.

RESPONSIBILITY:
  Accumulates feature vectors for each learner over the course
  of a session. The LSTM model requires a sequence of T timesteps
  to predict affect state — this buffer provides that sequence.

DESIGN DECISIONS:
  - Pure in-memory (dict) — no Redis, no DB
  - Auto-resets if learner is inactive for > 5 minutes
    (gap detection prevents stale sessions from polluting predictions)
  - Thread-safe enough for single-process FastAPI with asyncio
    (no concurrent writes per user in normal usage)

LIFECYCLE:
  Flutter logs action → add_action() appends feature vector
  Flutter requests prediction → get_sequence() returns stacked array
  Session ends or resets → clear() empties the buffer
────────────────────────────────────────────────────────────
"""

from datetime import datetime, timedelta

import numpy as np


# If no action is logged for this duration, reset the buffer on next action
SESSION_GAP_MINUTES = 5


class SessionBuffer:
    """
    Per-user in-memory buffer of LSTM input feature vectors.

    Internal state:
      _sequences  : user_id → list of np.ndarray, each shape (F,)
      _last_action: user_id → datetime of last logged action
    """

    def __init__(self):
        self._sequences:   dict[str, list[np.ndarray]] = {}
        self._last_action: dict[str, datetime]         = {}

    def add_action(
        self,
        user_id:   str,
        features:  np.ndarray,
        timestamp: datetime,
    ) -> int:
        """
        Append a feature vector to the user's buffer.

        If the gap since the last action exceeds SESSION_GAP_MINUTES,
        the buffer is silently reset before appending — this prevents
        a new session from being contaminated by a previous one.

        Args:
            user_id:   learner identifier
            features:  1-D numpy array of shape (F,) from feature_extractor
            timestamp: datetime of this action (from ActionLog.end_time)

        Returns:
            Current buffer length for this user after append.
        """
        # ── Gap detection — reset stale sessions ──────────────────────────────
        if user_id in self._last_action:
            gap = timestamp - self._last_action[user_id]
            if gap > timedelta(minutes=SESSION_GAP_MINUTES):
                self.clear(user_id)

        # ── Initialise buffer for new user ────────────────────────────────────
        if user_id not in self._sequences:
            self._sequences[user_id] = []

        # ── Append and update timestamp ───────────────────────────────────────
        self._sequences[user_id].append(features)
        self._last_action[user_id] = timestamp

        return len(self._sequences[user_id])

    def get_sequence(self, user_id: str) -> np.ndarray | None:
        """
        Return the full action sequence for a user as a 2-D array.

        The LSTM requires at least 2 timesteps to produce a meaningful
        hidden state — return None if fewer than 2 actions are buffered.

        Args:
            user_id: learner identifier

        Returns:
            np.ndarray of shape (T, F) if T >= 2, else None.
        """
        buffer = self._sequences.get(user_id, [])

        if len(buffer) < 2:
            return None

        # Stack list of (F,) arrays → (T, F)
        return np.stack(buffer, axis=0)

    def clear(self, user_id: str) -> None:
        """
        Empty the buffer and last-action timestamp for a user.

        Called explicitly on session reset or automatically on gap detection.

        Args:
            user_id: learner identifier
        """
        self._sequences.pop(user_id, None)
        self._last_action.pop(user_id, None)

    def buffer_length(self, user_id: str) -> int:
        """
        Return current number of buffered actions for a user.

        Args:
            user_id: learner identifier

        Returns:
            Integer count, 0 if user has no buffer.
        """
        return len(self._sequences.get(user_id, []))