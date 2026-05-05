"""
app/services/quiz_generator.py
──────────────────────────────────────────────────────────────────────────
Quiz generation service.
Single source of question generation - reuses RAGAgent.
──────────────────────────────────────────────────────────────────────────
"""

from typing import List, Optional

from app.rag.rag_agent import RAGAgent
from app.rag.retriever import DocumentRetriever
from app.rag.vector_store import VectorStoreManager
from app.schemas.quiz_schema import Quiz, Question, QuestionType, DifficultyLevel
from app.schemas.request_schema import QuizGenerationRequest
from app.services.question_registry import get_question_registry
from app.services.question_pool_validator import get_validator
from app.utils.logger import logger


# Required distribution for 30-question pool
POOL_DISTRIBUTION = {
    "easy": {"total": 10, "radio": 6, "multiple_choice": 4, "fill_blank": 0, "prompt": 0},
    "medium": {"total": 12, "radio": 3, "multiple_choice": 5, "fill_blank": 3, "prompt": 1},
    "hard": {"total": 8, "radio": 1, "multiple_choice": 3, "fill_blank": 0, "prompt": 4},
}

POOL_TOTAL = 30


class QuizGeneratorService:
    """
    Service that manages quiz generation.
    Acts as the bridge between API routes and the RAG agent.
    """

    def __init__(self, vector_store_manager: VectorStoreManager):
        retriever = DocumentRetriever(vector_store_manager=vector_store_manager)
        self.rag_agent = RAGAgent(retriever=retriever)
        logger.info("QuizGeneratorService initialized")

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

        quiz = await self.rag_agent.generate_quiz(
            document_id=starting_request.document_id,
            difficulty=starting_request.difficulty,
            num_questions=starting_request.num_questions,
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

            logger.info(f"Next question generated | question_id={question.question_id}")
            return question.model_dump()

        except Exception as e:
            logger.error(f"Failed to generate next question: {e}")
            return None

    async def generate_question_pool(
        self,
        document_id: str,
    ) -> List[Question]:
        """
        Generate full 30-question pool with enforced distribution.
        Uses 3 batch calls with index ranges to avoid redundancy.
        """
        logger.info(f"Generating question pool | document_id={document_id}")

        all_questions = []
        batch_ranges = [(0, 10), (10, 20), (20, 30)]

        for batch_idx, (start, end) in enumerate(batch_ranges):
            logger.info(f"Pool batch {batch_idx + 1}/3 | range={start}-{end}")

            batch_dist = self._get_batch_distribution(batch_idx)

            for difficulty_key, spec in batch_dist.items():
                if spec["total"] == 0:
                    continue

                difficulty = DifficultyLevel(difficulty_key)

                for q_type_str, count in spec.items():
                    if q_type_str == "total" or count == 0:
                        continue

                    q_type = QuestionType(q_type_str)

                    quiz = await self.rag_agent.generate_quiz_with_index_range(
                        document_id=document_id,
                        difficulty=difficulty,
                        num_questions=count,
                        question_type=q_type_str,
                        start_chunk=start,
                    )

                    for q in quiz.questions:
                        q.type = q_type

                    all_questions.extend(quiz.questions)

        validator = get_validator()
        validator.validate(all_questions, raise_on_invalid=True)

        logger.info(f"Pool generated | document_id={document_id} | questions={len(all_questions)}")
        return all_questions

    def _get_batch_distribution(self, batch_index: int) -> dict:
        """Get distribution spec for each batch."""
        if batch_index == 0:
            return {
                "easy": {"total": 6, "radio": 4, "multiple_choice": 2, "fill_blank": 0, "prompt": 0},
                "medium": {"total": 4, "radio": 1, "multiple_choice": 2, "fill_blank": 1, "prompt": 0},
                "hard": {"total": 0, "radio": 0, "multiple_choice": 0, "fill_blank": 0, "prompt": 0},
            }
        elif batch_index == 1:
            return {
                "easy": {"total": 4, "radio": 2, "multiple_choice": 2, "fill_blank": 0, "prompt": 0},
                "medium": {"total": 6, "radio": 2, "multiple_choice": 2, "fill_blank": 1, "prompt": 1},
                "hard": {"total": 0, "radio": 0, "multiple_choice": 0, "fill_blank": 0, "prompt": 0},
            }
        else:
            return {
                "easy": {"total": 0, "radio": 0, "multiple_choice": 0, "fill_blank": 0, "prompt": 0},
                "medium": {"total": 2, "radio": 0, "multiple_choice": 1, "fill_blank": 1, "prompt": 0},
                "hard": {"total": 8, "radio": 1, "multiple_choice": 3, "fill_blank": 0, "prompt": 4},
            }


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