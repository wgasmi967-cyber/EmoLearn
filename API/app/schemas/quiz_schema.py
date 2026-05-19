"""
app/schemas/quiz_schema.py
────────────────────────────────────────────────────────────
Pydantic models that define the exact shape of all data
flowing in and out of the quiz system.

Why Pydantic?
  - Automatic validation (wrong type = clear error, not a crash)
  - Auto-generated OpenAPI docs in FastAPI
  - Serialization to/from JSON

Quiz Structure:
  Quiz
  └── List of Question
        ├── radio          → 4 options, 1 correct
        ├── multiple_choice → multiple correct answers
        ├── prompt         → open-ended, no options
        └── fill_blank     → sentence with ___ to fill
────────────────────────────────────────────────────────────
"""

from pydantic import BaseModel, Field
from typing import List, Optional
from enum import Enum
import uuid


# ── Enums ──────────────────────────────────────────────────────────────────────

class QuestionType(str, Enum):
    """Supported question types in the quiz system."""
    RADIO = "radio"                    # Single correct answer from 4 options
    MULTIPLE_CHOICE = "multiple_choice"  # Multiple correct answers allowed
    PROMPT = "prompt"                  # Open-ended question, no options
    FILL_BLANK = "fill_blank"          # Sentence with ___ to complete


class DifficultyLevel(str, Enum):
    """Quiz difficulty levels passed to the LLM via the prompt."""
    EASY = "easy"
    MEDIUM = "medium"
    HARD = "hard"


# ── Question Schema ─────────────────────────────────────────────────────────────

class Question(BaseModel):
    """
    Represents a single quiz question.

    Each question has a type that determines its structure:
    - radio/multiple_choice: must have options and correct_answer
    - prompt: no options, correct_answer is a model answer
    - fill_blank: question contains ___, correct_answer fills it
    """

    question_id: str = Field(
        default_factory=lambda: str(uuid.uuid4()),
        description="Unique identifier for this question"
    )
    type: QuestionType = Field(
        description="Type of question: radio, multiple_choice, prompt, or fill_blank"
    )
    question: str = Field(
        description="The question text. For fill_blank, contains ___ placeholder."
    )
    options: Optional[List[str]] = Field(
        default=None,
        description="Answer options. Required for radio and multiple_choice. Null for prompt."
    )
    correct_answer: str = Field(
        description=(
            "For radio: the single correct option string. "
            "For multiple_choice: comma-separated correct options. "
            "For prompt: a model answer. "
            "For fill_blank: the word/phrase that fills ___."
        )
    )
    explanation: str = Field(
        description="Why this answer is correct. Helps learners understand the material."
    )
    hint: Optional[str] = Field(
        default=None,
        description=(
            "Type-specific hint to help guide the learner. "
            "For radio/multiple_choice: lists wrong options. "
            "For prompt: a guiding sentence. "
            "For fill_blank: null (too easy)."
        )
    )
    is_last_question: bool = Field(
        default=False,
        description="Marks the final question of a session so the client can end gracefully."
    )


# ── Quiz Schema ─────────────────────────────────────────────────────────────────

class Quiz(BaseModel):
    """
    The complete quiz object returned by the API.
    Contains metadata and the list of generated questions.
    """

    quiz_id: str = Field(
        default_factory=lambda: str(uuid.uuid4()),
        description="Unique identifier for this quiz"
    )
    course_id: str = Field(
        description="ID of the source document this quiz was generated from"
    )
    difficulty: DifficultyLevel = Field(
        description="Difficulty level of this quiz"
    )
    num_questions: int = Field(
        description="Number of questions in this quiz"
    )
    questions: List[Question] = Field(
        description="The list of generated quiz questions"
    )


# ── Document Upload Response ────────────────────────────────────────────────────

class DocumentUploadResponse(BaseModel):
    """Response returned after a PDF is successfully uploaded and indexed."""

    document_id: str = Field(description="Unique ID assigned to the uploaded document")
    filename: str = Field(description="Original filename of the uploaded PDF")
    num_chunks: int = Field(description="Number of text chunks created from this document")
    course_id: str = Field(description="Course ID (same as document_id)")
    course_name: str = Field(description="Extracted course title")
    instructor_name: Optional[str] = Field(description="Extracted course instructor (optional)")
    details: List[str] = Field(description="Extracted course details as a list")
    category: Optional[str] = Field(
        default=None,
        description="High-level course category: science, art, technology, or language",
    )
    starter_questions: List[Question] = Field(
        default_factory=list,
        description="First two starter questions stored in Firebase for the session start."
    )
    assistant_message: str = Field(default="I verified your document. You can start the session now.")
