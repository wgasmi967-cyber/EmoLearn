"""
app/services/question_pool_validator.py
────────────────────────────────────────────────────────────────────────────
Question Pool Validation Layer.
────────────────────────────────────────────────────────────────────────────
"""

from dataclasses import dataclass
from typing import List

from app.schemas.quiz_schema import Question, QuestionType
from app.utils.logger import logger


POOL_TARGET_TOTAL = 30

DISTRIBUTION_SPEC = {
    "easy": {"total": 10, "radio": 6, "multiple_choice": 4, "fill_blank": 0, "prompt": 0},
    "medium": {"total": 12, "radio": 3, "multiple_choice": 5, "fill_blank": 3, "prompt": 1},
    "hard": {"total": 8, "radio": 1, "multiple_choice": 3, "fill_blank": 0, "prompt": 4},
}


@dataclass
class ValidationResult:
    is_valid: bool
    errors: List[str]
    warnings: List[str]


class QuestionPoolValidator:
    """Validates question pools against specification."""

    def validate(self, questions: List[Question], raise_on_invalid: bool = True) -> ValidationResult:
        logger.info(f"Validating pool | question_count={len(questions)}")

        errors = []
        warnings = []

        if len(questions) != POOL_TARGET_TOTAL:
            errors.append(f"Pool has {len(questions)} questions, expected {POOL_TARGET_TOTAL}")

        question_ids = [q.question_id for q in questions]
        if len(set(question_ids)) != len(question_ids):
            errors.append("Duplicate question_ids found")

        for i, q in enumerate(questions):
            if not q.question or not q.question.strip():
                errors.append(f"Question {i}: empty question text")
            if not q.correct_answer or not q.correct_answer.strip():
                errors.append(f"Question {i}: empty correct_answer")
            if q.type in [QuestionType.RADIO, QuestionType.MULTIPLE_CHOICE]:
                if not q.options or len(q.options) < 2:
                    errors.append(f"Question {i}: {q.type.value} requires at least 2 options")

        is_valid = len(errors) == 0
        result = ValidationResult(is_valid=is_valid, errors=errors, warnings=warnings)

        if not is_valid and raise_on_invalid:
            error_msg = "; ".join(errors)
            logger.error(f"Pool validation failed: {error_msg}")
            raise ValueError(f"Pool validation failed: {error_msg}")

        if is_valid:
            logger.info("Pool validated successfully")

        return result


_validator: QuestionPoolValidator | None = None


def get_validator() -> QuestionPoolValidator:
    global _validator
    if _validator is None:
        _validator = QuestionPoolValidator()
    return _validator