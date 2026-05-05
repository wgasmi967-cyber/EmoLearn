"""
SessionKnowledgeState Schema — Pydantic v2 Model
=================================================
Represents the knowledge state for a single user session.
Used by knowledge_state_service for Redis persistence and RL vector computation.

RL Vector (4 floats):
  [mastery_estimate, recent_accuracy, hint_rate_norm, questions_completed_norm]
"""

from pydantic import BaseModel, Field, computed_field, model_validator
from typing import Optional

from app.utils.logger import logger


# Constants for RL vector computation
ROLLING_WINDOW_SIZE = 5
MASTERY_EMA_ALPHA = 0.3
WEAK_SKILL_THRESHOLD = 0.4
STRONG_SKILL_THRESHOLD = 0.7
MIN_ATTEMPTS_FOR_SKILL_CLASSIFICATION = 3
QUESTIONS_NORM_DIVISOR = 20.0


class SessionKnowledgeState(BaseModel):
    """
    Knowledge state for a user session.
    
    Fields organized by purpose:
    - IDENTITY: user_id, session_id
    - ACTIVE CONTEXT: current_course_id, current_quiz_id, current_difficulty
    - RL VECTOR SOURCE: questions_completed, mastery_estimate, recent_accuracy, hint_rate_norm
    - ROLLING WINDOW: recent_correct, recent_hints, recent_attempts, recent_attempt_rate
    - SKILL TRACKING: skill_correct, skill_attempts, skill_accuracy, weak_skills, strong_skills
    - POINTS: total_points_earned, total_points_possible
    - SESSION SUMMARY: courses_studied, quizzes_completed
    - RL VECTOR: rl_vector (computed)
    """

    model_config = {"arbitrary_types_allowed": True}

    # ─────────────────────────────────────────────────────────────────────────
    # IDENTITY
    # ─────────────────────────────────────────────────────────────────────────
    user_id: str
    session_id: str
    session_start_timestamp: Optional[str] = None  # ISO timestamp when session started

    # ─────────────────────────────────────────────────────────────────────────
    # ACTIVE CONTEXT (resolved from QuestionRegistry)
    # ─────────────────────────────────────────────────────────────────────────
    current_course_id: str | None = None
    current_quiz_id: str | None = None
    current_difficulty: str = "medium"

    # ─────────────────────────────────────────────────────────────────────────
    # RL VECTOR SOURCE (4 fields that produce rl_vector)
    # ─────────────────────────────────────────────────────────────────────────
    questions_completed: int = 0
    mastery_estimate: float = 0.5
    recent_accuracy: float = 0.5
    hint_rate_norm: float = 0.0

    # ─────────────────────────────────────────────────────────────────────────
    # ROLLING WINDOW (internal, last 5)
    # ─────────────────────────────────────────────────────────────────────────
    recent_correct: list[float] = Field(default_factory=list, max_length=ROLLING_WINDOW_SIZE)
    recent_hints: list[float] = Field(default_factory=list, max_length=ROLLING_WINDOW_SIZE)
    recent_attempts: list[float] = Field(default_factory=list, max_length=ROLLING_WINDOW_SIZE)
    recent_attempt_rate: float = 1.0

    # ─────────────────────────────────────────────────────────────────────────
    # SKILL TRACKING (for RL rule A5 + Global KS flush)
    # ─────────────────────────────────────────────────────────────────────────
    skill_correct: dict[str, int] = Field(default_factory=dict)
    skill_attempts: dict[str, int] = Field(default_factory=dict)
    skill_accuracy: dict[str, float] = Field(default_factory=dict)
    weak_skills: list[str] = Field(default_factory=list)
    strong_skills: list[str] = Field(default_factory=list)

    # ─────────────────────────────────────────────────────────────────────────
    # POINTS (for Global KS flush)
    # ─────────────────────────────────────────────────────────────────────────
    total_points_earned: float = 0.0
    total_points_possible: float = 0.0

    # ─────────────────────────────────────────────────────────────────────────
    # SESSION SUMMARY (for Global KS flush)
    # ─────────────────────────────────────────────────────────────────────────
    courses_studied: list[str] = Field(default_factory=list)
    quizzes_completed: list[str] = Field(default_factory=list)

    # ─────────────────────────────────────────────────────────────────────────
    # GAMIFICATION TRACKING (for PlayerState flush at session end)
    # ─────────────────────────────────────────────────────────────────────────
    session_correct_count: int = 0
    session_first_try_correct: int = 0
    session_consecutive_correct: int = 0
    session_wrong_then_correct: int = 0
    last_answer_was_wrong: bool = False

    # ─────────────────────────────────────────────────────────────────────────
    # RL VECTOR (computed from source fields)
    # ─────────────────────────────────────────────────────────────────────────
    @computed_field
    @property
    def rl_vector(self) -> list[float]:
        """
        Compute 4-dimensional RL vector:
        [mastery_estimate, recent_accuracy, hint_rate_norm, questions_completed_norm]
        """
        questions_completed_norm = min(self.questions_completed / QUESTIONS_NORM_DIVISOR, 1.0)
        
        return [
            round(self.mastery_estimate, 4),
            round(self.recent_accuracy, 4),
            round(self.hint_rate_norm, 4),
            round(questions_completed_norm, 4),
        ]

    # ─────────────────────────────────────────────────────────────────────────
    # Helper methods
    # ─────────────────────────────────────────────────────────────────────────

    def add_to_rolling_window(
        self,
        correct: float,
        hints: float,
        attempts: float,
    ) -> None:
        """
        Add a result to the rolling window, keeping only the last ROLLING_WINDOW_SIZE entries.
        """
        self.recent_correct.append(correct)
        self.recent_hints.append(hints)
        self.recent_attempts.append(attempts)

        # Trim to max size
        if len(self.recent_correct) > ROLLING_WINDOW_SIZE:
            self.recent_correct = self.recent_correct[-ROLLING_WINDOW_SIZE:]
        if len(self.recent_hints) > ROLLING_WINDOW_SIZE:
            self.recent_hints = self.recent_hints[-ROLLING_WINDOW_SIZE:]
        if len(self.recent_attempts) > ROLLING_WINDOW_SIZE:
            self.recent_attempts = self.recent_attempts[-ROLLING_WINDOW_SIZE:]

    def compute_rolling_averages(self) -> None:
        """Recompute recent_accuracy, hint_rate_norm and recent_attempt_rate from rolling window."""
        if self.recent_correct:
            self.recent_accuracy = sum(self.recent_correct) / len(self.recent_correct)
        else:
            self.recent_accuracy = 0.5

        if self.recent_attempts:
            self.recent_attempt_rate = sum(self.recent_attempts) / len(self.recent_attempts)
        else:
            self.recent_attempt_rate = 1.0

        # Compute hint_rate_norm: fraction of hints used in recent rolling window
        if self.recent_attempts:
            total_hints = sum(self.recent_hints)
            total_attempts = sum(self.recent_attempts)
            self.hint_rate_norm = min(total_hints / max(total_attempts, 1), 1.0)
        else:
            self.hint_rate_norm = 0.0

    def update_mastery_ema(self, correct: float) -> None:
        """
        Update mastery estimate using EMA (Exponential Moving Average).
        mastery = alpha * correct + (1 - alpha) * prev_mastery
        """
        self.mastery_estimate = (
            MASTERY_EMA_ALPHA * correct
            + (1 - MASTERY_EMA_ALPHA) * self.mastery_estimate
        )

    def update_skill_stats(self, skill: str, correct: bool) -> None:
        """Update per-skill accuracy counters and classify weak/strong skills."""
        self.skill_attempts[skill] = self.skill_attempts.get(skill, 0) + 1
        if correct:
            self.skill_correct[skill] = self.skill_correct.get(skill, 0) + 1

        attempts = self.skill_attempts.get(skill, 0)
        if attempts > 0:
            correct_count = self.skill_correct.get(skill, 0)
            self.skill_accuracy[skill] = correct_count / attempts

        # Re-classify skills if minimum attempts threshold met
        self._classify_skills()

    def _classify_skills(self) -> None:
        """Classify skills as weak or strong based on accuracy thresholds."""
        weak: list[str] = []
        strong: list[str] = []

        for skill, accuracy in self.skill_accuracy.items():
            attempts = self.skill_attempts.get(skill, 0)
            if attempts < MIN_ATTEMPTS_FOR_SKILL_CLASSIFICATION:
                continue

            if accuracy < WEAK_SKILL_THRESHOLD:
                weak.append(skill)
            elif accuracy > STRONG_SKILL_THRESHOLD:
                strong.append(skill)

        self.weak_skills = weak
        self.strong_skills = strong

    def compute_points(
        self,
        difficulty: str,
        hint_count: int,
        correct: bool,
    ) -> float:
        """
        Compute points earned for a question.
        Base points: hard=10, medium=7, easy=4
        Hint penalty: -1 per hint (min 0 earned)
        """
        base_points = {"hard": 10, "medium": 7, "easy": 4}.get(difficulty, 7)
        hint_penalty = hint_count
        earned = max(0, base_points - hint_penalty)
        
        # Update totals
        self.total_points_possible += base_points
        if correct:
            self.total_points_earned += earned
        
        return earned

    def to_redis_dict(self) -> dict:
        """Serialize to dict for Redis storage (excluding computed fields)."""
        return {
            "user_id": self.user_id,
            "session_id": self.session_id,
            "session_start_timestamp": self.session_start_timestamp,
            "current_course_id": self.current_course_id,
            "current_quiz_id": self.current_quiz_id,
            "current_difficulty": self.current_difficulty,
            "questions_completed": self.questions_completed,
            "mastery_estimate": self.mastery_estimate,
            "recent_accuracy": self.recent_accuracy,
            "hint_rate_norm": self.hint_rate_norm,
            "recent_correct": self.recent_correct,
            "recent_hints": self.recent_hints,
            "recent_attempts": self.recent_attempts,
            "recent_attempt_rate": self.recent_attempt_rate,
            "skill_correct": self.skill_correct,
            "skill_attempts": self.skill_attempts,
            "skill_accuracy": self.skill_accuracy,
            "weak_skills": self.weak_skills,
            "strong_skills": self.strong_skills,
            "total_points_earned": self.total_points_earned,
            "total_points_possible": self.total_points_possible,
            "courses_studied": self.courses_studied,
            "quizzes_completed": self.quizzes_completed,
            "session_correct_count": self.session_correct_count,
            "session_first_try_correct": self.session_first_try_correct,
            "session_consecutive_correct": self.session_consecutive_correct,
            "session_wrong_then_correct": self.session_wrong_then_correct,
            "last_answer_was_wrong": self.last_answer_was_wrong,
            # rl_vector is computed, not stored
        }

    @classmethod
    def from_redis_dict(cls, data: dict) -> "SessionKnowledgeState":
        """Deserialize from Redis dict, computing rl_vector."""
        return cls(**data)
