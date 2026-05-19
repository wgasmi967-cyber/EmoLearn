"""
Flashcard schemas.

Defines the structured contract for course flashcard generation,
including the cached response and the per-user progress payloads.
"""

from __future__ import annotations

from datetime import datetime
from typing import Literal, Optional

from pydantic import BaseModel, Field


FlashcardType = Literal["definition", "true_false", "fill_blank", "application"]


class FlashcardItem(BaseModel):
    id: int = Field(description="Flashcard number in the deck")
    type: FlashcardType = Field(description="Flashcard style")
    front: str = Field(description="Short prompt shown on the front of the card")
    back: str = Field(description="Concise answer shown on the back of the card")
    hint: Optional[str] = Field(default=None, description="Optional short hint")
    difficulty: Literal["easy", "medium", "hard"] = Field(description="Card difficulty")
    emoji: str = Field(description="One emoji for the card")


class FlashcardResponse(BaseModel):
    courseId: str = Field(description="Course identifier")
    title: str = Field(description="Course title")
    generated_at: datetime = Field(alias="generated_at", description="Generation timestamp")
    total_cards: int = Field(alias="total_cards", description="Number of flashcards")
    flashcards: list[FlashcardItem] = Field(default_factory=list)
    estimated_study_time_seconds: int = Field(alias="estimated_study_time_seconds")
    topics_covered: list[str] = Field(alias="topics_covered", default_factory=list)

    class Config:
        populate_by_name = True


class FlashcardStored(FlashcardResponse):
    created_by_user_id: Optional[str] = Field(default=None)
    language: str = Field(default="en")
    difficulty: str = Field(default="medium")


class FlashcardProgressRecord(BaseModel):
    courseId: str = Field(alias="courseId")
    userId: str = Field(alias="userId")
    known_cards: list[int] = Field(alias="knownCards", default_factory=list)
    learning_cards: list[int] = Field(alias="learningCards", default_factory=list)
    session_completed: bool = Field(alias="sessionCompleted", default=False)
    total_cards_reviewed: int = Field(alias="totalCardsReviewed", default=0)
    total_cards: int = Field(alias="totalCards", default=0)
    updated_at: datetime = Field(alias="updated_at", default_factory=datetime.utcnow)

    class Config:
        populate_by_name = True