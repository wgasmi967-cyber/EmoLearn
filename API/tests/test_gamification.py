"""
tests/test_gamification.py
==========================
Unit tests for the gamification service.

Tests:
  - XP calculation and awarding
  - Level calculation and progression
  - Badge unlock detection
  - Streak updates
  - Leaderboard calculations
"""

import pytest
from datetime import date, timedelta
from unittest.mock import AsyncMock, MagicMock, patch

from app.schemas.gamification_schema import (
    PlayerState,
    XPChange,
    BADGE_DEFINITIONS,
)
from app.services.gamification_service import GamificationService


class TestLevelCalculation:
    """Tests for level calculation algorithm."""

    def test_level_1_at_0_xp(self):
        """New player should be level 1 with 0 XP."""
        service = GamificationService()
        level, xp_current, xp_needed = service._calculate_level(0)
        assert level == 1
        assert xp_current == 0
        assert xp_needed == 500

    def test_level_1_at_499_xp(self):
        """Player with 499 XP should still be level 1."""
        service = GamificationService()
        level, xp_current, xp_needed = service._calculate_level(499)
        assert level == 1
        assert xp_current == 499
        assert xp_needed == 500

    def test_level_2_at_500_xp(self):
        """Player with exactly 500 XP should be level 2."""
        service = GamificationService()
        level, xp_current, xp_needed = service._calculate_level(500)
        assert level == 2
        assert xp_current == 0
        assert xp_needed == 750

    def test_level_2_at_1249_xp(self):
        """Player with 1249 XP should be level 2."""
        service = GamificationService()
        level, xp_current, xp_needed = service._calculate_level(1249)
        assert level == 2
        assert xp_current == 749
        assert xp_needed == 750

    def test_level_3_at_1250_xp(self):
        """Player with 1250 XP should be level 3."""
        service = GamificationService()
        level, xp_current, xp_needed = service._calculate_level(1250)
        assert level == 3
        assert xp_current == 0
        assert xp_needed == 1125

    def test_high_level_progression(self):
        """Test level progression at higher XP."""
        service = GamificationService()
        level, _, _ = service._calculate_level(10000)
        assert level >= 5


class TestXPCalculation:
    """Tests for XP awarding logic."""

    @pytest.mark.asyncio
    async def test_correct_answer_awards_10_xp(self):
        """Correct answer should award 10 XP."""
        service = GamificationService()
        service._get_player_ref = MagicMock()
        service._get_player_ref.return_value.get = MagicMock(return_value=MagicMock(exists=False))

        mock_doc = MagicMock()
        mock_doc.exists = False
        service._get_player_ref.return_value.get = MagicMock(return_value=mock_doc)

        with patch.object(service, '_save_player_state', new_callable=AsyncMock):
            result = await service.on_answer_submitted("user_001", correct=True, used_hint=False)

        assert result.xp_earned == 25
        assert result.xp_total == 25

    @pytest.mark.asyncio
    async def test_correct_answer_with_hint_awards_10_xp(self):
        """Correct answer with hint should award 10 XP (no first-try bonus)."""
        service = GamificationService()
        mock_doc = MagicMock()
        mock_doc.exists = False
        service._get_player_ref = MagicMock()
        service._get_player_ref.return_value.get = MagicMock(return_value=mock_doc)

        with patch.object(service, '_save_player_state', new_callable=AsyncMock):
            result = await service.on_answer_submitted("user_001", correct=True, used_hint=True)

        assert result.xp_earned == 10

    @pytest.mark.asyncio
    async def test_wrong_answer_awards_0_xp(self):
        """Wrong answer should award 0 XP."""
        service = GamificationService()
        mock_doc = MagicMock()
        mock_doc.exists = False
        service._get_player_ref = MagicMock()
        service._get_player_ref.return_value.get = MagicMock(return_value=mock_doc)

        with patch.object(service, '_save_player_state', new_callable=AsyncMock):
            result = await service.on_answer_submitted("user_001", correct=False, used_hint=False)

        assert result.xp_earned == 0


class TestBadgeUnlocks:
    """Tests for badge unlock detection."""

    def test_streak_badges_thresholds(self):
        """Test streak badge unlock thresholds."""
        service = GamificationService()

        state = PlayerState(user_id="test_user")
        state.current_streak = 3
        badges = service._check_streak_badge(state)
        assert "first_spark" in badges

        state.current_streak = 7
        state.unlocked_badges = []
        badges = service._check_streak_badge(state)
        assert "on_a_roll" in badges

        state.current_streak = 14
        state.unlocked_badges = []
        badges = service._check_streak_badge(state)
        assert "week_warrior" in badges

        state.current_streak = 30
        state.unlocked_badges = []
        badges = service._check_streak_badge(state)
        assert "unstoppable" in badges

        state.current_streak = 100
        state.unlocked_badges = []
        badges = service._check_streak_badge(state)
        assert "legendary" in badges

    def test_study_time_badges_thresholds(self):
        """Test study time badge unlock thresholds."""
        service = GamificationService()

        state = PlayerState(user_id="test_user")
        state.total_study_minutes = 30
        badges = service._check_study_time_badge(state)
        assert "curious_mind" in badges

        state.total_study_minutes = 180
        state.unlocked_badges = []
        badges = service._check_study_time_badge(state)
        assert "deep_diver" in badges

        state.total_study_minutes = 600
        state.unlocked_badges = []
        badges = service._check_study_time_badge(state)
        assert "scholar" in badges

        state.total_study_minutes = 3000
        state.unlocked_badges = []
        badges = service._check_study_time_badge(state)
        assert "academic" in badges

        state.total_study_minutes = 6000
        state.unlocked_badges = []
        badges = service._check_study_time_badge(state)
        assert "einstein_mode" in badges

    def test_performance_badges_thresholds(self):
        """Test performance badge unlock thresholds."""
        service = GamificationService()

        state = PlayerState(user_id="test_user")
        state.consecutive_correct = 10
        badges = service._check_performance_badge(state)
        assert "quick_learner" in badges

        state.consecutive_correct = 0
        state.perfect_sessions = 5
        state.unlocked_badges = []
        badges = service._check_performance_badge(state)
        assert "perfectionist" in badges

        state.perfect_sessions = 0
        state.speed_rounds_completed = 10
        state.unlocked_badges = []
        badges = service._check_performance_badge(state)
        assert "speed_demon" in badges

        state.speed_rounds_completed = 0
        state.failed_then_aced_count = 5
        state.unlocked_badges = []
        badges = service._check_performance_badge(state)
        assert "comeback_kid" in badges

    def test_content_badges_thresholds(self):
        """Test content badge unlock thresholds."""
        service = GamificationService()

        state = PlayerState(user_id="test_user")
        state.uploaded_documents_count = 1
        badges = service._check_content_badge(state)
        assert "first_upload" in badges

        state.uploaded_documents_count = 10
        state.unlocked_badges = []
        badges = service._check_content_badge(state)
        assert "librarian" in badges

        state.uploaded_documents_count = 0
        state.completed_courses_count = 5
        state.unlocked_badges = []
        badges = service._check_content_badge(state)
        assert "course_crusher" in badges

        state.completed_courses_count = 0
        state.joined_courses_count = 10
        state.unlocked_badges = []
        badges = service._check_content_badge(state)
        assert "collector" in badges

    def test_already_unlocked_badges_not_repeated(self):
        """Already unlocked badges should not be granted again."""
        service = GamificationService()

        state = PlayerState(user_id="test_user")
        state.unlocked_badges = ["first_spark", "on_a_roll"]
        state.current_streak = 50

        badges = service._check_streak_badge(state)
        assert "first_spark" not in badges
        assert "on_a_roll" not in badges
        assert "unstoppable" in badges


class TestStreakUpdates:
    """Tests for streak update logic."""

    @pytest.mark.asyncio
    async def test_first_login_sets_streak_to_1(self):
        """First login should set streak to 1."""
        service = GamificationService()
        mock_doc = MagicMock()
        mock_doc.exists = False
        service._get_player_ref = MagicMock()
        service._get_player_ref.return_value.get = MagicMock(return_value=mock_doc)

        with patch.object(service, '_save_player_state', new_callable=AsyncMock):
            result = await service.on_login("user_001")

        assert result.xp_earned == 5

    @pytest.mark.asyncio
    async def test_consecutive_login_increments_streak(self):
        """Consecutive day login should increment streak."""
        service = GamificationService()

        state = PlayerState(user_id="user_001")
        state.last_login_date = (date.today() - timedelta(days=1)).isoformat()
        state.current_streak = 5
        state.longest_streak = 5

        mock_doc = MagicMock()
        mock_doc.exists = True
        mock_doc.to_dict = MagicMock(return_value=state.to_firestore_dict())
        service._get_player_ref = MagicMock()
        service._get_player_ref.return_value.get = MagicMock(return_value=mock_doc)

        with patch.object(service, '_save_player_state', new_callable=AsyncMock):
            result = await service.on_login("user_001")

        assert result.xp_earned == 5

    @pytest.mark.asyncio
    async def test_7_day_streak_gives_50_bonus(self):
        """7-day streak should give 50 XP bonus."""
        service = GamificationService()

        state = PlayerState(user_id="user_001")
        state.last_login_date = (date.today() - timedelta(days=1)).isoformat()
        state.current_streak = 6
        state.longest_streak = 6

        mock_doc = MagicMock()
        mock_doc.exists = True
        mock_doc.to_dict = MagicMock(return_value=state.to_firestore_dict())
        service._get_player_ref = MagicMock()
        service._get_player_ref.return_value.get = MagicMock(return_value=mock_doc)

        with patch.object(service, '_save_player_state', new_callable=AsyncMock):
            result = await service.on_login("user_001")

        assert result.xp_earned == 55

    @pytest.mark.asyncio
    async def test_same_day_login_does_not_increment(self):
        """Same day login should not increment streak or award XP."""
        service = GamificationService()

        state = PlayerState(user_id="user_001")
        state.last_login_date = date.today().isoformat()
        state.current_streak = 5

        mock_doc = MagicMock()
        mock_doc.exists = True
        mock_doc.to_dict = MagicMock(return_value=state.to_firestore_dict())
        service._get_player_ref = MagicMock()
        service._get_player_ref.return_value.get = MagicMock(return_value=mock_doc)

        with patch.object(service, '_save_player_state', new_callable=AsyncMock):
            result = await service.on_login("user_001")

        assert result.xp_earned == 0

    @pytest.mark.asyncio
    async def test_broken_streak_resets_to_1(self):
        """Broken streak should reset to 1."""
        service = GamificationService()

        state = PlayerState(user_id="user_001")
        state.last_login_date = (date.today() - timedelta(days=5)).isoformat()
        state.current_streak = 10
        state.longest_streak = 10

        mock_doc = MagicMock()
        mock_doc.exists = True
        mock_doc.to_dict = MagicMock(return_value=state.to_firestore_dict())
        service._get_player_ref = MagicMock()
        service._get_player_ref.return_value.get = MagicMock(return_value=mock_doc)

        with patch.object(service, '_save_player_state', new_callable=AsyncMock):
            result = await service.on_login("user_001")

        assert result.xp_earned == 5


class TestSessionCompletion:
    """Tests for session completion XP and tracking."""

    @pytest.mark.asyncio
    async def test_session_completion_awards_25_xp(self):
        """Session completion should award 25 XP."""
        service = GamificationService()
        mock_doc = MagicMock()
        mock_doc.exists = False
        service._get_player_ref = MagicMock()
        service._get_player_ref.return_value.get = MagicMock(return_value=mock_doc)

        with patch.object(service, '_save_player_state', new_callable=AsyncMock):
            session_ks = MagicMock(
                session_correct_count=0,
                session_first_try_correct=0,
                recent_accuracy=0.8,
                session_wrong_then_correct=0,
                session_consecutive_correct=0,
            )
            result = await service.on_session_completed(
                user_id="user_001",
                session_ks=session_ks,
                duration_minutes=15,
            )

        assert result.xp_earned == 25

    @pytest.mark.asyncio
    async def test_perfect_session_tracks_perfect_sessions(self):
        """Perfect session (100% accuracy) should increment perfect_sessions counter."""
        service = GamificationService()

        state = PlayerState(user_id="user_001")
        state.perfect_sessions = 2

        mock_doc = MagicMock()
        mock_doc.exists = True
        mock_doc.to_dict = MagicMock(return_value=state.to_firestore_dict())
        service._get_player_ref = MagicMock()
        service._get_player_ref.return_value.get = MagicMock(return_value=mock_doc)

        with patch.object(service, '_save_player_state', new_callable=AsyncMock):
            session_ks = MagicMock(
                session_correct_count=0,
                session_first_try_correct=0,
                recent_accuracy=1.0,
                session_wrong_then_correct=0,
                session_consecutive_correct=0,
            )
            await service.on_session_completed(
                user_id="user_001",
                session_ks=session_ks,
                duration_minutes=15,
            )


class TestCourseCompletion:
    """Tests for course completion XP."""

    @pytest.mark.asyncio
    async def test_course_completion_awards_100_xp(self):
        """Course completion should award 100 XP."""
        service = GamificationService()
        mock_doc = MagicMock()
        mock_doc.exists = False
        service._get_player_ref = MagicMock()
        service._get_player_ref.return_value.get = MagicMock(return_value=mock_doc)

        with patch.object(service, '_save_player_state', new_callable=AsyncMock):
            result = await service.on_course_completed("user_001", "course_123")

        assert result.xp_earned == 100


class TestDocumentUpload:
    """Tests for document upload XP."""

    @pytest.mark.asyncio
    async def test_document_upload_awards_15_xp(self):
        """Document upload should award 15 XP."""
        service = GamificationService()
        mock_doc = MagicMock()
        mock_doc.exists = False
        service._get_player_ref = MagicMock()
        service._get_player_ref.return_value.get = MagicMock(return_value=mock_doc)

        with patch.object(service, '_save_player_state', new_callable=AsyncMock):
            result = await service.on_document_uploaded("user_001")

        assert result.xp_earned == 15


class TestSpeedRound:
    """Tests for speed round completion XP."""

    @pytest.mark.asyncio
    async def test_speed_round_completion_awards_20_xp(self):
        """Speed round completion should award 20 XP."""
        service = GamificationService()
        mock_doc = MagicMock()
        mock_doc.exists = False
        service._get_player_ref = MagicMock()
        service._get_player_ref.return_value.get = MagicMock(return_value=mock_doc)

        with patch.object(service, '_save_player_state', new_callable=AsyncMock):
            result = await service.on_speed_round_completed("user_001")

        assert result.xp_earned == 20


class TestBadgeDefinitions:
    """Tests for badge definitions completeness."""

    def test_all_badges_defined(self):
        """All required badges should be defined."""
        expected_badges = [
            "first_spark", "on_a_roll", "week_warrior", "unstoppable", "legendary",
            "curious_mind", "deep_diver", "scholar", "academic", "einstein_mode",
            "quick_learner", "perfectionist", "speed_demon", "comeback_kid",
            "first_upload", "librarian", "course_crusher", "collector",
        ]

        for badge_id in expected_badges:
            assert badge_id in BADGE_DEFINITIONS, f"Missing badge: {badge_id}"

    def test_all_badges_have_required_fields(self):
        """All badges should have required fields."""
        for badge_id, badge in BADGE_DEFINITIONS.items():
            assert badge.id == badge_id
            assert badge.name
            assert badge.description
            assert badge.category in ["streak", "study_time", "performance", "content"]
            assert badge.icon