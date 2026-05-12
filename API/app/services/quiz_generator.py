"""
app/services/quiz_generator.py
──────────────────────────────────────────────────────────
Quiz generation service.

This service layer sits between the API routes and the RAG agent.
It handles:
  - Calling the RAG agent to generate quizzes
  - Question generation on-demand for session flow
  - Generation memory integration for diversity

SESSION FLOW:
  1. POST /session/start → loads starter_questions from Firestore → Redis queue
  2. POST /affect/log/action → RL decides → generates next question → Redis queue
  3. GET /session/next → pops from Redis queue → returns to frontend

NOTE: No caching needed. Questions generated speculatively via /log_action,
stored in Redis queue, retrieved via /session/next.
──────────────────────────────────────────────────────────
"""

from typing import Optional

from app.rag.rag_agent import RAGAgent
from app.rag.retriever import DocumentRetriever
from app.rag.vector_store import VectorStoreManager
from app.schemas.quiz_schema import Quiz, Question
from app.schemas.request_schema import QuizGenerationRequest
from app.services.question_registry import get_question_registry
from app.services.generation_memory import (
    get_generation_memory,
    initialize_generation_memory,
    append_generation_metadata,
    extract_formulation_from_question_type,
    seed_memory_from_question_registry,
    GenerationMemory,
)
from app.services.redis_client import get_redis
from app.utils.logger import logger


class QuizGeneratorService:
    """
    Service that manages quiz generation.
    Acts as the bridge between API routes and the RAG agent.
    """

    def __init__(
        self,
        vector_store_manager: VectorStoreManager,
        session_id: Optional[str] = None,
    ):
        retriever = DocumentRetriever(vector_store_manager=vector_store_manager)
        self.session_id = session_id
        self.rag_agent = RAGAgent(retriever=retriever)
        logger.info("QuizGeneratorService initialized")

    async def _get_generation_memory(self) -> Optional[GenerationMemory]:
        """Get generation memory for current session."""
        if not self.session_id:
            return None
        redis_client = await get_redis()
        return await get_generation_memory(redis_client, self.session_id)

    async def _init_generation_memory(self) -> GenerationMemory:
        """Initialize generation memory for current session."""
        if not self.session_id:
            return GenerationMemory()
        redis_client = await get_redis()
        return await initialize_generation_memory(redis_client, self.session_id)

    async def _update_generation_memory(
        self,
        concept: str,
        question_type: str,
    ) -> Optional[GenerationMemory]:
        """Update generation memory after question generation."""
        if not self.session_id:
            return None
        redis_client = await get_redis()
        formulation = extract_formulation_from_question_type(question_type)
        return await append_generation_metadata(
            redis_client,
            self.session_id,
            concept,
            formulation,
        )

    async def generate_starting_questions(self, request: QuizGenerationRequest) -> Quiz:
        """
        Generate 2 starting questions for a quiz session.
        """
        logger.info(
            f"Generating starting questions | "
            f"document_id={request.document_id} | "
            f"difficulty={request.difficulty}"
        )

        starting_request = QuizGenerationRequest(
            document_id=request.document_id,
            difficulty=request.difficulty,
            num_questions=2,
        )

        generation_memory = None
        if self.session_id:
            redis_client = await get_redis()
            generation_memory = await get_generation_memory(redis_client, self.session_id)
            if generation_memory is None:
                generation_memory = await initialize_generation_memory(redis_client, self.session_id)

        quiz = await self.rag_agent.generate_quiz(
            document_id=starting_request.document_id,
            difficulty=starting_request.difficulty,
            num_questions=starting_request.num_questions,
            generation_memory=generation_memory,
        )

        registry = await get_question_registry()
        course_id = starting_request.document_id
        difficulty = starting_request.difficulty

        for question in quiz.questions:
            skill = _extract_skill(question)
            await registry.register(
                question_id=question.question_id,
                quiz_id=quiz.quiz_id,
                course_id=course_id,
                difficulty=difficulty,
                skill=skill,
            )
            if self.session_id:
                formulation = extract_formulation_from_question_type(
                    question.type.value if hasattr(question.type, 'value') else str(question.type)
                )
                await self._update_generation_memory(skill, formulation)

        logger.info(f"Registered {len(quiz.questions)} starting questions")
        return quiz

    async def generate_next_question(
        self,
        document_id: str,
        difficulty: str,
        question_type: str,
        quiz_id: str,
        question_order: int,
        is_last_question: bool = False,
        fallback_difficulty: str = "medium",
    ) -> Optional[dict]:
        """
        Generate a single next question on-demand.
        Called by /log/action after RL adaptation.
        """
        logger.info(
            f"Generating next question on-demand | "
            f"document_id={document_id} | difficulty={difficulty}"
        )

        try:
            if difficulty not in {"easy", "medium", "hard"}:
                logger.warning(
                    f"Received non-absolute difficulty='{difficulty}' in generator | "
                    f"quiz_id={quiz_id} | falling back={fallback_difficulty}"
                )
                effective_difficulty = fallback_difficulty if fallback_difficulty in {"easy", "medium", "hard"} else "medium"
            else:
                effective_difficulty = difficulty

            course_id = document_id
            logger.debug(
                f"NEXT_QUESTION_DIFFICULTY_RESOLVED | quiz_id={quiz_id} | "
                f"requested_difficulty={difficulty} | effective_difficulty={effective_difficulty} | "
                f"course_id={course_id}"
            )

            generation_memory = None
            if self.session_id:
                redis_client = await get_redis()
                generation_memory = await get_generation_memory(redis_client, self.session_id)
                if generation_memory is None:
                    generation_memory = await seed_memory_from_question_registry(
                        redis_client,
                        self.session_id,
                        quiz_id,
                    )
                    if generation_memory is None or (
                        not generation_memory.recent_concepts and 
                        not generation_memory.recent_formulations
                    ):
                        generation_memory = await initialize_generation_memory(redis_client, self.session_id)

            temp_request = QuizGenerationRequest(
                document_id=course_id,
                difficulty=effective_difficulty,
                num_questions=1,
            )

            quiz = await self.rag_agent.generate_quiz(
                document_id=temp_request.document_id,
                difficulty=temp_request.difficulty,
                num_questions=temp_request.num_questions,
                question_type=question_type,
                generation_memory=generation_memory,
            )

            if not quiz.questions:
                logger.warning("No question generated")
                return None

            question = quiz.questions[0]
            question.is_last_question = is_last_question

            registry = await get_question_registry()
            skill = _extract_skill(question)

            await registry.register(
                question_id=question.question_id,
                quiz_id=quiz_id,
                course_id=document_id,
                difficulty=effective_difficulty,
                skill=skill,
                question_order=question_order,
                question_payload=question.model_dump(),
                is_last_question=is_last_question,
            )

            if self.session_id:
                formulation = extract_formulation_from_question_type(question_type)
                await self._update_generation_memory(skill, formulation)

            logger.info(f"Next question generated | question_id={question.question_id}")
            return question.model_dump()

        except Exception as e:
            logger.error(f"Failed to generate next question: {e}")
            return None


def _extract_skill(question: Question) -> str:
    """Extract skill/topic from question text."""
    text = getattr(question, "question", "").lower().strip()

    import re
    skill_match = re.search(r'\[skill:\s*([^\]]+)\]|\(skill:\s*([^\)]+)\)', text)
    if skill_match:
        return skill_match.group(1) or skill_match.group(2)

    about_match = re.search(r'(?:about|regarding|concerning)\s+(\w+)', text)
    if about_match:
        return about_match.group(1)

    words = text.split()
    skip_words = {"what", "which", "who", "where", "when", "why", "how", "explain", "describe", "define", "the", "a", "an"}
    for word in words:
        if word not in skip_words and len(word) > 2:
            clean_word = re.sub(r'[^\w]', '', word)
            if clean_word:
                return clean_word

    return "UNK"