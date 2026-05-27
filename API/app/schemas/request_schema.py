"""
app/schemas/request_schema.py
────────────────────────────────────────────────────────────
Pydantic models for incoming API request bodies.

These are separate from quiz_schema.py to keep
input validation (requests) separate from
output validation (responses).
────────────────────────────────────────────────────────────
"""

from typing import Optional, List, Literal
from pydantic import BaseModel, Field, field_validator
from app.schemas.quiz_schema import DifficultyLevel


class QuizGenerationRequest(BaseModel):
    """
    Legacy request body for older quiz-generation flows.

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
    Legacy request body for the old POST /session/next flow.

    The current API uses GET /session/next with query parameters instead.

    Args:
        user_id: User identifier
        session_id: Session identifier
        document_id: Course document ID
        quiz_id: Session quiz ID used to fetch prepared questions
        lstm_vector: Optional affect vector for compatibility with older clients
        lstm_prev: Previous LSTM state for delta computation
        fer_vector: Optional FER emotion vector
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


class SessionStartRequest(BaseModel):
    """
    Request body for POST /session/start.

    This initializes the learner session context when a course is selected.
    It binds the learner to the selected course and sets up the knowledge state.
    """

    user_id: str = Field(description="User identifier")
    session_id: str = Field(description="Session identifier")
    course_id: str = Field(description="Selected course ID")
    quiz_id: Optional[str] = Field(
        default=None,
        description="Quiz session ID used for prepared-question lookup",
    )
    course_title: Optional[str] = Field(
        default=None,
        description="Optional fallback course title when Firebase metadata is unavailable",
    )
    course_description: Optional[str] = Field(
        default=None,
        description="Optional fallback course description when Firebase metadata is unavailable",
    )
    course_details: List[str] = Field(
        default_factory=list,
        description="Optional fallback course details when Firebase metadata is unavailable",
    )

    class Config:
        json_schema_extra = {
            "example": {
                "user_id": "user123",
                "session_id": "session456",
                "course_id": "doc789",
                "quiz_id": "quiz-session-2024",
            }
        }


class CourseSummaryRequest(BaseModel):
    """Request body for POST /api/courses/{course_id}/summary."""

    course_id: str = Field(alias="courseId", description="Course identifier")
    user_id: str = Field(alias="userId", description="Requesting user identifier")
    language: Literal["en", "fr", "ar"] = Field(
        default="en",
        description="Summary language",
    )
    force_regenerate: bool = Field(
        default=False,
        alias="forceRegenerate",
        description="Force regeneration even if cached summary exists",
    )

    class Config:
        populate_by_name = True
        json_schema_extra = {
            "example": {
                "courseId": "doc789",
                "userId": "user123",
                "language": "en",
                "forceRegenerate": False,
            }
        }


class FlashcardRequest(BaseModel):
    """Request body for POST /api/courses/{course_id}/flashcards."""

    course_id: str = Field(alias="courseId", description="Course identifier")
    user_id: str = Field(alias="userId", description="Requesting user identifier")
    language: Literal["en", "fr", "ar"] = Field(
        default="en",
        description="Flashcard language",
    )
    difficulty: Literal["easy", "medium", "hard"] = Field(
        default="medium",
        description="Flashcard difficulty",
    )
    force_regenerate: bool = Field(
        default=False,
        alias="forceRegenerate",
        description="Force regeneration even if cached flashcards exist",
    )

    class Config:
        populate_by_name = True
        json_schema_extra = {
            "example": {
                "courseId": "doc789",
                "userId": "user123",
                "language": "en",
                "difficulty": "medium",
                "forceRegenerate": False,
            }
        }


class FlashcardProgressRequest(BaseModel):
    """Request body for storing flashcard session progress."""

    course_id: str = Field(alias="courseId", description="Course identifier")
    user_id: str = Field(alias="userId", description="Requesting user identifier")
    known_cards: List[int] = Field(default_factory=list, alias="knownCards")
    learning_cards: List[int] = Field(default_factory=list, alias="learningCards")
    session_completed: bool = Field(default=False, alias="sessionCompleted")
    total_cards_reviewed: int = Field(default=0, alias="totalCardsReviewed")
    total_cards: int = Field(default=0, alias="totalCards")

    class Config:
        populate_by_name = True
        json_schema_extra = {
            "example": {
                "courseId": "doc789",
                "userId": "user123",
                "knownCards": [1, 2, 3],
                "learningCards": [4],
                "sessionCompleted": False,
                "totalCardsReviewed": 4,
                "totalCards": 12,
            }
        }


class ClassroomPdfActionRequest(BaseModel):
    """Request body for classroom PDF flashcard/summary generation."""

    user_id: str = Field(alias="userId", description="Requesting user identifier")
    force_regenerate: bool = Field(
        default=False,
        alias="force_regenerate",
        description="Force regeneration even if cached content exists",
    )
    course_title: Optional[str] = Field(default=None, alias="courseTitle")
    course_description: Optional[str] = Field(default=None, alias="courseDescription")
    course_details: List[str] = Field(default_factory=list, alias="courseDetails")

    class Config:
        populate_by_name = True
