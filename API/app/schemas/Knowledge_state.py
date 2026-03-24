from pydantic import BaseModel, Field
from typing import Dict, List, Optional


class SessionKnowledgeState(BaseModel):
    user_id: str
    session_id: str

    # Context
    current_course_id: Optional[str] = None
    current_quiz_id: Optional[str] = None
    current_difficulty: str = "medium"

    # RL core
    questions_completed: int = 0
    mastery_estimate: float = 0.5
    recent_accuracy: float = 0.0
    hint_rate_norm: float = 0.0

    # Rolling window
    recent_correct: List[float] = Field(default_factory=list)
    recent_hints: List[float] = Field(default_factory=list)
    recent_attempts: List[float] = Field(default_factory=list)

    # Skills
    skill_correct: Dict[str, int] = Field(default_factory=dict)
    skill_attempts: Dict[str, int] = Field(default_factory=dict)
    skill_accuracy: Dict[str, float] = Field(default_factory=dict)
    weak_skills: List[str] = Field(default_factory=list)
    strong_skills: List[str] = Field(default_factory=list)

    # Points
    total_points_earned: float = 0.0
    total_points_possible: float = 0.0

    # Summary
    courses_studied: List[str] = Field(default_factory=list)
    quizzes_completed: List[str] = Field(default_factory=list)

    # RL vector
    rl_vector: List[float] = Field(default_factory=list)