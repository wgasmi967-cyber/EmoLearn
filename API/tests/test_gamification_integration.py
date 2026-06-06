"""
tests/test_gamification_integration.py
======================================
Integration tests for gamification service with external systems.

Tests:
  - Session completion updates PlayerState correctly
  - Document upload updates PlayerState correctly
  - Course completion awards XP correctly
  - Login streak logic works across multiple days
  - Badge unlocks persist correctly
"""

import pytest
from datetime import date, timedelta
from unittest.mock import AsyncMock, MagicMock, patch

from app.schemas.gamification_schema import PlayerState
from app.services.gamification_service import GamificationService


def create_mock_player_ref(state: PlayerState):
    """Create a mock Firestore document reference."""
    mock_ref = MagicMock()

    mock_doc = MagicMock()
    if state.user_id:
        mock_doc.exists = True
        mock_doc.to_dict = MagicMock(return_value=state.to_firestore_dict())
    else:
        mock_doc.exists = False

    mock_ref.get = MagicMock(return_value=mock_doc)
    mock_ref.set = MagicMock()

    return mock_ref


class TestSessionCompletionIntegration:
    """Integration tests for session completion."""

    @pytest.mark.asyncio
    async def test_session_completion_updates_all_tracking_fields(self):
        """Session completion should update XP, study time, course XP."""
        service = GamificationService()

        initial_state = PlayerState(user_id="test_user")
        service._get_player_ref = MagicMock(return_value=create_mock_player_ref(initial_state))

        with patch.object(service, '_save_player_state', new_callable=AsyncMock) as mock_save:
            session_ks = MagicMock(
                session_correct_count=0,
                session_first_try_correct=0,
                recent_accuracy=0.8,
                session_wrong_then_correct=0,
                session_consecutive_correct=0,
            )
            result = await service.on_session_completed(
                user_id="test_user",
                session_ks=session_ks,
                duration_minutes=15,
                course_id="course_abc",
            )

            saved_state = mock_save.call_args[0][0]
            assert saved_state.xp_total == 25
            assert saved_state.total_study_minutes == 15
            assert saved_state.course_xp.get("course_abc") == 25

    @pytest.mark.asyncio
    async def test_perfect_session_tracks_and_awards_badge(self):
        """Perfect session should track perfect_sessions and potentially unlock badge."""
        service = GamificationService()

        initial_state = PlayerState(user_id="test_user")
        initial_state.perfect_sessions = 4

        service._get_player_ref = MagicMock(return_value=create_mock_player_ref(initial_state))

        with patch.object(service, '_save_player_state', new_callable=AsyncMock) as mock_save:
            session_ks = MagicMock(
                session_correct_count=0,
                session_first_try_correct=0,
                recent_accuracy=1.0,
                session_wrong_then_correct=0,
                session_consecutive_correct=0,
            )
            await service.on_session_completed(
                user_id="test_user",
                session_ks=session_ks,
                duration_minutes=10,
            )

            saved_state = mock_save.call_args[0][0]
            assert saved_state.perfect_sessions == 5
            assert "perfectionist" in saved_state.unlocked_badges


class TestLoginStreakIntegration:
    """Integration tests for login streak logic."""

    @pytest.mark.asyncio
    async def test_multi_day_streak_progression(self):
        """Test streak progression across multiple days."""
        service = GamificationService()

        state = PlayerState(user_id="test_user")
        state.last_login_date = (date.today() - timedelta(days=1)).isoformat()
        state.current_streak = 6
        state.longest_streak = 6

        service._get_player_ref = MagicMock(return_value=create_mock_player_ref(state))

        with patch.object(service, '_save_player_state', new_callable=AsyncMock) as mock_save:
            result = await service.on_login("test_user")

            saved_state = mock_save.call_args[0][0]
            assert saved_state.current_streak == 7
            assert saved_state.longest_streak == 7
            assert result.xp_earned == 55

    @pytest.mark.asyncio
    async def test_streak_badge_unlocks_at_threshold(self):
        """Streak badge should unlock at correct threshold."""
        service = GamificationService()

        state = PlayerState(user_id="test_user")
        state.last_login_date = (date.today() - timedelta(days=1)).isoformat()
        state.current_streak = 2

        service._get_player_ref = MagicMock(return_value=create_mock_player_ref(state))

        with patch.object(service, '_save_player_state', new_callable=AsyncMock) as mock_save:
            await service.on_login("test_user")

            saved_state = mock_save.call_args[0][0]
            assert "first_spark" in saved_state.unlocked_badges


class TestCourseCompletionIntegration:
    """Integration tests for course completion."""

    @pytest.mark.asyncio
    async def test_course_completion_increments_counter(self):
        """Course completion should increment completed_courses_count."""
        service = GamificationService()

        initial_state = PlayerState(user_id="test_user")
        initial_state.completed_courses_count = 2

        service._get_player_ref = MagicMock(return_value=create_mock_player_ref(initial_state))

        with patch.object(service, '_save_player_state', new_callable=AsyncMock) as mock_save:
            await service.on_course_completed("test_user", "course_xyz")

            saved_state = mock_save.call_args[0][0]
            assert saved_state.completed_courses_count == 3
            assert saved_state.course_xp.get("course_xyz") == 100

    @pytest.mark.asyncio
    async def test_course_completion_unlocks_badge_at_5(self):
        """Course completion badge should unlock at 5 courses."""
        service = GamificationService()

        initial_state = PlayerState(user_id="test_user")
        initial_state.completed_courses_count = 4

        service._get_player_ref = MagicMock(return_value=create_mock_player_ref(initial_state))

        with patch.object(service, '_save_player_state', new_callable=AsyncMock) as mock_save:
            await service.on_course_completed("test_user", "course_xyz")

            saved_state = mock_save.call_args[0][0]
            assert "course_crusher" in saved_state.unlocked_badges


class TestDocumentUploadIntegration:
    """Integration tests for document upload."""

    @pytest.mark.asyncio
    async def test_document_upload_increments_counter(self):
        """Document upload should increment uploaded_documents_count."""
        service = GamificationService()

        initial_state = PlayerState(user_id="test_user")
        initial_state.uploaded_documents_count = 0

        service._get_player_ref = MagicMock(return_value=create_mock_player_ref(initial_state))

        with patch.object(service, '_save_player_state', new_callable=AsyncMock) as mock_save:
            await service.on_document_uploaded("test_user")

            saved_state = mock_save.call_args[0][0]
            assert saved_state.uploaded_documents_count == 1

    @pytest.mark.asyncio
    async def test_first_document_unlocks_badge(self):
        """First document upload should unlock first_upload badge."""
        service = GamificationService()

        initial_state = PlayerState(user_id="test_user")
        initial_state.uploaded_documents_count = 0

        service._get_player_ref = MagicMock(return_value=create_mock_player_ref(initial_state))

        with patch.object(service, '_save_player_state', new_callable=AsyncMock) as mock_save:
            await service.on_document_uploaded("test_user")

            saved_state = mock_save.call_args[0][0]
            assert "first_upload" in saved_state.unlocked_badges

    @pytest.mark.asyncio
    async def test_tenth_document_unlocks_librarian_badge(self):
        """10th document upload should unlock librarian badge."""
        service = GamificationService()

        initial_state = PlayerState(user_id="test_user")
        initial_state.uploaded_documents_count = 9

        service._get_player_ref = MagicMock(return_value=create_mock_player_ref(initial_state))

        with patch.object(service, '_save_player_state', new_callable=AsyncMock) as mock_save:
            await service.on_document_uploaded("test_user")

            saved_state = mock_save.call_args[0][0]
            assert "librarian" in saved_state.unlocked_badges


class TestAnswerSubmissionIntegration:
    """Integration tests for answer submission."""

    @pytest.mark.asyncio
    async def test_consecutive_correct_tracks_properly(self):
        """Consecutive correct answers should be tracked."""
        service = GamificationService()

        state = PlayerState(user_id="test_user")
        state.consecutive_correct = 9

        service._get_player_ref = MagicMock(return_value=create_mock_player_ref(state))

        with patch.object(service, '_save_player_state', new_callable=AsyncMock) as mock_save:
            await service.on_answer_submitted("test_user", correct=True, used_hint=False)

            saved_state = mock_save.call_args[0][0]
            assert saved_state.consecutive_correct == 10

    @pytest.mark.asyncio
    async def test_consecutive_correct_resets_on_wrong(self):
        """Wrong answer should reset consecutive_correct to 0."""
        service = GamificationService()

        state = PlayerState(user_id="test_user")
        state.consecutive_correct = 5

        service._get_player_ref = MagicMock(return_value=create_mock_player_ref(state))

        with patch.object(service, '_save_player_state', new_callable=AsyncMock) as mock_save:
            await service.on_answer_submitted("test_user", correct=False, used_hint=False)

            saved_state = mock_save.call_args[0][0]
            assert saved_state.consecutive_correct == 0

    @pytest.mark.asyncio
    async def test_comeback_kid_tracks_failed_then_correct(self):
        """Comeback Kid badge should track recovery from wrong to correct."""
        service = GamificationService()

        state = PlayerState(user_id="test_user")
        state.consecutive_correct = 2
        state.last_answer_correct = False
        state.failed_then_aced_count = 4

        service._get_player_ref = MagicMock(return_value=create_mock_player_ref(state))

        with patch.object(service, '_save_player_state', new_callable=AsyncMock) as mock_save:
            await service.on_answer_submitted("test_user", correct=True, used_hint=False)

            saved_state = mock_save.call_args[0][0]
            assert saved_state.failed_then_aced_count == 5
            assert "comeback_kid" in saved_state.unlocked_badges


class TestSpeedRoundIntegration:
    """Integration tests for speed round completion."""

    @pytest.mark.asyncio
    async def test_speed_round_completion_increments_counter(self):
        """Speed round completion should increment speed_rounds_completed."""
        service = GamificationService()

        initial_state = PlayerState(user_id="test_user")
        initial_state.speed_rounds_completed = 9

        service._get_player_ref = MagicMock(return_value=create_mock_player_ref(initial_state))

        with patch.object(service, '_save_player_state', new_callable=AsyncMock) as mock_save:
            await service.on_speed_round_completed("test_user")

            saved_state = mock_save.call_args[0][0]
            assert saved_state.speed_rounds_completed == 10

    @pytest.mark.asyncio
    async def test_speed_demon_unlocks_at_10(self):
        """Speed Demon badge should unlock at 10 speed rounds."""
        service = GamificationService()

        initial_state = PlayerState(user_id="test_user")
        initial_state.speed_rounds_completed = 9

        service._get_player_ref = MagicMock(return_value=create_mock_player_ref(initial_state))

        with patch.object(service, '_save_player_state', new_callable=AsyncMock) as mock_save:
            await service.on_speed_round_completed("test_user")

            saved_state = mock_save.call_args[0][0]
            assert "speed_demon" in saved_state.unlocked_badges


class TestStudyTimeBadgeIntegration:
    """Integration tests for study time badges."""

    @pytest.mark.asyncio
    async def test_study_time_accumulates(self):
        """Study time should accumulate across sessions."""
        service = GamificationService()

        state = PlayerState(user_id="test_user")
        state.total_study_minutes = 25

        service._get_player_ref = MagicMock(return_value=create_mock_player_ref(state))

        with patch.object(service, '_save_player_state', new_callable=AsyncMock) as mock_save:
            session_ks = MagicMock(
                session_correct_count=0,
                session_first_try_correct=0,
                recent_accuracy=0.8,
                session_wrong_then_correct=0,
                session_consecutive_correct=0,
            )
            await service.on_session_completed(
                user_id="test_user",
                session_ks=session_ks,
                duration_minutes=10,
            )

            saved_state = mock_save.call_args[0][0]
            assert saved_state.total_study_minutes == 35

    @pytest.mark.asyncio
    async def test_study_time_badge_unlocks(self):
        """Study time badge should unlock at threshold."""
        service = GamificationService()

        state = PlayerState(user_id="test_user")
        state.total_study_minutes = 25

        service._get_player_ref = MagicMock(return_value=create_mock_player_ref(state))

        with patch.object(service, '_save_player_state', new_callable=AsyncMock) as mock_save:
            await service.update_study_time("test_user", 10)

            saved_state = mock_save.call_args[0][0]
            assert saved_state.total_study_minutes == 35
            assert "curious_mind" in saved_state.unlocked_badges


class TestCourseJoinIntegration:
    """Integration tests for course join (no XP, tracking only)."""

    @pytest.mark.asyncio
    async def test_course_join_increments_counter(self):
        """Course join should increment joined_courses_count."""
        service = GamificationService()

        initial_state = PlayerState(user_id="test_user")
        initial_state.joined_courses_count = 5

        service._get_player_ref = MagicMock(return_value=create_mock_player_ref(initial_state))

        with patch.object(service, '_save_player_state', new_callable=AsyncMock) as mock_save:
            await service.on_course_joined("test_user", "course_new")

            saved_state = mock_save.call_args[0][0]
            assert saved_state.joined_courses_count == 6

    @pytest.mark.asyncio
    async def test_course_join_does_not_award_xp(self):
        """Course join should not award XP."""
        service = GamificationService()

        initial_state = PlayerState(user_id="test_user")
        initial_state.joined_courses_count = 5

        service._get_player_ref = MagicMock(return_value=create_mock_player_ref(initial_state))

        with patch.object(service, '_save_player_state', new_callable=AsyncMock):
            result = await service.on_course_joined("test_user", "course_new")

            assert result.xp_earned == 0


class TestMultipleBadgeUnlocks:
    """Integration tests for multiple badge unlocks in one event."""

    @pytest.mark.asyncio
    async def test_multiple_badges_can_unlock(self):
        """Multiple badges can unlock from a single event."""
        service = GamificationService()

        state = PlayerState(user_id="test_user")
        state.last_login_date = (date.today() - timedelta(days=1)).isoformat()
        state.current_streak = 29
        state.total_study_minutes = 599
        state.perfect_sessions = 4

        service._get_player_ref = MagicMock(return_value=create_mock_player_ref(state))

        with patch.object(service, '_save_player_state', new_callable=AsyncMock) as mock_save:
            await service.on_login("test_user")

            saved_state = mock_save.call_args[0][0]
            assert "unstoppable" in saved_state.unlocked_badges
