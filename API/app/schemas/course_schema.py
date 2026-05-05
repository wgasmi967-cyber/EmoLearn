"""
app/schemas/course_schema.py
────────────────────────────────────────────────────────────────────────────
Course metadata schema.
────────────────────────────────────────────────────────────────────────────
"""

from pydantic import BaseModel, Field
from typing import Optional, List
from datetime import datetime

from app.schemas.quiz_schema import Question


class CourseMetadata(BaseModel):
    """Course metadata extracted from document."""
    
    course_id: str
    course_title: str
    course_instructor: Optional[str] = None
    course_description: str
    course_details: List[str] = Field(default_factory=list)
    question_pool: List[Question] = Field(default_factory=list)
    extracted_at: datetime = Field(default_factory=datetime.utcnow)
    
    def to_firestore_dict(self) -> dict:
        return {
            "course_id": self.course_id,
            "course_title": self.course_title,
            "course_instructor": self.course_instructor,
            "course_description": self.course_description,
            "course_details": self.course_details,
            "question_pool": [q.model_dump() for q in self.question_pool],
            "extracted_at": self.extracted_at.isoformat(),
        }
    
    @classmethod
    def from_firestore_dict(cls, data: dict) -> "CourseMetadata":
        return cls(
            course_id=data.get("course_id", ""),
            course_title=data.get("course_title", ""),
            course_instructor=data.get("course_instructor"),
            course_description=data.get("course_description", ""),
            course_details=data.get("course_details", []),
            question_pool=[Question(**q) for q in data.get("question_pool", [])],
            extracted_at=datetime.fromisoformat(data.get("extracted_at", datetime.utcnow().isoformat())),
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
            "starter_questions": [
                question.model_dump() for question in self.starter_questions
            ],
            "extracted_at": self.extracted_at.isoformat(),
        }
    
    @classmethod
    def from_firestore_dict(cls, data: dict) -> "CourseMetadata":
        """Deserialize from Firestore dict."""
        return cls(
            course_id=data.get("course_id", ""),
            course_title=data.get("course_title", ""),
            course_instructor=data.get("course_instructor"),
            course_description=data.get("course_description", ""),
            course_details=data.get("course_details", []),
            starter_questions=[
                Question(**question)
                for question in data.get("starter_questions", [])
            ],
            extracted_at=datetime.fromisoformat(data.get("extracted_at", datetime.utcnow().isoformat())),
        )
