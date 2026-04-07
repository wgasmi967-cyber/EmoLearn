"""
app/services/session_manager.py
───────────────────────────────────────────────────────────
Session Manager — handles session lifecycle and knowledge state persistence.

RESPONSIBILITIES:
  - Initialize user sessions
  - Update session difficulty based on RL decisions
  - Finalize sessions and merge KS to global Firestore
  - Clean up session data

INTEGRATES WITH:
  - KnowledgeStateService: session KS management
  - Firebase/Firestore: global KS persistence
  - RL components: difficulty updates

SESSION LIFECYCLE:
  1. initialize_session() → create fresh KS
  2. update_session_difficulty() → RL adaptations
  3. finalize_session() → merge to global + cleanup
───────────────────────────────────────────────────────────
"""

from typing import Dict, Any, Optional
import asyncio

from app.services.knowledge_state_service import get_knowledge_state_service, KnowledgeStateService
from app.services.firebase_client import get_db
from app.utils.logger import logger


# Import firebase for timestamp
try:
    from firebase_admin import firestore
except ImportError:
    firestore = None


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

    async def finalize_session(self, user_id: str, final_action_bundle: Dict[str, Any]):
        """
        Finalize a learning session and merge knowledge state to global.

        Pipeline:
        1. Get final session KS
        2. Merge to global KS in Firestore
        3. Clean up session data
        4. Log session summary

        Args:
            user_id: User identifier
            final_action_bundle: Final RL decision bundle
        """
        logger.info(f"Finalizing session for user={user_id}")

        try:
            # Get final session state
            ks_service = await get_knowledge_state_service()
            session_ks = await ks_service.get(user_id)

            if session_ks is None:
                logger.warning(f"No session KS found for user={user_id} during finalization")
                return

            # Merge to global knowledge state
            await self._merge_to_global_ks(user_id, session_ks)

            # Log session summary
            await self._log_session_summary(user_id, session_ks, final_action_bundle)

            # Clean up session data
            await ks_service.clear(user_id)

            logger.info(f"Session finalized for user={user_id}")

        except Exception as e:
            logger.error(f"Session finalization failed for user={user_id}: {e}")
            # Don't re-raise — session cleanup shouldn't break user experience

    async def _merge_to_global_ks(self, user_id: str, session_ks):
        """
        Merge session knowledge state to global Firestore knowledge state.

        Merging strategy:
        - Skills: weighted average of session and global
        - Points: additive
        - Courses/Quizzes: union of sets
        - Mastery: blend with existing global mastery
        """
        try:
            db = get_db()

            # Get existing global KS
            global_ks_ref = db.collection("global_knowledge_states").document(user_id)
            global_ks_doc = global_ks_ref.get()

            if global_ks_doc.exists:
                global_data = global_ks_doc.to_dict()
                # Merge logic would go here — for now, just update with session data
                # TODO: Implement proper merging algorithm
                logger.debug(f"Merging KS for existing user {user_id}")
            else:
                logger.debug(f"Creating global KS for new user {user_id}")

            # Update/create global KS with session data
            global_update = {
                "user_id": user_id,
                "last_session_date": firestore.SERVER_TIMESTAMP,

                # Core metrics (merge appropriately)
                "mastery_estimate": session_ks.mastery_estimate,
                "total_questions_answered": session_ks.questions_completed,

                # Skill tracking
                "skill_correct": session_ks.skill_correct,
                "skill_attempts": session_ks.skill_attempts,
                "skill_accuracy": session_ks.skill_accuracy,
                "weak_skills": session_ks.weak_skills,
                "strong_skills": session_ks.strong_skills,

                # Points (additive)
                "total_points_earned": session_ks.total_points_earned,
                "total_points_possible": session_ks.total_points_possible,

                # Session history
                "courses_studied": session_ks.courses_studied,
                "quizzes_completed": session_ks.quizzes_completed,
            }

            global_ks_ref.set(global_update, merge=True)

        except Exception as e:
            logger.error(f"Failed to merge global KS for user={user_id}: {e}")

    async def _log_session_summary(self, user_id: str, session_ks, action_bundle: Dict[str, Any]):
        """Log session summary to Firestore for analytics."""
        try:
            db = get_db()

            summary = {
                "user_id": user_id,
                "session_id": session_ks.session_id,
                "timestamp": firestore.SERVER_TIMESTAMP,
                "questions_completed": session_ks.questions_completed,
                "final_mastery": session_ks.mastery_estimate,
                "final_accuracy": session_ks.recent_accuracy,
                "points_earned": session_ks.total_points_earned,
                "courses_studied": session_ks.courses_studied,
                "quizzes_completed": session_ks.quizzes_completed,
                "weak_skills": session_ks.weak_skills,
                "strong_skills": session_ks.strong_skills,
                "final_difficulty": session_ks.current_difficulty,
                "session_ended_by": action_bundle.get("_emergency_reason", "normal_completion"),
            }

            db.collection("session_summaries").add(summary)

        except Exception as e:
            logger.error(f"Failed to log session summary for user={user_id}: {e}")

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
        Log an RL policy decision to Firestore for analytics and debugging.

        Stores the full decision bundle including zone, modifiers, and FER usage.

        Args:
            user_id: User identifier
            session_id: Session identifier
            action_bundle: The RL decision bundle from RuleBasedPolicy
        """
        try:
            db = get_db()

            decision_log = {
                "user_id": user_id,
                "session_id": session_id,
                "timestamp": firestore.SERVER_TIMESTAMP if firestore else None,
                "difficulty": action_bundle.get("difficulty"),
                "question_type": action_bundle.get("question_type"),
                "trigger_hint": action_bundle.get("trigger_hint", False),
                "give_encouragement": action_bundle.get("give_encouragement", False),
                "end_session": action_bundle.get("end_session", False),
                "with_explanation": action_bundle.get("with_explanation", False),
                "camera_used": action_bundle.get("camera_used", False),
                "emergency_triggered": action_bundle.get("_emergency_triggered", False),
                "emergency_reason": action_bundle.get("_emergency_reason", ""),
            }

            db.collection("rl_decisions").add(decision_log)
            logger.debug(f"RL decision logged for user={user_id}, session={session_id}")

        except Exception as e:
            logger.warning(f"Failed to log RL decision: {e}")
            # Don't raise — logging failure shouldn't break session

    async def record_session_metrics(
        self,
        user_id: str,
        session_id: str,
        ks: 'SessionKnowledgeState',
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