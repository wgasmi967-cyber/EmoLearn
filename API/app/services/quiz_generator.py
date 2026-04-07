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
from app.schemas.quiz_schema import Quiz, DifficultyLevel, Question
from app.schemas.request_schema import QuizGenerationRequest
from app.services.question_registry import get_question_registry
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

        # ── Register questions in QuestionRegistry ─────────────────────────
        # This enables skill lookup when actions are logged later
        registry = await get_question_registry()
        course_id = request.document_id  # document_id = course_id
        difficulty = request.difficulty

        for question in quiz.questions:
            # Extract skill from question text (fallback to "UNK")
            skill = _extract_skill(question)

            await registry.register(
                question_id=question.question_id,
                quiz_id=quiz.quiz_id,
                course_id=course_id,
                difficulty=difficulty,
                skill=skill,
            )
        logger.info(f"Registered {len(quiz.questions)} questions in registry | quiz_id={quiz.quiz_id}")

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

    async def generate_hint(
        self,
        question: 'Question',
        with_explanation: bool = False,
    ) -> str:
        """
        Generate a hint for a question.

        Simple hint strategy:
        1. If with_explanation: provide conceptual guidance
        2. Otherwise: provide focused direction

        Args:
            question: The Question object to generate hint for
            with_explanation: Whether to include full explanation

        Returns:
            Generated hint string
        """
        question_text = getattr(question, "question", "")
        answer = getattr(question, "answer", "")

        logger.debug(f"Generating hint for question_id={question.question_id} | explanation={with_explanation}")

        if with_explanation:
            # Provide conceptual guidance
            hint = (
                f"Let's break this down step by step. "
                f"The question asks: '{question_text}'. "
                f"Think about the key concepts and how they relate to each other. "
                f"Try to eliminate options that don't make sense."
            )
        else:
            # Provide simple directional hint
            hint = f"Focus on: {question_text[:100]}..."

        logger.info(f"Hint generated for question_id={question.question_id}")
        return hint


# ─────────────────────────────────────────────────────────────────────────────
# Helper Functions
# ─────────────────────────────────────────────────────────────────────────────

def _extract_skill(question: Question) -> str:
    """
    Extract skill/topic from a question's text or metadata.
    
    Attempts to extract a skill identifier from:
    1. question.text (first word or bracketed content)
    2. Falls back to "UNK" if no skill can be determined
    
    Args:
        question: The Question object
        
    Returns:
        Skill identifier string (e.g., "photosynthesis", "multiplication")
    """
    text = getattr(question, "question", "").lower().strip()

    
    # Try to extract skill from common patterns
    # Pattern 1: [SKILL: name] or (SKILL: name)
    import re
    skill_match = re.search(r'\[skill:\s*([^\]]+)\]|\(skill:\s*([^\)]+)\)', text)
    if skill_match:
        return skill_match.group(1) or skill_match.group(2)
    
    # Pattern 2: "about X" or "regarding X"
    about_match = re.search(r'(?:about|regarding|concerning)\s+(\w+)', text)
    if about_match:
        return about_match.group(1)
    
    # Pattern 3: First meaningful word (skip common question starters)
    words = text.split()
    skip_words = {"what", "which", "who", "where", "when", "why", "how", "explain", "describe", "define", "the", "a", "an"}
    for word in words:
        if word not in skip_words and len(word) > 2:
            # Clean punctuation
            clean_word = re.sub(r'[^\w]', '', word)
            if clean_word:
                return clean_word
    
    return "UNK"