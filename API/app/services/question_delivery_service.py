"""
app/services/question_delivery_service.py
────────────────────────────────────────────────────────────────────────────
Question Delivery Service.

Manages the delivery of questions from the pool during session:
1. Loads question pool from Firebase to session context
2. Selects best matching question from pool based on RL decision
3. Marks questions as used
4. Pushes selected question to queue

This replaces runtime LLM generation during sessions.
────────────────────────────────────────────────────────────────────────────
"""

import json
from typing import List, Optional, Dict, Any

from app.schemas.course_schema import CourseMetadata
from app.schemas.quiz_schema import Question, QuestionType, DifficultyLevel
from app.services.course_service import get_course_service
from app.services.redis_client import get_redis, TTL_QUIZ_REGISTRY
from app.utils.logger import logger


class QuestionDeliveryService:
    """
    Handles question selection and delivery from the pool.
    
    NEW FLOW (replaces runtime generation):
      1. Session start: Load pool into Redis session context
      2. /log/action: Delivery service selects question from pool
      3. Selection pushes to queue
      4. /session/next delivers from queue
    """
    
    def __init__(self):
        logger.info("QuestionDeliveryService initialized")
    
    @staticmethod
    def _pool_cache_key(session_id: str) -> str:
        """Redis key for session question pool."""
        return f"qpool:{session_id}"
    
    @staticmethod
    def _pool_progress_key(session_id: str) -> str:
        """Redis key for pool usage tracking."""
        return f"qpool:progress:{session_id}"
    
    async def load_pool_for_session(
        self,
        session_id: str,
        course_id: str,
    ) -> bool:
        """
        Load the question pool into session context.
        
        Called at session start.
        
        Args:
            session_id: The session identifier
            course_id: The course ID for pool lookup
            
        Returns:
            True if pool loaded successfully
        """
        logger.info(f"Loading pool for session | session_id={session_id} | course_id={course_id}")
        
        try:
            # Get course with pool from Firebase
            course_service = await get_course_service()
            course = await course_service.get_metadata_from_firebase(course_id)
            
            if not course or not course.question_pool:
                logger.warning(f"No question pool found | course_id={course_id}")
                return False
            
            pool = course.question_pool
            logger.info(f"Found pool with {len(pool)} questions")
            
            # Store pool in Redis for session
            redis_client = await get_redis()
            
            pool_data = {
                "course_id": course_id,
                "questions": [q.model_dump() for q in pool],
            }
            
            await redis_client.set_json(
                self._pool_cache_key(session_id),
                pool_data,
                ttl=TTL_QUIZ_REGISTRY,
            )
            
            # Initialize progress tracking
            progress = {
                "used_indices": [],
                "remaining_count": len(pool),
            }
            await redis_client.set_json(
                self._pool_progress_key(session_id),
                progress,
                ttl=TTL_QUIZ_REGISTRY,
            )
            
            logger.info(
                f"Pool loaded for session | session_id={session_id} | "
                f"pool_size={len(pool)}"
            )
            return True
            
        except Exception as e:
            logger.error(f"Failed to load pool: {e}")
            return False
    
    async def initialize_queue(
        self,
        session_id: str,
        user_id: str,
    ) -> bool:
        """
        Initialize the delivery queue with calibration questions.
        
        Pre-seed the queue with 2 medium multiple_choice questions
        for initial calibration.
        
        Args:
            session_id: The session identifier
            user_id: The user identifier
            
        Returns:
            True if initialization succeeded
        """
        logger.info(f"Initializing delivery queue | session_id={session_id}")
        
        try:
            redis_client = await get_redis()
            
            # Get pool from session context
            pool_data = await redis_client.get_json(self._pool_cache_key(session_id))
            if not pool_data:
                logger.error(f"No pool found in session context | session_id={session_id}")
                return False
            
            # Find 2 calibration questions: medium + multiple_choice
            calibration_questions = self._select_calibration_questions(
                pool_data.get("questions", [])
            )
            
            if len(calibration_questions) < 2:
                logger.warning(
                    f"Insufficient calibration questions | found={len(calibration_questions)}"
                )
                return False
            
            # Push to queue in order
            for i, q in enumerate(calibration_questions):
                queued_item = {
                    "question_id": q.get("question_id"),
                    "question_order": i + 1,
                    "question_payload": q,
                    "is_last_question": False,
                }
                await redis_client.rpush(
                    f"qsess:{session_id}",
                    json.dumps(queued_item),
                    ttl=TTL_QUIZ_REGISTRY,
                )
                logger.debug(
                    f"Calibration question enqueued | question_id={q.get('question_id')} | "
                    f"order={i + 1}"
                )
            
            logger.info(
                f"Queue initialized | session_id={session_id} | "
                f"calibration_questions={len(calibration_questions)}"
            )
            return True
            
        except Exception as e:
            logger.error(f"Failed to initialize queue: {e}")
            return False
    
    def _select_calibration_questions(
        self,
        questions: List[dict],
    ) -> List[dict]:
        """
        Select 2 calibration questions from pool.
        
        Strategy: First two medium multiple_choice questions.
        These are used to set initial difficulty calibration.
        """
        calibration = []
        
        for q in questions:
            q_type = q.get("type", "")
            # Prefer medium multiple_choice
            if q_type == "multiple_choice" and len(calibration) < 2:
                calibration.append(q)
        
        # Fallback: any medium questions
        if len(calibration) < 2:
            for q in questions:
                if q not in calibration and len(calibration) < 2:
                    calibration.append(q)
        
        return calibration[:2]
    
    async def select_question(
        self,
        session_id: str,
        difficulty: str,
        question_type: str,
    ) -> Optional[dict]:
        """
        Select the best matching question from the pool.
        
        Called by /log_action after RL decision.
        
        Args:
            session_id: The session identifier
            difficulty: Desired difficulty (easy|medium|hard|same)
            question_type: Desired type (radio|multiple_choice|prompt|fill_blank)
            
        Returns:
            Selected question dict or None if pool exhausted
        """
        logger.info(
            f"Selecting question | session_id={session_id} | "
            f"difficulty={difficulty} | type={question_type}"
        )
        
        try:
            redis_client = await get_redis()
            
            # Get pool from session context
            pool_data = await redis_client.get_json(self._pool_cache_key(session_id))
            if not pool_data:
                logger.error(f"No pool found | session_id={session_id}")
                return None
            
            # Get used indices
            progress = await redis_client.get_json(self._pool_progress_key(session_id))
            used_indices = set(progress.get("used_indices", []) if progress else [])
            
            # Find best matching unused question
            questions = pool_data.get("questions", [])
            selected = None
            
            for i, q in enumerate(questions):
                if i in used_indices:
                    continue
                
                q_diff = self._infer_difficulty(q)
                q_type = q.get("type", "")
                
                # Match difficulty and type
                if q_diff == difficulty and q_type == question_type:
                    selected = (i, q)
                    break
            
            # Fallback: match difficulty only
            if selected is None:
                for i, q in enumerate(questions):
                    if i in used_indices:
                        continue
                    q_diff = self._infer_difficulty(q)
                    if q_diff == difficulty:
                        selected = (i, q)
                        break
            
            # Last resort: any unused question
            if selected is None:
                for i, q in enumerate(questions):
                    if i not in used_indices:
                        selected = (i, q)
                        break
            
            if selected is None:
                logger.warning(f"Pool exhausted | session_id={session_id}")
                return None
            
            # Mark as used
            idx, question = selected
            used_indices.add(idx)
            
            if progress:
                progress["used_indices"] = list(used_indices)
                progress["remaining_count"] = len(questions) - len(used_indices)
                await redis_client.set_json(
                    self._pool_progress_key(session_id),
                    progress,
                    ttl=TTL_QUIZ_REGISTRY,
                )
            
            logger.info(
                f"Question selected | session_id={session_id} | "
                f"question_id={question.get('question_id')} | index={idx}"
            )
            return question
            
        except Exception as e:
            logger.error(f"Failed to select question: {e}")
            return None
    
    async def enqueue_question(
        self,
        session_id: str,
        question: dict,
        question_order: int,
    ) -> bool:
        """
        Enqueue a selected question for delivery.
        
        Args:
            session_id: The session identifier
            question: Selected question dict
            question_order: Order in session
            
        Returns:
            True if enqueued successfully
        """
        try:
            redis_client = await get_redis()
            
            queued_item = {
                "question_id": question.get("question_id"),
                "question_order": question_order,
                "question_payload": question,
                "is_last_question": question.get("is_last_question", False),
            }
            
            await redis_client.rpush(
                f"qsess:{session_id}",
                json.dumps(queued_item),
                ttl=TTL_QUIZ_REGISTRY,
            )
            
            logger.info(
                f"Question enqueued | session_id={session_id} | "
                f"question_id={question.get('question_id')}"
            )
            return True
            
        except Exception as e:
            logger.error(f"Failed to enqueue question: {e}")
            return False
    
    async def get_pool_status(
        self,
        session_id: str,
    ) -> Dict[str, Any]:
        """Get pool usage status for a session."""
        try:
            redis_client = await get_redis()
            
            progress = await redis_client.get_json(self._pool_progress_key(session_id))
            if not progress:
                return {"loaded": False}
            
            return {
                "loaded": True,
                "remaining": progress.get("remaining_count", 0),
                "used": len(progress.get("used_indices", [])),
            }
            
        except Exception as e:
            logger.error(f"Failed to get pool status: {e}")
            return {"loaded": False}
    
    def _infer_difficulty(self, question: dict) -> str:
        """Infer difficulty from question metadata."""
        text = question.get("question", "").lower()
        
        if any(w in text for w in ["simple", "basic", "easy"]):
            return "easy"
        if any(w in text for w in ["advanced", "complex", "hard"]):
            return "hard"
        return "medium"
    
    async def clear_pool(self, session_id: str) -> bool:
        """Clear pool from session context."""
        try:
            redis_client = await get_redis()
            
            await redis_client.delete(self._pool_cache_key(session_id))
            await redis_client.delete(self._pool_progress_key(session_id))
            
            logger.info(f"Pool cleared | session_id={session_id}")
            return True
            
        except Exception as e:
            logger.error(f"Failed to clear pool: {e}")
            return False


_delivery_service: QuestionDeliveryService | None = None


async def get_delivery_service() -> QuestionDeliveryService:
    """Get or create delivery service singleton."""
    global _delivery_service
    if _delivery_service is None:
        _delivery_service = QuestionDeliveryService()
    return _delivery_service