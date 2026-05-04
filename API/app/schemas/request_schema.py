"""
app/schemas/request_schema.py
────────────────────────────────────────────────────────────
Pydantic models for incoming API request bodies.

These are separate from quiz_schema.py to keep
input validation (requests) separate from
output validation (responses).
────────────────────────────────────────────────────────────
"""

from typing import Optional, List
from pydantic import BaseModel, Field, field_validator
from app.schemas.quiz_schema import DifficultyLevel


class QuizGenerationRequest(BaseModel):
    """
    Request body for POST /quiz/generate

    The client specifies:
    - which document to generate from
    - how hard the quiz should be
    - how many questions to generate
    - preferred question type (optional, for RL adaptation)
    """

    document_id: str = Field(
        description="ID of the previously uploaded document to generate quiz from"
    )
    difficulty: DifficultyLevel = Field(
        default=DifficultyLevel.MEDIUM,
        description="Difficulty level: easy | medium | hard"
    )
    num_questions: int = Field(
        default=5,
        ge=1,    # Must be at least 1
        le=20,   # Maximum 20 questions per request to avoid token overflow
        description="Number of questions to generate (1-20)"
    )
    preferred_type: Optional[str] = Field(
        default=None,
        description="Preferred question type: radio | fill_blank | multiple_choice | prompt"
    )

    @field_validator("num_questions")
    @classmethod
    def validate_num_questions(cls, v: int) -> int:
        """Extra guard to ensure num_questions is in a safe range."""
        if v < 1 or v > 20:
            raise ValueError("num_questions must be between 1 and 20")
        return v

    class Config:
        # Example shown in the auto-generated Swagger docs
        json_schema_extra = {
            "example": {
                "document_id": "abc123",
                "difficulty": "medium",
                "num_questions": 5
            }
        }


class SessionNextRequest(BaseModel):
    """
    Request body for POST /session/next

    Triggers the RL adaptation pipeline:
    1. Build state vector from KS + LSTM + FER
    2. Run policy to get adaptation decision
    3. Execute action (generate question + hint)
    4. Return response

    Args:
        user_id: User identifier
        session_id: Session identifier
        lstm_vector: Current LSTM affect state
        lstm_prev: Previous LSTM state (for delta computation)
        fer_vector: Optional FER emotion vector
        current_quiz_id: Current quiz being taken
    """

    user_id: str = Field(
        description="User identifier"
    )
    session_id: str = Field(
        description="Session identifier"
    )
    document_id: str = Field(
        description="Course document ID (for generating questions from correct course)"
    )
    quiz_id: str = Field(
        description="Quiz session ID (for question registration and tracking)"
    )
    lstm_vector: Optional[dict] = Field(
        default=None,
        description="Current LSTM affect state (4-dim) from affect model"
    )
    lstm_prev: Optional[dict] = Field(
        default=None,
        description="Previous LSTM state for delta computation"
    )
    fer_vector: Optional[dict] = Field(
        default=None,
        description="FER emotion vector if camera available"
    )

    class Config:
        json_schema_extra = {
            "example": {
                "user_id": "user123",
                "session_id": "session456",
                "document_id": "doc789",
                "quiz_id": "quiz-session-2024",
                "lstm_vector": {
                    "CONCENTRATING": 0.3,
                    "BORED": 0.2,
                    "FRUSTRATED": 0.1,
                    "CONFUSED": 0.4
                },
                "lstm_prev": {
                    "CONCENTRATING": 0.25,
                    "BORED": 0.25,
                    "FRUSTRATED": 0.25,
                    "CONFUSED": 0.25
                },
                "fer_vector": {
                    "happy": 0.1,
                    "neutral": 0.6,
                    "confused": 0.3
                }
            }
        }