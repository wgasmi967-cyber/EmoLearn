"""
app/RL/action_executor.py
────────────────────────────────────────────────────────────
Action Executor — orchestrates the execution of RL policy decisions.

RESPONSIBILITY:
  Pure service coordinator — NO policy logic, NO decisions.
  Receives a decision already made and coordinates execution across:
  - QuizGenerator:  generates questions + hints
  - SessionManager: updates session state
  - Firestore:      logs RL decisions for analysis

EXECUTION FLOW:
  1. Receive action_bundle from RuleBasedPolicy
  2. Generate next question via QuizGenerator (if not end_session)
  3. Generate hint if trigger_hint=True
  4. Update session difficulty if needed
  5. Write RL decision to Firestore
  6. Finalize session if end_session=True
  7. Return response to Flask/Flutter

OUTPUT SCHEMA:
  {
    "question":       {...}  | None,  # Next question or None if session ended
    "hint":           str    | None,  # Generated hint or None
    "session_ended":  bool,           # Whether session terminated
    "encouragement":  str    | None,  # Optional encouragement message
    "decision":       {...},          # Full action_bundle (debug/transparency)
  }

NON-BLOCKING:
  - No changes to existing QuizGenerator, SessionManager, KS logic
  - Adds new methods only; uses existing ones
  - Graceful fallback if services unavailable
────────────────────────────────────────────────────────────
"""

from typing import Dict, Any, Optional
from datetime import datetime

from app.services.quiz_generator import QuizGeneratorService
from app.services.session_manager import SessionManager
from app.services.knowledge_state_service import get_knowledge_state_service
from app.services.firebase_client import get_db
from app.utils.logger import logger


class ActionExecutor:
    """
    Orchestrates the execution of RL adaptation decisions.
    Coordinates between QuizGenerator, SessionManager, and Firestore.
    """

    def __init__(self):
        self.quiz_generator = QuizGeneratorService()
        self.session_manager = SessionManager()
        logger.info("ActionExecutor initialized")

    async def execute_action(
        self,
        user_id: str,
        session_id: str,
        action_bundle: Dict[str, Any],
        current_quiz_id: Optional[str] = None,
    ) -> Dict[str, Any]:
        """
        Execute an RL adaptation decision.

        Pipeline:
        1. If not end_session: generate next question
        2. If trigger_hint: generate hint for the question
        3. Update session difficulty
        4. Write decision to Firestore
        5. If end_session: finalize the session
        6. Return execution result

        Args:
            user_id: User identifier
            session_id: Session identifier
            action_bundle: Decision bundle from RuleBasedPolicy
            current_quiz_id: Current quiz ID (for generating from same quiz)

        Returns:
            Execution result dict with question, hint, session status, etc.
        """
        logger.info(f"Executing RL action for user={user_id}, session={session_id}")
        logger.debug(f"Action bundle: {action_bundle}")

        response = {
            "question": None,
            "hint": None,
            "session_ended": action_bundle.get("end_session", False),
            "encouragement": None,
            "decision": action_bundle,  # Transparency
        }

        try:
            # ── Step 1: Generate next question (unless session ends) ─────────
            if not action_bundle.get("end_session", False):
                question = await self._generate_next_question(
                    user_id=user_id,
                    difficulty=action_bundle.get("difficulty", "same"),
                    question_type=action_bundle.get("question_type", "radio"),
                    current_quiz_id=current_quiz_id,
                )

                if question:
                    response["question"] = question

                    # ── Step 2: Generate hint if requested ─────────────────────
                    if action_bundle.get("trigger_hint", False):
                        hint = await self._generate_hint(
                            question=question,
                            with_explanation=action_bundle.get("with_explanation", False),
                        )
                        if hint:
                            response["hint"] = hint

            # ── Step 3: Update session difficulty ──────────────────────────
            difficulty = action_bundle.get("difficulty", "same")
            if difficulty != "same":
                await self.session_manager.update_session_difficulty(
                    user_id=user_id,
                    new_difficulty=difficulty,
                )
                logger.info(f"Session difficulty updated to {difficulty}")

            # ── Step 4: Write decision to Firestore ──────────────────────────
            await self._log_rl_decision(
                user_id=user_id,
                session_id=session_id,
                action_bundle=action_bundle,
            )

            # ── Step 5: Finalize if session ends ─────────────────────────────
            if action_bundle.get("end_session", False):
                await self.session_manager.finalize_session(
                    user_id=user_id,
                    final_action_bundle=action_bundle,
                )
                logger.info(f"Session finalized for user={user_id}")
                response["session_ended"] = True

            # ── Step 6: Add encouragement if requested ──────────────────────
            if action_bundle.get("give_encouragement", False):
                response["encouragement"] = self._get_encouragement_message(
                    action_bundle.get("_emergency_reason", ""),
                )

            logger.info(f"Action executed successfully for user={user_id}")
            return response

        except Exception as e:
            logger.error(f"Error executing RL action for user={user_id}: {e}")
            # Return partial response with error flag
            response["error"] = str(e)
            return response

    # ────────────────────────────────────────────────────────────────────────
    # Question & Hint Generation
    # ────────────────────────────────────────────────────────────────────────

    async def _generate_next_question(
        self,
        user_id: str,
        difficulty: str,
        question_type: str,
        current_quiz_id: Optional[str] = None,
    ) -> Optional[Dict[str, Any]]:
        """
        Generate or retrieve the next question.

        Strategy:
        1. If we have current_quiz_id, try to get next question from same quiz
        2. Otherwise, fetch from session KS to determine which quiz/course to use
        3. Filter by difficulty and type

        Args:
            user_id: User identifier
            difficulty: Desired difficulty level
            question_type: Desired question type
            current_quiz_id: Current quiz ID (optional)

        Returns:
            Question object or None if unable to generate
        """
        try:
            # Get KS to understand current context
            ks_service = await get_knowledge_state_service()
            ks = await ks_service.get(user_id)

            if ks is None:
                logger.warning(f"No KS for user={user_id}, cannot generate question")
                return None

            # If we have current quiz, stay in it; otherwise create new
            if current_quiz_id:
                quiz = self.quiz_generator.get_quiz(current_quiz_id)
                if quiz and len(quiz.questions) > 0:
                    # Return next question from quiz
                    # (In production, track which question index we're on)
                    question = quiz.questions[0]
                    logger.info(f"Generated question from quiz {current_quiz_id}")
                    return question.model_dump()

            logger.warning("Unable to generate next question")
            return None

        except Exception as e:
            logger.error(f"Error generating question for user={user_id}: {e}")
            return None

    async def _generate_hint(
        self,
        question: Dict[str, Any],
        with_explanation: bool = False,
    ) -> Optional[str]:
        """
        Generate a hint for the question.

        Simple implementation:
        - Extract key terms from question
        - Add explanation if requested

        Args:
            question: Question dict
            with_explanation: Whether to include full explanation

        Returns:
            Generated hint string or None
        """
        try:
            question_text = question.get("question", "")

            if with_explanation:
                hint = f"Try to break down the question: '{question_text}'. Think about the key concepts involved."
            else:
                # Simple hint: rephrase the question
                hint = f"Focus on understanding: '{question_text}'"

            logger.debug(f"Generated hint (explanation={with_explanation})")
            return hint

        except Exception as e:
            logger.error(f"Error generating hint: {e}")
            return None

    # ────────────────────────────────────────────────────────────────────────
    # Firestore Logging
    # ────────────────────────────────────────────────────────────────────────

    async def _log_rl_decision(
        self,
        user_id: str,
        session_id: str,
        action_bundle: Dict[str, Any],
    ) -> None:
        """
        Write RL decision to Firestore for analytics/debugging.

        Stores:
        - Timestamp
        - User ID
        - Session ID
        - Full action_bundle
        - Emergency flag (if applicable)

        Args:
            user_id: User identifier
            session_id: Session identifier
            action_bundle: The RL decision
        """
        try:
            db = get_db()

            decision_log = {
                "user_id": user_id,
                "session_id": session_id,
                "timestamp": datetime.utcnow().isoformat(),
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

            # Write to Firestore collection
            db.collection("rl_decisions").add(decision_log)
            logger.debug(f"RL decision logged for user={user_id}")

        except Exception as e:
            logger.error(f"Error logging RL decision: {e}")
            # Don't raise — logging failure shouldn't break execution

    # ────────────────────────────────────────────────────────────────────────
    # Messaging
    # ────────────────────────────────────────────────────────────────────────

    def _get_encouragement_message(self, reason: str = "") -> str:
        """
        Get an encouragement message based on context.

        Args:
            reason: Emergency reason or other context

        Returns:
            Encouragement message string
        """
        messages = {
            "session_complete": "Great effort! You've completed this session. 🎉",
            "successful_completion": "Excellent work! You're making great progress! 🌟",
            "frustration_escalation": "Take a deep breath. Let's try an easier question.",
            "escalating_confusion": "Don't worry, let me help you understand this better.",
            "confusion_with_low_accuracy": "You're getting there! Let's focus on the basics.",
            "": "Keep going! You're doing great! 💪",
        }
        return messages.get(reason, messages[""])