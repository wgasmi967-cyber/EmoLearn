"""
Knowledge State Service
=======================
Manages SessionKnowledgeState for each user using Redis as the backend.

Features:
- initialize_session: Create fresh knowledge state for a user
- update_from_action: Process a completed action (question answered)
- update_difficulty: RL engine updates difficulty level
- get: Retrieve current knowledge state
- clear: Delete knowledge state from Redis

Pipeline for update_from_action:
  1. increment questions_completed
  2. update rolling window (keep last 5)
  3. recompute rolling averages
  4. EMA mastery: 0.3 * correct + 0.7 * prev
  5. update skill accuracy
  6. classify weak/strong skills (min 3 attempts)
  7. compute points (hard=10, medium=7, easy=4, -1 per hint, min 0)
  8. update courses_studied and quizzes_completed
  9. recompute rl_vector
  10. save to Redis

TTL: 2 hours (7200 seconds) per session
"""

from typing import Optional
from datetime import datetime, timezone

from app.schemas.Knowledge_state import SessionKnowledgeState
from app.services.redis_client import RedisClient, get_redis, TTL_SESSION
from app.utils.logger import logger


# Redis key prefix for knowledge states
KS_KEY_PREFIX = "ks:"


class KnowledgeStateService:
    """
    Singleton service for managing session knowledge states.
    Uses Redis for persistence with 2-hour TTL.
    """

    _instance: Optional["KnowledgeStateService"] = None
    _redis_client: Optional[RedisClient] = None

    def __new__(cls) -> "KnowledgeStateService":
        if cls._instance is None:
            cls._instance = super().__new__(cls)
        return cls._instance

    async def _get_redis(self) -> RedisClient:
        """Lazy initialization of Redis client."""
        if self._redis_client is None:
            self._redis_client = await get_redis()
        return self._redis_client

    # ─────────────────────────────────────────────────────────────────────────
    # Key helpers
    # ─────────────────────────────────────────────────────────────────────────

    @staticmethod
    def _key(user_id: str) -> str:
        """Redis key for a user's knowledge state."""
        return f"{KS_KEY_PREFIX}{user_id}"

    # ─────────────────────────────────────────────────────────────────────────
    # Core operations
    # ─────────────────────────────────────────────────────────────────────────

    async def initialize_session(
        self,
        user_id: str,
        session_id: str,
    ) -> SessionKnowledgeState:
        """
        Create a fresh knowledge state for a new session.
        Overwrites any existing state for this user.
        
        Args:
            user_id: User identifier
            session_id: Session identifier
        
        Returns:
            New SessionKnowledgeState instance
        """
        state = SessionKnowledgeState(
            user_id=user_id,
            session_id=session_id,
            session_start_timestamp=datetime.now(timezone.utc).isoformat(),
            current_course_id=None,
            current_quiz_id=None,
            current_difficulty="medium",
            questions_completed=0,
            mastery_estimate=0.5,
            recent_accuracy=0.5,
            hint_rate_norm=0.0,
            recent_correct=[],
            recent_hints=[],
            recent_attempts=[],
            recent_attempt_rate=1.0,
            skill_correct={},
            skill_attempts={},
            skill_accuracy={},
            weak_skills=[],
            strong_skills=[],
            total_points_earned=0.0,
            total_points_possible=0.0,
            courses_studied=[],
            quizzes_completed=[],
            session_correct_count=0,
            session_first_try_correct=0,
            session_consecutive_correct=0,
            session_wrong_then_correct=0,
            last_answer_was_wrong=False,
        )

        await self._save(state)
        logger.info(f"Initialized knowledge state for user={user_id}, session={session_id}")
        return state

    async def get(self, user_id: str) -> Optional[SessionKnowledgeState]:
        """
        Retrieve the knowledge state for a user.
        
        Args:
            user_id: User identifier
        
        Returns:
            SessionKnowledgeState if found, None otherwise
        """
        redis_client = await self._get_redis()
        try:
            data = await redis_client.get_json(self._key(user_id))
            if data:
                state = SessionKnowledgeState.from_redis_dict(data)
                logger.debug(f"Retrieved knowledge state for user={user_id}")
                return state
        except Exception as e:
            logger.warning(f"Failed to get knowledge state for user={user_id}: {e}")
        
        return None

    async def clear(self, user_id: str) -> bool:
        """
        Delete the knowledge state for a user.
        
        Args:
            user_id: User identifier
        
        Returns:
            True if deletion succeeded
        """
        redis_client = await self._get_redis()
        try:
            await redis_client.delete(self._key(user_id))
            logger.info(f"Cleared knowledge state for user={user_id}")
            return True
        except Exception as e:
            logger.warning(f"Failed to clear knowledge state for user={user_id}: {e}")
            return False

    # ─────────────────────────────────────────────────────────────────────────
    # Update operations
    # ─────────────────────────────────────────────────────────────────────────

    async def update_from_action(
        self,
        user_id: str,
        skill: str,
        correct: bool,
        hint_count: int,
        attempt_count: int,
        difficulty: str,
        course_id: Optional[str],
        quiz_id: Optional[str],
    ) -> Optional[SessionKnowledgeState]:
        """
        Process a completed action (question answered).
        
        Pipeline:
          1. increment questions_completed
          2. update rolling window (keep last 5)
          3. recompute rolling averages
          4. EMA mastery: 0.3 * correct + 0.7 * prev
          5. update skill accuracy
          6. classify weak/strong skills (min 3 attempts)
          7. compute points (hard=10, medium=7, easy=4, -1 per hint, min 0)
          8. update courses_studied and quizzes_completed
          9. recompute rl_vector
          10. save to Redis
        
        Args:
            user_id: User identifier
            skill: Skill/topic category
            correct: Whether the answer was correct
            hint_count: Number of hints used
            attempt_count: Number of attempts made
            difficulty: Question difficulty (hard|medium|easy)
            course_id: Course/document ID (optional)
            quiz_id: Quiz ID (optional)
        
        Returns:
            Updated SessionKnowledgeState or None if user not found
        """
        # Get or create state
        state = await self.get(user_id)
        if state is None:
            logger.warning(f"No knowledge state for user={user_id}, creating new session")
            state = SessionKnowledgeState(
                user_id=user_id,
                session_id="unknown",
            )

        correct_float = 1.0 if correct else 0.0
        hint_float = float(hint_count)
        attempt_float = float(attempt_count)

        # ── Step 1: increment questions_completed ────────────────────────────
        state.questions_completed += 1

        # ── Step 2: update rolling window (keep last 5) ────────────────────
        state.add_to_rolling_window(correct_float, hint_float, attempt_float)

        # ── Step 3: recompute rolling averages ──────────────────────────────
        state.compute_rolling_averages()

        # ── Step 4: EMA mastery update ──────────────────────────────────────
        state.update_mastery_ema(correct_float)

        # ── Step 5: update skill accuracy ──────────────────────────────────
        state.update_skill_stats(skill, correct)

        # ── Step 6: classify weak/strong skills (already done in step 5) ───

        # ── Step 7: compute points ──────────────────────────────────────────
        state.compute_points(difficulty, hint_count, correct)

        # ── Step 8: update courses_studied and quizzes_completed ────────────
        if course_id and course_id not in state.courses_studied:
            state.courses_studied.append(course_id)
        if quiz_id and quiz_id not in state.quizzes_completed:
            state.quizzes_completed.append(quiz_id)

        # ── Step 9: gamification tracking ─────────────────────────────────────
        # Track correct answers
        if correct:
            state.session_correct_count += 1
            state.session_consecutive_correct += 1
            # First try = no hints, no previous wrong attempts
            if hint_count == 0 and attempt_count <= 1:
                state.session_first_try_correct += 1
            # Check for comeback (wrong then correct)
            if state.last_answer_was_wrong:
                state.session_wrong_then_correct += 1
            state.last_answer_was_wrong = False
        else:
            state.session_consecutive_correct = 0
            state.last_answer_was_wrong = True

        # Track wrong then correct (comeback) - handled in next correct answer
        # This is tracked at session end by checking if wrong was followed by correct

        # ── Step 10: rl_vector is computed, not stored ──────────────────────

        # ── Step 10: save to Redis ──────────────────────────────────────────
        await self._save(state)

        logger.debug(
            f"Updated KS for user={user_id}: "
            f"completed={state.questions_completed}, "
            f"mastery={state.mastery_estimate:.3f}, "
            f"accuracy={state.recent_accuracy:.3f}, "
            f"rl_vector={state.rl_vector}"
        )

        return state

    async def update_difficulty(
        self,
        user_id: str,
        difficulty: str,
    ) -> Optional[SessionKnowledgeState]:
        """
        Update the current difficulty level (called by RL engine).
        
        Args:
            user_id: User identifier
            difficulty: New difficulty (hard|medium|easy)
        
        Returns:
            Updated SessionKnowledgeState or None if user not found
        """
        state = await self.get(user_id)
        if state is None:
            logger.warning(f"No knowledge state for user={user_id}")
            return None

        state.current_difficulty = difficulty
        await self._save(state)
        
        logger.info(f"Updated difficulty for user={user_id} to {difficulty}")
        return state

    # ─────────────────────────────────────────────────────────────────────────
    # Internal helpers
    # ─────────────────────────────────────────────────────────────────────────

    async def _save(self, state: SessionKnowledgeState) -> bool:
        """Save knowledge state to Redis with TTL."""
        redis_client = await self._get_redis()
        try:
            await redis_client.set_json(
                self._key(state.user_id),
                state.to_redis_dict(),
                ttl=TTL_SESSION,
            )
            return True
        except Exception as e:
            logger.warning(f"Failed to save knowledge state: {e}")
            return False


# Module-level convenience
_service: Optional[KnowledgeStateService] = None


async def get_knowledge_state_service() -> KnowledgeStateService:
    """Get or create the KnowledgeStateService singleton."""
    global _service
    if _service is None:
        _service = KnowledgeStateService()
    return _service
