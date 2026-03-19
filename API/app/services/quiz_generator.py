"""
app/services/quiz_generator.py
────────────────────────────────────────────────────────────
Quiz generation service.

This service layer sits between the API routes and the RAG agent.
It handles:
  - Calling the RAG agent to generate quizzes
  - In-memory caching of generated quizzes
  - Quiz retrieval by ID

CACHING STRATEGY:
Generated quizzes are cached in memory (Python dict).
This means:
  ✅ Fast retrieval on GET /quiz/{quiz_id}
  ❌ Cache is lost on server restart (acceptable for MVP)

For production, replace the in-memory cache with:
  - Redis for distributed caching
  - Firestore for persistent storage (matches your tech stack)
────────────────────────────────────────────────────────────
"""

from typing import Optional

from app.rag.rag_agent import RAGAgent
from app.schemas.quiz_schema import Quiz, DifficultyLevel
from app.schemas.request_schema import QuizGenerationRequest
from app.utils.logger import logger


class QuizGeneratorService:
    """
    Service that manages quiz generation and caching.
    Acts as the bridge between API routes and the RAG agent.
    """

    def __init__(self):
        """
        Initialize with a RAG agent and an empty quiz cache.
        The RAG agent is a singleton — shared across all requests.
        """
        self.rag_agent = RAGAgent()

        # In-memory quiz cache: { quiz_id: Quiz }
        # In production: replace with Redis or Firestore
        self._quiz_cache: dict[str, Quiz] = {} # quiz_id (UUID) -> Quiz object

        logger.info("QuizGeneratorService initialized")

    async def generate_quiz(self, request: QuizGenerationRequest) -> Quiz:
        """
        Generate a quiz using the RAG agent and cache the result.

        Args:
            request: QuizGenerationRequest with document_id, difficulty, num_questions

        Returns:
            Generated and validated Quiz object

        Raises:
            FileNotFoundError: if document_id has not been indexed
            RuntimeError: if generation fails after all retries
        """
        logger.info(
            f"QuizGeneratorService: generating quiz | "
            f"document_id={request.document_id} | "
            f"difficulty={request.difficulty} | "
            f"num_questions={request.num_questions}"
        )

        # Delegate the full RAG pipeline to the agent
        quiz = await self.rag_agent.generate_quiz(
            document_id=request.document_id,
            difficulty=request.difficulty,
            num_questions=request.num_questions,
        )

        # Cache the quiz for later retrieval via GET /quiz/{quiz_id}
        self._quiz_cache[quiz.quiz_id] = quiz
        logger.info(f"Quiz cached | quiz_id={quiz.quiz_id}")

        return quiz

    def get_quiz(self, quiz_id: str) -> Optional[Quiz]:
        """
        Retrieve a previously generated quiz from cache.

        Args:
            quiz_id: The UUID of the quiz to retrieve

        Returns:
            Quiz object if found, None otherwise
        """
        quiz = self._quiz_cache.get(quiz_id)

        if quiz:
            logger.info(f"Quiz found in cache | quiz_id={quiz_id}")
        else:
            logger.warning(f"Quiz not found in cache | quiz_id={quiz_id}")

        return quiz

    def list_cached_quizzes(self) -> list[str]:
        """
        Return all quiz IDs currently in cache.
        Useful for debugging and admin endpoints.
        """
        return list(self._quiz_cache.keys())