"""
app/schemas/request_schema.py
────────────────────────────────────────────────────────────
Pydantic models for incoming API request bodies.

These are separate from quiz_schema.py to keep
input validation (requests) separate from
output validation (responses).
────────────────────────────────────────────────────────────
"""

from pydantic import BaseModel, Field, field_validator
from app.schemas.quiz_schema import DifficultyLevel


class QuizGenerationRequest(BaseModel):
    """
    Request body for POST /quiz/generate

    The client specifies:
    - which document to generate from
    - how hard the quiz should be
    - how many questions to generate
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