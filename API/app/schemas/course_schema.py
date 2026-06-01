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

    @classmethod
    def parse_category(cls, raw_value: Optional[str]) -> Optional["CourseMetadata.Category"]:
        normalized = (raw_value or "").strip().lower()
        if not normalized:
            return None

        def contains_keyword(text: str, keyword: str) -> bool:
            import re

            escaped = re.escape(keyword.lower())
            pattern = re.compile(rf"(^|[^a-z0-9]){escaped}([^a-z0-9]|$)")
            return pattern.search(text) is not None

        for keyword in ["language", "english", "french", "francais", "français", "arabic", "spanish", "grammar", "translation"]:
            if contains_keyword(normalized, keyword):
                return cls.Category.LANGUAGE

        for keyword in ["science", "math", "mathematics", "physics", "chemistry", "biology", "statistics", "algebra", "calculus", "geometry"]:
            if contains_keyword(normalized, keyword):
                return cls.Category.SCIENCE

        for keyword in ["art", "arts", "design", "drawing", "painting", "music", "creative", "photography", "illustration"]:
            if contains_keyword(normalized, keyword):
                return cls.Category.ART

        for keyword in ["technology", "tech", "computer", "programming", "coding", "software", "web", "mobile", "ai", "data"]:
            if contains_keyword(normalized, keyword):
                return cls.Category.TECHNOLOGY

        return None

    @classmethod
    def infer_category(
        cls,
        course_title: str = "",
        course_description: str = "",
        course_details: Optional[List[str]] = None,
    ) -> "CourseMetadata.Category":
        title_text = (course_title or "").lower()
        body_text = " ".join(
            [
                course_title or "",
                course_description or "",
                *[str(detail or "") for detail in (course_details or [])],
            ]
        ).lower()

        scores = {
            cls.Category.LANGUAGE: 0,
            cls.Category.SCIENCE: 0,
            cls.Category.ART: 0,
            cls.Category.TECHNOLOGY: 0,
        }

        def contains_keyword(text: str, keyword: str) -> bool:
            import re

            escaped = re.escape(keyword.lower())
            pattern = re.compile(rf"(^|[^a-z0-9]){escaped}([^a-z0-9]|$)")
            return pattern.search(text) is not None

        def score(category: "CourseMetadata.Category", keywords: List[str], title_weight: int, body_weight: int) -> None:
            for keyword in keywords:
                if contains_keyword(title_text, keyword):
                    scores[category] += title_weight
                if contains_keyword(body_text, keyword):
                    scores[category] += body_weight

        score(
            cls.Category.LANGUAGE,
            [
                "language",
                "english",
                "french",
                "francais",
                "français",
                "arabic",
                "spanish",
                "german",
                "italian",
                "grammar",
                "vocabulary",
                "reading",
                "writing",
                "speaking",
                "pronunciation",
                "translation",
                "literature",
                "essay",
                "communication",
            ],
            title_weight=4,
            body_weight=2,
        )
        score(
            cls.Category.SCIENCE,
            [
                "science",
                "math",
                "mathematics",
                "algebra",
                "geometry",
                "calculus",
                "statistics",
                "physics",
                "chemistry",
                "biology",
                "astronomy",
                "equation",
                "formula",
                "theorem",
                "experiment",
                "molecule",
                "cell",
                "lab",
            ],
            title_weight=4,
            body_weight=2,
        )
        score(
            cls.Category.ART,
            [
                "art",
                "arts",
                "drawing",
                "painting",
                "design",
                "creative",
                "music",
                "guitar",
                "piano",
                "dance",
                "photography",
                "illustration",
                "sketch",
                "fashion",
                "animation",
                "theater",
                "theatre",
                "film",
            ],
            title_weight=4,
            body_weight=2,
        )
        score(
            cls.Category.TECHNOLOGY,
            [
                "technology",
                "tech",
                "computer",
                "programming",
                "coding",
                "software",
                "developer",
                "algorithm",
                "database",
                "network",
                "cybersecurity",
                "cloud",
                "machine learning",
                "artificial intelligence",
                "ai",
                "data",
                "flutter",
                "react",
                "javascript",
                "python",
                "mobile",
                "web",
                "app",
                "ui",
                "ux",
            ],
            title_weight=4,
            body_weight=2,
        )

        best_category = max(scores, key=scores.get)
        if scores[best_category] > 0:
            return best_category

        return cls.Category.TECHNOLOGY
    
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
        cat = cls.parse_category(raw_cat) or cls.infer_category(
            course_title=data.get("course_title", ""),
            course_description=data.get("course_description", ""),
            course_details=data.get("course_details", []),
        )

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
