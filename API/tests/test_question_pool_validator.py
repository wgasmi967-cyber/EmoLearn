"""
tests/test_question_pool_validator.py
────────────────────────────────────────────────────────────────────────────
Unit tests for QuestionPoolValidator.

Tests:
- Exact count validation
- Exact distribution validation
- Duplicate rejection
- Schema correctness
────────────────────────────────────────────────────────────────────────────
"""

import pytest

from app.schemas.quiz_schema import Question, QuestionType
from app.services.question_pool_validator import (
    QuestionPoolValidator,
    POOL_TARGET_TOTAL,
    DISTRIBUTION_SPEC,
)


def make_question(
    question_id: str = "q1",
    q_type: QuestionType = QuestionType.RADIO,
    question_text: str = "What is 2+2?",
    correct_answer: str = "4",
    options: list = None,
) -> Question:
    """Create a test question."""
    if options is None and q_type in [QuestionType.RADIO, QuestionType.MULTIPLE_CHOICE]:
        options = ["A", "B", "C", "D"]
    return Question(
        question_id=question_id,
        type=q_type,
        question=question_text,
        options=options,
        correct_answer=correct_answer,
        explanation="Basic math.",
        hint=None,
    )


class TestPoolCount:
    """Test pool count validation."""
    
    def test_valid_pool_exact_30(self):
        """Pool with exactly 30 questions should pass."""
        validator = QuestionPoolValidator()
        questions = [make_question(f"q{i}") for i in range(POOL_TARGET_TOTAL)]
        
        result = validator.validate(questions, raise_on_invalid=False)
        
        assert result.is_valid, f"Expected valid: {result.errors}"
    
    def test_invalid_pool_29_questions(self):
        """Pool with 29 questions should fail."""
        validator = QuestionPoolValidator()
        questions = [make_question(f"q{i}") for i in range(29)]
        
        result = validator.validate(questions, raise_on_invalid=False)
        
        assert not result.is_valid
        assert "29 questions" in result.errors[0]
    
    def test_invalid_pool_31_questions(self):
        """Pool with 31 questions should fail."""
        validator = QuestionPoolValidator()
        questions = [make_question(f"q{i}") for i in range(31)]
        
        result = validator.validate(questions, raise_on_invalid=False)
        
        assert not result.is_valid
        assert "31 questions" in result.errors[0]


class TestPoolDuplicates:
    """Test duplicate question_id detection."""
    
    def test_duplicate_rejected(self):
        """Pool with duplicate IDs should fail."""
        validator = QuestionPoolValidator()
        questions = [
            make_question("q1"),
            make_question("q1"),  # Duplicate
            make_question("q2"),
        ] + [make_question(f"q{i}") for i in range(3, POOL_TARGET_TOTAL)]
        
        result = validator.validate(questions, raise_on_invalid=False)
        
        assert not result.is_valid
        assert any("Duplicate" in e for e in result.errors)


class TestPoolSchema:
    """Test schema validation."""
    
    def test_empty_question_text_rejected(self):
        """Question with empty text should fail."""
        validator = QuestionPoolValidator()
        questions = [make_question(f"q{i}") for i in range(POOL_TARGET_TOTAL - 1)]
        questions.append(make_question("q29", question_text=""))
        
        result = validator.validate(questions, raise_on_invalid=False)
        
        assert not result.is_valid
        assert any("empty question text" in e for e in result.errors)
    
    def test_empty_correct_answer_rejected(self):
        """Question with empty answer should fail."""
        validator = QuestionPoolValidator()
        questions = [make_question(f"q{i}") for i in range(POOL_TARGET_TOTAL - 1)]
        questions.append(make_question("q29", correct_answer=""))
        
        result = validator.validate(questions, raise_on_invalid=False)
        
        assert not result.is_valid
        assert any("empty correct_answer" in e for e in result.errors)
    
    def test_radio_without_options_rejected(self):
        """RADIO question without options should fail."""
        validator = QuestionPoolValidator()
        questions = [make_question(f"q{i}") for i in range(POOL_TARGET_TOTAL - 1)]
        questions.append(make_question(
            "q29",
            q_type=QuestionType.RADIO,
            options=None,
        ))
        
        result = validator.validate(questions, raise_on_invalid=False)
        
        assert not result.is_valid
        assert any("requires at least 2 options" in e for e in result.errors)


class TestPoolDistribution:
    """Test distribution validation."""
    
    def test_valid_easy_distribution(self):
        """EASY questions must match distribution spec."""
        validator = QuestionPoolValidator()
        
        # Build pool matching EASY distribution (6 radio + 4 multiple_choice)
        questions = []
        
        # Easy: 6 radio
        for i in range(6):
            questions.append(make_question(f"q_easy_radio_{i}", QuestionType.RADIO))
        
        # Easy: 4 multiple_choice
        for i in range(4):
            questions.append(make_question(
                f"q_easy_mc_{i}",
                QuestionType.MULTIPLE_CHOICE,
            ))
        
        # Fill remaining to 30 with other types (will trigger distribution errors)
        for i in range(20):
            questions.append(make_question(f"q_other_{i}", QuestionType.PROMPT))
        
        result = validator.validate(questions, raise_on_invalid=False)
        
        assert not result.is_valid
        # Check distribution errors exist
        error_text = " ".join(result.errors)
        assert "EASY" in error_text or radio in error_text


class TestDistributionReport:
    """Test distribution report generation."""
    
    def test_report_generates_correctly(self):
        """Distribution report should show correct counts."""
        validator = QuestionPoolValidator()
        
        questions = [
            make_question(f"q{i}", QuestionType.RADIO)
            for i in range(10)
        ] + [
            make_question(f"q{i}", QuestionType.PROMPT)
            for i in range(10, 20)
        ] + [
            make_question(f"q{i}", QuestionType.MULTIPLE_CHOICE)
            for i in range(20, 30)
        ]
        
        report = validator.get_distribution_report(questions)
        
        assert report["total"] == 30
        assert report["by_type"]["radio"] == 10
        assert report["by_type"]["prompt"] == 10
        assert report["by_type"]["multiple_choice"] == 10


class TestRaiseOnInvalid:
    """Test raise_on_invalid behavior."""
    
    def test_raises_on_invalid(self):
        """Should raise ValueError when raise_on_invalid=True."""
        validator = QuestionPoolValidator()
        questions = [make_question(f"q{i}") for i in range(29)]
        
        with pytest.raises(ValueError) as exc_info:
            validator.validate(questions, raise_on_invalid=True)
        
        assert "29 questions" in str(exc_info.value)
    
    def test_no_raise_on_valid(self):
        """Should NOT raise when pool is valid."""
        validator = QuestionPoolValidator()
        questions = [make_question(f"q{i}") for i in range(30)]
        
        # Should not raise
        result = validator.validate(questions, raise_on_invalid=True)
        
        assert result.is_valid


if __name__ == "__main__":
    pytest.main([__file__, "-v"])