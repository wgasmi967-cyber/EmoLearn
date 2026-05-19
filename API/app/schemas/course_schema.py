"""
app/schemas/course_schema.py
────────────────────────────────────────────────────────────
Course metadata schema.

Represents the structured course information extracted from
a document during upload. Stored in Firebase for reference.
────────────────────────────────────────────────────────────
"""

from pydantic import BaseModel, Field
from typing import Optional, List
from datetime import datetime
from enum import Enum

from app.schemas.quiz_schema import Question


class CourseMetadata(BaseModel):
    """
    Course metadata extracted from a document.

    Fields:
      course_id: Unique identifier for the course (same as document_id)
      course_title: Title of the course/document
      course_instructor: Name of instructor/author (if available)
      course_description: Brief description of course content
      course_details: List of key topics or details
      starter_questions: First two starter questions stored with course
      extracted_at: Timestamp of extraction
    """
    
    course_id: str = Field(
        description="Unique identifier (same as document_id) for this course"
    )
    course_title: str = Field(
        description="Title of the course extracted from the document"
    )
    course_instructor: Optional[str] = Field(
        default=None,
        description="Instructor or author name if available in the document"
    )
    course_description: str = Field(
        description="Brief description of the course content"
    )
    course_details: List[str] = Field(
        default_factory=list,
        description="Key topics or details extracted from the document"
    )
    starter_questions: List[Question] = Field(
        default_factory=list,
        description="The first two starter questions stored with the course record."
    )

    class Category(str, Enum):
        SCIENCE = "science"
        ART = "art"
        TECHNOLOGY = "technology"
        LANGUAGE = "language"

    category: Optional[Category] = Field(
        default=None,
        description="High-level course category. One of: science, art, technology, language."
    )
    extracted_at: datetime = Field(
        default_factory=datetime.utcnow,
        description="Timestamp when metadata was extracted"
    )
    
    def to_firestore_dict(self) -> dict:
        """Serialize to Firestore-compatible dict."""
        return {
            "course_id": self.course_id,
            "course_title": self.course_title,
            "course_instructor": self.course_instructor,
            "course_description": self.course_description,
            "course_details": self.course_details,
            "starter_questions": [question.model_dump() for question in self.starter_questions],
            "category": self.category.value if self.category is not None else None,
            "extracted_at": self.extracted_at.isoformat(),
        }

    @classmethod
    def from_firestore_dict(cls, data: dict) -> "CourseMetadata":
        """Deserialize from Firestore dict."""
        starter_qs = [Question(**question) for question in data.get("starter_questions", [])]

        # Parse category if present and valid
        raw_cat = data.get("category")
        cat = None
        if raw_cat in {c.value for c in cls.Category}:
            cat = cls.Category(raw_cat)

        return cls(
            course_id=data.get("course_id", ""),
            course_title=data.get("course_title", ""),
            course_instructor=data.get("course_instructor"),
            course_description=data.get("course_description", ""),
            course_details=data.get("course_details", []),
            starter_questions=starter_qs,
            category=cat,
            extracted_at=datetime.fromisoformat(data.get("extracted_at", datetime.utcnow().isoformat())),
        )