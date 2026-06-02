"""
PlayerState Schema — Pydantic v2 Model
=======================================
Persistent gamification state for each user.
Stored in Firestore under collection "player_states".

XP/Level:
  - xp_total: total lifetime XP
  - level: current level (1+)
  - xp_current_level: XP earned in current level
  - xp_needed_next: XP required for next level

Streak Tracking:
  - current_streak: consecutive days studied
  - longest_streak: all-time best streak
  - last_login_date: ISO date string of last activity

Study Time:
  - total_study_minutes: cumulative study time

Badge Tracking:
  - unlocked_badges: list of unlocked badge IDs

Content Activity:
  - uploaded_documents_count: documents uploaded
  - completed_courses_count: courses completed (100%)
  - joined_courses_count: courses enrolled in

Performance Counters:
  - consecutive_correct: current streak of correct answers
  - perfect_sessions: sessions with 100% accuracy
  - failed_then_aced_count: recovered from wrong to correct

Leaderboard Stats:
  - monthly_xp: XP earned this month
  - course_xp: map of course_id to XP earned
"""

from pydantic import BaseModel, Field
from typing import Optional
from datetime import date, datetime


XP_PER_LEVEL = 500
LEVEL_MULTIPLIER = 1.5


class BadgeDefinition(BaseModel):
    id: str
    name: str
    description: str
    category: str
    icon: str


class StoreItem(BaseModel):
    id: str
    name: str
    description: str
    price: int
    category: str = "encouragement_pack"
    preview_color: str = "#4CAF50"
    animation_type: str = "pulse"
    equippable: bool = True
    consumable: bool = False
    grant_amount: int = 1
    avatar_preset_id: Optional[str] = None

class CoinEvent(BaseModel):
    event_id: str
    user_id: str
    amount: int
    reason: str
    timestamp: datetime = Field(default_factory=datetime.utcnow)

class PlayerState(BaseModel):
    model_config = {"arbitrary_types_allowed": True}

    user_id: str

    xp_total: int = 0
    level: int = 1
    xp_current_level: int = 0
    xp_needed_next: int = XP_PER_LEVEL

    coin_balance: int = 0
    coin_lifetime_earned: int = 0
    owned_encouragement_pack_ids: list[str] = Field(
        default_factory=lambda: ["classic_coach", "focus_pulse", "streak_sparks", "calm_reset"]
    )
    active_encouragement_pack_id: str = "classic_coach"
    owned_avatar_preset_ids: list[str] = Field(
        default_factory=lambda: ["boy1", "boy2", "girl1", "girl2"]
    )
    extra_hint_credits: int = 0

    current_streak: int = 0
    longest_streak: int = 0
    last_login_date: Optional[str] = None

    total_study_minutes: int = 0
    total_questions_answered: int = 0
    total_correct_answers: int = 0

    unlocked_badges: list[str] = Field(default_factory=list)

    uploaded_documents_count: int = 0
    completed_courses_count: int = 0
    joined_courses_count: int = 0

    consecutive_correct: int = 0
    perfect_sessions: int = 0
    failed_then_aced_count: int = 0
    speed_rounds_completed: int = 0

    monthly_xp: int = 0
    monthly_xp_reset_at: Optional[str] = None
    course_xp: dict[str, int] = Field(default_factory=dict)

    total_flashcard_sessions: int = 0
    total_cards_reviewed: int = 0

    last_answer_correct: Optional[bool] = None
    last_answer_used_hint: bool = False
    last_wrong_answer: dict | None = None
    latest_wrong_tip: dict | None = None

    def to_firestore_dict(self) -> dict:
        return {
            "user_id": self.user_id,
            "xp_total": self.xp_total,
            "level": self.level,
            "xp_current_level": self.xp_current_level,
            "xp_needed_next": self.xp_needed_next,
            "coin_balance": self.coin_balance,
            "coin_lifetime_earned": self.coin_lifetime_earned,
            "owned_encouragement_pack_ids": self.owned_encouragement_pack_ids,
            "active_encouragement_pack_id": self.active_encouragement_pack_id,
            "owned_avatar_preset_ids": self.owned_avatar_preset_ids,
            "extra_hint_credits": self.extra_hint_credits,
            "current_streak": self.current_streak,
            "longest_streak": self.longest_streak,
            "last_login_date": self.last_login_date,
            "total_study_minutes": self.total_study_minutes,
            "total_questions_answered": self.total_questions_answered,
            "total_correct_answers": self.total_correct_answers,
            "unlocked_badges": self.unlocked_badges,
            "uploaded_documents_count": self.uploaded_documents_count,
            "completed_courses_count": self.completed_courses_count,
            "joined_courses_count": self.joined_courses_count,
            "consecutive_correct": self.consecutive_correct,
            "perfect_sessions": self.perfect_sessions,
            "failed_then_aced_count": self.failed_then_aced_count,
            "speed_rounds_completed": self.speed_rounds_completed,
            "monthly_xp": self.monthly_xp,
            "monthly_xp_reset_at": self.monthly_xp_reset_at,
            "course_xp": self.course_xp,
            "total_flashcard_sessions": self.total_flashcard_sessions,
            "total_cards_reviewed": self.total_cards_reviewed,
            "last_answer_correct": self.last_answer_correct,
            "last_answer_used_hint": self.last_answer_used_hint,
            "last_wrong_answer": self.last_wrong_answer,
            "latest_wrong_tip": self.latest_wrong_tip,
        }

    @classmethod
    def from_firestore_dict(cls, data: dict) -> "PlayerState":
        filtered = {k: v for k, v in data.items() if k in cls.model_fields}
        return cls(**filtered)


class XPChange(BaseModel):
    xp_earned: int
    xp_total: int
    level: int
    level_up: bool
    new_badges: list[str] = Field(default_factory=list)


class LeaderboardEntry(BaseModel):
    rank: int
    user_id: str
    xp_total: int
    level: int
    display_name: Optional[str] = None


class LeaderboardResponse(BaseModel):
    entries: list[LeaderboardEntry]
    user_rank: Optional[int] = None
    total_players: int


BADGE_DEFINITIONS: dict[str, BadgeDefinition] = {
    "first_spark": BadgeDefinition(
        id="first_spark",
        name="First Spark",
        description="Start a 3-day streak",
        category="streak",
        icon="🔥",
    ),
    "on_a_roll": BadgeDefinition(
        id="on_a_roll",
        name="On a Roll",
        description="Achieve a 7-day streak",
        category="streak",
        icon="🌟",
    ),
    "week_warrior": BadgeDefinition(
        id="week_warrior",
        name="Week Warrior",
        description="Achieve a 14-day streak",
        category="streak",
        icon="⚔️",
    ),
    "unstoppable": BadgeDefinition(
        id="unstoppable",
        name="Unstoppable",
        description="Achieve a 30-day streak",
        category="streak",
        icon="🚀",
    ),
    "legendary": BadgeDefinition(
        id="legendary",
        name="Legendary",
        description="Achieve a 100-day streak",
        category="streak",
        icon="👑",
    ),
    "curious_mind": BadgeDefinition(
        id="curious_mind",
        name="Curious Mind",
        description="Study for 30 minutes total",
        category="study_time",
        icon="🧠",
    ),
    "deep_diver": BadgeDefinition(
        id="deep_diver",
        name="Deep Diver",
        description="Study for 3 hours total",
        category="study_time",
        icon="🌊",
    ),
    "scholar": BadgeDefinition(
        id="scholar",
        name="Scholar",
        description="Study for 10 hours total",
        category="study_time",
        icon="📚",
    ),
    "academic": BadgeDefinition(
        id="academic",
        name="Academic",
        description="Study for 50 hours total",
        category="study_time",
        icon="🎓",
    ),
    "einstein_mode": BadgeDefinition(
        id="einstein_mode",
        name="Einstein Mode",
        description="Study for 100 hours total",
        category="study_time",
        icon="💡",
    ),
    "quick_learner": BadgeDefinition(
        id="quick_learner",
        name="Quick Learner",
        description="Get 10 consecutive correct answers",
        category="performance",
        icon="⚡",
    ),
    "perfectionist": BadgeDefinition(
        id="perfectionist",
        name="Perfectionist",
        description="Complete 5 perfect sessions (100% accuracy)",
        category="performance",
        icon="💎",
    ),
    "speed_demon": BadgeDefinition(
        id="speed_demon",
        name="Speed Demon",
        description="Complete 10 speed rounds",
        category="performance",
        icon="🏎️",
    ),
    "comeback_kid": BadgeDefinition(
        id="comeback_kid",
        name="Comeback Kid",
        description="Recover from wrong to correct 5 times",
        category="performance",
        icon="🔄",
    ),
    "first_upload": BadgeDefinition(
        id="first_upload",
        name="First Upload",
        description="Upload your first document",
        category="content",
        icon="📄",
    ),
    "librarian": BadgeDefinition(
        id="librarian",
        name="Librarian",
        description="Upload 10 documents",
        category="content",
        icon="📚",
    ),
    "course_crusher": BadgeDefinition(
        id="course_crusher",
        name="Course Crusher",
        description="Complete 5 courses",
        category="content",
        icon="🏆",
    ),
    "collector": BadgeDefinition(
        id="collector",
        name="Collector",
        description="Join 10 courses",
        category="content",
        icon="🎯",
    ),
    "focus_master": BadgeDefinition(
        id="focus_master",
        name="Focus Master",
        description="Maintain strong positive focus in emotion sessions",
        category="performance",
        icon="🧭",
    ),
}
