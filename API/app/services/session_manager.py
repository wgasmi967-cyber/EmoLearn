"""
app/services/session_manager.py
──────────────────────────────────────────────────────────
Session Manager — handles session lifecycle and knowledge state persistence.

RESPONSIBILITIES:
  - Initialize user sessions
  - Update session difficulty based on RL decisions
  - Finalize sessions and trigger gamification updates
  - Clean up session data

INTEGRATES WITH:
  - KnowledgeStateService: session KS management (Redis)
  - GamificationService: player state persistence (Firestore)
  - RL components: difficulty updates

SESSION LIFECYCLE:
  1. initialize_session() → create fresh KS
  2. update_session_difficulty() → RL adaptations
  3. finalize_session() → gamification + cleanup
──────────────────────────────────────────────────────────
"""

from typing import Dict, Any, Optional
from datetime import datetime, timezone

from app.schemas.Knowledge_state import SessionKnowledgeState
from app.services.knowledge_state_service import get_knowledge_state_service, KnowledgeStateService
from app.services.gamification_service import get_gamification_service
from app.utils.logger import logger


class SessionManager:
    """
    Manages user learning sessions, coordinating between session KS
    and global Firestore persistence.
    """

    def __init__(self):
        logger.info("SessionManager initialized")

    async def initialize_session(
        self,
        user_id: str,
        session_id: str,
        initial_course_id: Optional[str] = None,
    ) -> Dict[str, Any]:
        """
        Initialize a new learning session for a user.

        Args:
            user_id: User identifier
            session_id: Unique session identifier
            initial_course_id: Starting course (optional)

        Returns:
            Session initialization status
        """
        logger.info(f"Initializing session for user={user_id}, session={session_id}")

        # Get KS service
        ks_service = await get_knowledge_state_service()

        # Create fresh knowledge state
        ks_state = await ks_service.initialize_session(user_id, session_id)

        # Set initial course if provided
        if initial_course_id:
            ks_state.current_course_id = initial_course_id
            await ks_service._save(ks_state)

        logger.info(f"Session initialized | user={user_id} | course={initial_course_id}")
        return {
            "status": "initialized",
            "session_id": session_id,
            "initial_difficulty": ks_state.current_difficulty,
        }

    async def update_session_difficulty(self, user_id: str, new_difficulty: str):
        """
        Update the session's current difficulty level (called by RL).

        Args:
            user_id: User identifier
            new_difficulty: New difficulty level ("easy", "medium", "hard")
        """
        logger.debug(f"Updating difficulty for user={user_id} to {new_difficulty}")

        ks_service = await get_knowledge_state_service()
        await ks_service.update_difficulty(user_id, new_difficulty)

    async def finalize_session(self, user_id: str, final_action_bundle: Dict[str, Any]) -> Optional[Dict[str, Any]]:
        """
        Finalize a learning session.

        Pipeline:
        1. Get final session KS from Redis
        2. Extract gamification data from SKS
        3. Update PlayerState in Firestore (XP, badges)
        4. Return gamification results
        5. Clean up session data from Redis

        Args:
            user_id: User identifier
            final_action_bundle: Final RL decision bundle

        Returns:
            Dict with xp_earned, xp_total, level, level_up, new_badges, or None if error
        """
        logger.info(f"Finalizing session for user={user_id}")

        session_duration = 0
        session_ks = None
        course_id = None
        gamification_result = None

        try:
            ks_service = await get_knowledge_state_service()
            session_ks = await ks_service.get(user_id)

            if session_ks is None:
                logger.warning(f"No session KS found for user={user_id} during finalization")
                return None

            course_id = session_ks.current_course_id

            # Calculate session duration from timestamp
            start_ts = session_ks.session_start_timestamp
            if start_ts:
                try:
                    start_time = datetime.fromisoformat(start_ts.replace('Z', '+00:00'))
                    end_time = datetime.now(timezone.utc)
                    session_duration = int((end_time - start_time).total_seconds() / 60)
                except Exception:
                    session_duration = 0
            else:
                session_duration = 0

            # Update gamification with SKS data
            try:
                gam_service = await get_gamification_service()
                gamification_result = await gam_service.on_session_completed(
                    user_id=user_id,
                    session_ks=session_ks,
                    duration_minutes=session_duration,
                    course_id=course_id,
                )
                logger.debug(f"Gamification updated for session completion: user={user_id}")
            except Exception as gam_err:
                logger.warning(f"Gamification update failed (non-critical): {gam_err}")

            # Clean up session data from Redis
            await ks_service.clear(user_id)

            try:
                gam_service = await get_gamification_service()
                gamification_result = await gam_service.on_session_completed(
                    user_id=user_id,
                    session_ks=session_ks,
                    duration_minutes=session_duration,
                    course_id=course_id,
                )
                logger.debug(f"Gamification updated for session completion: user={user_id}")
            except Exception as gam_err:
                logger.warning(f"Gamification update failed (non-critical): {gam_err}")

            # Clean up session data from Redis
            await ks_service.clear(user_id)

            logger.info(f"Session finalized for user={user_id}")

            # Return gamification results
            if gamification_result:
                return {
                    "xp_earned": gamification_result.xp_earned,
                    "xp_total": gamification_result.xp_total,
                    "level": gamification_result.level,
                    "level_up": gamification_result.level_up,
                    "new_badges": gamification_result.new_badges,
                }
            return None

        except Exception as e:
            logger.error(f"Session finalization failed for user={user_id}: {e}")
            return None

    async def get_session_status(self, user_id: str) -> Optional[Dict[str, Any]]:
        """
        Get current session status for a user.

        Returns:
            Session status dict or None if no active session
        """
        ks_service = await get_knowledge_state_service()
        session_ks = await ks_service.get(user_id)

        if session_ks is None:
            return None

        return {
            "session_id": session_ks.session_id,
            "current_course_id": session_ks.current_course_id,
            "current_quiz_id": session_ks.current_quiz_id,
            "current_difficulty": session_ks.current_difficulty,
            "questions_completed": session_ks.questions_completed,
            "mastery_estimate": session_ks.mastery_estimate,
            "recent_accuracy": session_ks.recent_accuracy,
        }

    async def log_rl_decision(
        self,
        user_id: str,
        session_id: str,
        action_bundle: Dict[str, Any],
    ) -> None:
        """
        Log an RL policy decision for debugging only.

        RL decisions are not persisted to Firestore anymore.

        Args:
            user_id: User identifier
            session_id: Session identifier
            action_bundle: The RL decision bundle from RuleBasedPolicy
        """
        try:
            logger.debug(
                f"RL decision observed | user={user_id} | session={session_id} | "
                f"difficulty={action_bundle.get('difficulty')} | question_type={action_bundle.get('question_type')} | "
                f"trigger_hint={action_bundle.get('trigger_hint', False)} | "
                f"give_encouragement={action_bundle.get('give_encouragement', False)} | "
                f"end_session={action_bundle.get('end_session', False)}"
            )

        except Exception as e:
            logger.warning(f"Failed to log RL decision: {e}")
            # Don't raise — logging failure shouldn't break session

    async def record_session_metrics(
        self,
        user_id: str,
        session_id: str,
        ks: 'SessionKnowledgeState',#fix this circular import
    ) -> None:
        """
        Record session metrics snapshot for analytics.

        Called at session end to capture final state before merge.

        Args:
            user_id: User identifier
            session_id: Session identifier
            ks: Final SessionKnowledgeState
        """
        try:
            db = get_db()

            metrics = {
                "user_id": user_id,
                "session_id": session_id,
                "timestamp": firestore.SERVER_TIMESTAMP if firestore else None,
                "final_mastery": ks.mastery_estimate,
                "final_accuracy": ks.recent_accuracy,
                "final_hint_rate": ks.hint_rate_norm,
                "questions_completed": ks.questions_completed,
                "total_points_earned": ks.total_points_earned,
                "weak_skills": ks.weak_skills,
                "strong_skills": ks.strong_skills,
            }

            db.collection("session_metrics").add(metrics)
            logger.debug(f"Session metrics recorded for user={user_id}")

        except Exception as e:
            logger.warning(f"Failed to record session metrics: {e}")
            # Don't raise — metrics recording shouldn't break session
