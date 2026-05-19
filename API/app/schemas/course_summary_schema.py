"""
app/schemas/course_summary_schema.py
────────────────────────────────────────────────────────────
Course summary / cheatsheet schema.

Defines the exact response contract used by the summary endpoint.
────────────────────────────────────────────────────────────
"""

from __future__ import annotations

from datetime import datetime
from typing import List, Optional

from pydantic import BaseModel, ConfigDict, Field


class SummaryConcept(BaseModel):
    term: str = Field(description="Concept term")
    definition: str = Field(description="Short definition")


class SummaryFormulaOrSyntax(BaseModel):
    label: str = Field(description="Label for formula or syntax")
    value: str = Field(description="Formula, code, or pattern")


class SummaryCheatsheet(BaseModel):
    key_concepts: List[SummaryConcept] = Field(default_factory=list)
    must_know_rules: List[str] = Field(default_factory=list)
    quick_tips: List[str] = Field(default_factory=list)
    key_formula_or_syntax: List[SummaryFormulaOrSyntax] = Field(default_factory=list)
    takeaway: str = Field(default="")


class CourseSummaryResponse(BaseModel):
    model_config = ConfigDict(populate_by_name=True, extra="ignore")

    course_id: str = Field(alias="courseId")
    title: str
    emoji: str
    generated_at: datetime
    cheatsheet: SummaryCheatsheet
    difficulty_color: str
    estimated_read_time_seconds: int
    sections_covered: List[str]


class CourseSummaryStored(CourseSummaryResponse):
    created_by_user_id: Optional[str] = None
