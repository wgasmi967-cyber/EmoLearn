"""
app/RL/action_executor.py
────────────────────────────────────────────────────────────
Action Executor — orchestrates the execution of RL policy decisions.

RESPONSIBILITY:
  Pure service coordinator — NO policy logic, NO decisions.
  Receives a decision already made and coordinates execution across:
  - QuizGenerator:  generates questions + hints
  - SessionManager: updates session state

EXECUTION FLOW:
  1. Receive action_bundle from RuleBasedPolicy
  2. Generate next question via QuizGenerator (if not end_session)
  3. Generate hint if trigger_hint=True
  4. Update session difficulty if needed
  5. Finalize session if end_session=True
  6. Return response to Flask/Flutter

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

import json
from typing import Dict, Any, Optional

from app.services.quiz_generator import QuizGeneratorService
from app.services.session_manager import SessionManager
from app.services.knowledge_state_service import get_knowledge_state_service
from app.services.question_registry import get_question_registry
from app.services.redis_client import get_redis, TTL_QUIZ_REGISTRY
from app.services.generation_memory import get_generation_memory
from app.utils.logger import logger

PACK_MESSAGES: dict[str, dict[str, str]] = {
    "classic_coach": {
        "session_complete": "Great effort! You completed this session.",
        "successful_completion": "Excellent work! You are making real progress.",
        "frustration_escalation": "Take a breath. Let us slow it down and try again.",
        "escalating_confusion": "No problem. We can break this into smaller steps.",
        "confusion_with_low_accuracy": "You are getting there. Let us rebuild the basics.",
        "default": "Keep going. You are doing well.",
    },
    "focus_pulse": {
        "session_complete": "Session complete. Your focus stayed steady.",
        "successful_completion": "Nice work. Stay locked in for the next one.",
        "frustration_escalation": "Reset your attention. One step at a time.",
        "escalating_confusion": "Pause and isolate the key detail first.",
        "confusion_with_low_accuracy": "Slow down and read for structure before answering.",
        "default": "Stay focused. Progress is building.",
    },
    "streak_sparks": {
        "session_complete": "Session complete. That streak energy is real.",
        "successful_completion": "Strong answer. Keep the momentum burning.",
        "frustration_escalation": "Shake it off. The next one can restart the streak.",
        "escalating_confusion": "A tricky one does not stop momentum. Re-center and go again.",
        "confusion_with_low_accuracy": "Small recovery now, big streak later.",
        "default": "Momentum is on your side. Keep moving.",
    },
    "calm_reset": {
        "session_complete": "Session complete. Calm work adds up.",
        "successful_completion": "Well done. Quiet consistency wins.",
        "frustration_escalation": "Ease the pressure. A simpler step is enough.",
        "escalating_confusion": "Let us simplify the question and reduce the noise.",
        "confusion_with_low_accuracy": "A calm reset can make the pattern clearer.",
        "default": "Steady effort matters more than speed.",
    },
    "neon_vibe": {
        "session_complete": "Session complete. Bright finish.",
        "successful_completion": "Clean win. Keep the energy high.",
        "frustration_escalation": "Quick reset. Then hit the next move.",
        "escalating_confusion": "Highlight the clue and go straight for it.",
        "confusion_with_low_accuracy": "Trim the noise and trust the next step.",
        "default": "Good pace. Keep the signal strong.",
    },
    "zen_master": {
        "session_complete": "Session complete. Balanced effort pays off.",
        "successful_completion": "Good work. Stay centered and continue.",
        "frustration_escalation": "Release the tension and try the gentler path.",
        "escalating_confusion": "Return to the simplest interpretation first.",
        "confusion_with_low_accuracy": "Patience now will sharpen the next answer.",
        "default": "Calm repetition builds mastery.",
    },
    "galactic_hero": {
        "session_complete": "Mission complete. Strong finish.",
        "successful_completion": "Direct hit. You are cruising.",
        "frustration_escalation": "Turbulence happens. Stabilize and re-engage.",
        "escalating_confusion": "Scan for the main signal before the next move.",
        "confusion_with_low_accuracy": "Course-correct now and keep flying forward.",
        "default": "Forward progress confirmed.",
    },
}


class ActionExecutor:
    """
    Orchestrates the execution of RL adaptation decisions.
    Coordinates between QuizGenerator, SessionManager, and Firestore.
    """

    def __init__(
        self,
        quiz_generator: Optional[QuizGeneratorService] = None,
        session_manager: Optional[SessionManager] = None,
    ):
        if quiz_generator is None:
            from app.main import get_vector_store_manager

            quiz_generator = QuizGeneratorService(
                vector_store_manager=get_vector_store_manager(),
            )

        self.quiz_generator = quiz_generator
        self.session_manager = session_manager or SessionManager()
        logger.info("ActionExecutor initialized")

    @staticmethod
    def resolve_difficulty(action_difficulty: str, current_difficulty: str) -> str:
        """
        Resolve relative RL difficulty directives to absolute quiz difficulty.
        """
        ladder = ["easy", "medium", "hard"]
        if action_difficulty in ladder:
            return action_difficulty
        if action_difficulty == "same":
            return current_difficulty
        idx = ladder.index(current_difficulty) if current_difficulty in ladder else 1
        if action_difficulty == "easier":
            return ladder[max(0, idx - 1)]
        if action_difficulty == "harder":
            return ladder[min(2, idx + 1)]
        return current_difficulty

    async def execute_action(
        self,
        user_id: str,
        session_id: str,
        action_bundle: Dict[str, Any],
        document_id: str,
        quiz_id: str,
        question_id: Optional[str] = None,
        pack_id: Optional[str] = None,
    ) -> Dict[str, Any]:
        """
        Execute an RL adaptation decision.

        Pipeline:
        1. If not end_session: generate next question on-demand
        2. Use pre-generated hint from the question object
        3. Update session difficulty
        4. Write decision to Firestore
        5. If end_session: finalize the session
        6. Return execution result

        Args:
            user_id: User identifier
            session_id: Session identifier
            action_bundle: Decision bundle from RuleBasedPolicy
            document_id: Course document ID (for generating questions from right course)
            quiz_id: Quiz session ID (for question registration and tracking)

        Returns:
            Execution result dict with question, hint, session status, etc.
        """
        logger.info(
            f"EXECUTE_ACTION_START | user_id={user_id} | session_id={session_id} | "
            f"difficulty={action_bundle.get('difficulty')} | question_type={action_bundle.get('question_type')} | "
            f"trigger_hint={action_bundle.get('trigger_hint')} | end_session={action_bundle.get('end_session')}"
        )
        logger.debug(f"EXECUTE_ACTION_BUNDLE | user_id={user_id} | bundle={action_bundle}")

        response = {
            "question": None,
            "hint": None,
            "session_ended": False,
            "encouragement": None,
            "decision": action_bundle,  # Transparency
        }

        try:
            # ── Step 1: Generate next question (unless session ends) ─────────
            current_question_meta = None
            if question_id:
                registry = await get_question_registry()
                current_question_meta = await registry.get(question_id)
                if current_question_meta:
                    logger.debug(
                        f"CURRENT_QUESTION_META | question_id={question_id} | quiz_id={current_question_meta.quiz_id} | "
                        f"course_id={current_question_meta.course_id} | skill={current_question_meta.skill} | "
                        f"difficulty={current_question_meta.difficulty} | is_last_question={current_question_meta.is_last_question}"
                    )
                else:
                    logger.warning(f"CURRENT_QUESTION_META_MISSING | question_id={question_id}")

            ks_service = await get_knowledge_state_service()
            current_ks = await ks_service.get(user_id)
            resolved_quiz_id = (
                quiz_id
                or (current_question_meta.quiz_id if current_question_meta and current_question_meta.quiz_id else "")
                or (current_ks.current_quiz_id if current_ks and current_ks.current_quiz_id else "")
                or (current_ks.current_course_id if current_ks and current_ks.current_course_id else "")
                or session_id
                or document_id
            )
            if resolved_quiz_id != quiz_id:
                logger.debug(
                    f"QUIZ_ID_RESOLVED | user_id={user_id} | input_quiz_id={quiz_id} | "
                    f"resolved_quiz_id={resolved_quiz_id}"
                )
            next_question_order = (current_ks.questions_completed if current_ks else 0) + 1
            logger.info(
                f"NEXT_QUESTION_ORDER | user_id={user_id} | current_completed={current_ks.questions_completed if current_ks else 0} | "
                f"next_question_order={next_question_order}"
            )
            current_difficulty = current_ks.current_difficulty if current_ks else "medium"
            requested_difficulty = action_bundle.get("difficulty", "same")
            resolved_difficulty = self.resolve_difficulty(requested_difficulty, current_difficulty)
            logger.debug(
                f"ACTION_DIFFICULTY_RESOLVED | user_id={user_id} | requested={requested_difficulty} | "
                f"current={current_difficulty} | resolved={resolved_difficulty}"
            )

            if not (current_question_meta and current_question_meta.is_last_question):
                # Get or create generation memory for session diversity
                gen_mem = await get_generation_memory(
                    await get_redis(),
                    session_id,
                )
                # Wire session_id to quiz_generator for memory integration
                self.quiz_generator.session_id = session_id

                question = await self._generate_next_question(
                    user_id=user_id,
                    difficulty=resolved_difficulty,
                    question_type=action_bundle.get("question_type", "radio"),
                    document_id=document_id,
                    quiz_id=resolved_quiz_id,
                    question_order=next_question_order,
                    is_last_question=action_bundle.get("end_session", False),
                    fallback_difficulty=current_ks.current_difficulty if current_ks else "medium",
                )

                if question:
                    response["question"] = question
                    resolved_course_id = (
                        document_id
                        or (current_question_meta.course_id if current_question_meta and current_question_meta.course_id else "")
                        or (current_ks.current_course_id if current_ks and current_ks.current_course_id else "")
                    )
                    redis_client = await get_redis()
                    queue_key = f"qsess:{session_id}"
                    queued_question = {
                        "question_id": question.get("question_id"),
                        "quiz_id": resolved_quiz_id,
                        "course_id": resolved_course_id,
                        "question_order": next_question_order,
                        "question_payload": question,
                        "is_last_question": question.get("is_last_question", False),
                    }
                    await redis_client.rpush(queue_key, json.dumps(queued_question), ttl=TTL_QUIZ_REGISTRY)
                    logger.info(
                        f"QUESTION_PREFETCHED | user_id={user_id} | quiz_id={resolved_quiz_id} | "
                        f"question_order={next_question_order} | question_id={question.get('question_id')} | "
                        f"is_last_question={question.get('is_last_question', False)}"
                    )

                    # Use pre-generated hint from quiz
                    hint = question.get("hint")
                    if hint and action_bundle.get("trigger_hint", False):
                        response["hint"] = hint
                        logger.debug(f"HINT_REUSED | user_id={user_id} | question_id={question.get('question_id')}")
            else:
                logger.info(
                    f"QUESTION_PREFETCH_SKIPPED | user_id={user_id} | question_id={question_id} | "
                    "current question is marked as the last one"
                )

            # ── Step 3: Update session difficulty ──────────────────────────
            if resolved_difficulty != current_difficulty:
                await self.session_manager.update_session_difficulty(
                    user_id=user_id,
                    new_difficulty=resolved_difficulty,
                )
                logger.info(f"Session difficulty updated to {resolved_difficulty}")

            # ── Step 4: Write decision to Firestore ──────────────────────────
            await self._log_rl_decision(
                user_id=user_id,
                session_id=session_id,
                action_bundle=action_bundle,
            )

            # ── Step 5: Finalize if session ends ─────────────────────────────
            if current_question_meta and current_question_meta.is_last_question:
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
                    pack_id=pack_id,
                )

            logger.info(f"EXECUTE_ACTION_END | user_id={user_id} | session_ended={response['session_ended']}")
            return response

        except Exception as e:
            logger.error(f"EXECUTE_ACTION_ERROR | user_id={user_id} | error={e}")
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
        document_id: str,
        quiz_id: str,
        question_order: int,
        is_last_question: bool = False,
        fallback_difficulty: str = "medium",
    ) -> Optional[Dict[str, Any]]:
        """
        Generate a single next question on-demand via QuizGenerator.

        This is called during session progression after RL adaptation.
        Generates one new question at a time (not a full quiz).

        Args:
            user_id: User identifier
            difficulty: Desired difficulty level (easy|medium|hard)
            question_type: Desired question type (radio|multiple_choice|prompt|fill_blank)
            document_id: Course document ID for question generation
            quiz_id: The quiz session ID for question registration

        Returns:
            Question dict or None if unable to generate
        """
        try:
            logger.info(
                f"QUESTION_GENERATION_START | user_id={user_id} | difficulty={difficulty} | "
                f"question_type={question_type} | quiz_id={quiz_id} | question_order={question_order} | "
                f"is_last_question={is_last_question}"
            )

            # Use QuizGenerator to generate 1 question on-demand
            question_dict = await self.quiz_generator.generate_next_question(
                document_id=document_id,
                difficulty=difficulty,
                question_type=question_type,
                quiz_id=quiz_id,
                question_order=question_order,
                is_last_question=is_last_question,
                fallback_difficulty=fallback_difficulty,
            )

            if question_dict:
                logger.info(
                    f"QUESTION_GENERATED | user_id={user_id} | question_id={question_dict.get('question_id')} | "
                    f"quiz_id={quiz_id} | question_order={question_order} | "
                    f"is_last_question={question_dict.get('is_last_question', False)}"
                )
                return question_dict
            else:
                logger.warning(
                    f"QUESTION_GENERATION_FAILED | user_id={user_id} | quiz_id={quiz_id} | question_order={question_order}"
                )
                return None

        except Exception as e:
            logger.error(
                f"QUESTION_GENERATION_ERROR | user_id={user_id} | quiz_id={quiz_id} | "
                f"question_order={question_order} | error={e}"
            )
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
        """Log RL decisions for debugging only."""
        try:
            logger.debug(
                f"RL_DECISION_OBSERVED | user_id={user_id} | session_id={session_id} | "
                f"difficulty={action_bundle.get('difficulty')} | question_type={action_bundle.get('question_type')} | "
                f"trigger_hint={action_bundle.get('trigger_hint', False)} | "
                f"give_encouragement={action_bundle.get('give_encouragement', False)} | "
                f"end_session={action_bundle.get('end_session', False)}"
            )

        except Exception as e:
            logger.error(f"Error logging RL decision: {e}")
            # Don't raise — logging failure shouldn't break execution

    # ────────────────────────────────────────────────────────────────────────
    # Messaging
    # ────────────────────────────────────────────────────────────────────────

    def _get_encouragement_message(
        self,
        reason: str = "",
        pack_id: Optional[str] = None,
    ) -> str:
        """
        Get an encouragement message based on context.

        Args:
            reason: Emergency reason or other context

        Returns:
            Encouragement message string
        """
        messages = PACK_MESSAGES.get(pack_id or "classic_coach") or PACK_MESSAGES["classic_coach"]
        return messages.get(reason, messages["default"])
