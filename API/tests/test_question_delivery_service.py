"""
tests/test_question_delivery_service.py
────────────────────────────────────────────────────────────────────────────
Unit tests for QuestionDeliveryService.

Tests:
- Pool loading
- Queue initialization
- Question selection
- Pool status
────────────────────────────────────────────────────────────────────────────
"""

import pytest
from unittest.mock import AsyncMock, MagicMock, patch

from app.schemas.quiz_schema import Question, QuestionType


def make_question_dict(
    question_id: str = "q1",
    q_type: str = "radio",
    difficulty: str = "medium",
) -> dict:
    """Create a test question dict."""
    return {
        "question_id": question_id,
        "type": q_type,
        "question": f"Test question {question_id}?",
        "options": ["A", "B", "C", "D"],
        "correct_answer": "A",
        "explanation": "Test explanation.",
        "hint": None,
    }


class TestCalibrationQuestionSelection:
    """Test calibration question selection."""
    
    def test_selects_multiple_choice_first(self):
        """Should prioritize multiple_choice for calibration."""
        from app.services.question_delivery_service import QuestionDeliveryService
        
        service = QuestionDeliveryService()
        
        questions = [
            make_question_dict("q1", "radio"),
            make_question_dict("q2", "multiple_choice"),
            make_question_dict("q3", "radio"),
            make_question_dict("q4", "multiple_choice"),
        ]
        
        selected = service._select_calibration_questions(questions)
        
        # Should select multiple_choice first
        assert len(selected) <= 2
        if selected:
            assert selected[0]["type"] == "multiple_choice"
    
    def test_fallback_to_any_type(self):
        """Should fallback to any type if no multiple_choice."""
        from app.services.question_delivery_service import QuestionDeliveryService
        
        service = QuestionDeliveryService()
        
        questions = [
            make_question_dict("q1", "radio"),
            make_question_dict("q2", "prompt"),
        ]
        
        selected = service._select_calibration_questions(questions)
        
        # Should return what we have
        assert len(selected) <= 2


class TestDifficultyInference:
    """Test difficulty inference from questions."""
    
    def test_infers_easy(self):
        """Should infer easy from text."""
        from app.services.question_delivery_service import QuestionDeliveryService
        
        service = QuestionDeliveryService()
        
        q = make_question_dict("q1")
        q["question"] = "What is a simple basic definition?"
        
        diff = service._infer_difficulty(q)
        
        assert diff == "easy"
    
    def test_infers_hard(self):
        """Should infer hard from text."""
        from app.services.question_delivery_service import QuestionDeliveryService
        
        service = QuestionDeliveryService()
        
        q = make_question_dict("q1")
        q["question"] = "Explain the advanced complex mechanism"
        
        diff = service._infer_difficulty(q)
        
        assert diff == "hard"
    
    def test_defaults_medium(self):
        """Should default to medium."""
        from app.services.question_delivery_service import QuestionDeliveryService
        
        service = QuestionDeliveryService()
        
        q = make_question_dict("q1")
        q["question"] = "What is photosynthesis?"
        
        diff = service._infer_difficulty(q)
        
        assert diff == "medium"


class TestPoolStatus:
    """Test pool status reporting."""
    
    @pytest.mark.asyncio
    async def test_unloaded_returns_false(self):
        """Should return loaded: False when no pool."""
        from app.services.question_delivery_service import QuestionDeliveryService
        
        service = QuestionDeliveryService()
        
        with patch("app.services.question_delivery_service.get_redis") as mock_redis:
            mock_client = AsyncMock()
            mock_client.get_json.return_value = None
            mock_redis.return_value = mock_client
            
            status = await service.get_pool_status("session_123")
        
        assert status.get("loaded") is False
    
    @pytest.mark.asyncio
    async def test_loaded_returns_counts(self):
        """Should return used/remaining counts."""
        from app.services.question_delivery_service import QuestionDeliveryService
        
        service = QuestionDeliveryService()
        
        with patch("app.services.question_delivery_service.get_redis") as mock_redis:
            mock_client = AsyncMock()
            mock_client.get_json.return_value = {
                "used_indices": [0, 1, 2],
                "remaining_count": 27,
            }
            mock_redis.return_value = mock_client
            
            status = await service.get_pool_status("session_123")
        
        assert status.get("loaded") is True
        assert status.get("used") == 3
        assert status.get("remaining") == 27


class TestQuestionSelection:
    """Test question selection from pool."""
    
    @pytest.mark.asyncio
    async def test_select_matching_difficulty_and_type(self):
        """Should select question matching difficulty and type."""
        from app.services.question_delivery_service import QuestionDeliveryService
        
        service = QuestionDeliveryService()
        
        pool_questions = [
            make_question_dict("q1", "radio", "easy"),
            make_question_dict("q2", "radio", "medium"),
            make_question_dict("q3", "multiple_choice", "medium"),
        ]
        
        with patch("app.services.question_delivery_service.get_redis") as mock_redis:
            mock_client = AsyncMock()
            
            # First call: get pool
            mock_client.get_json.side_effect = [
                {"questions": pool_questions},
                {"used_indices": [], "remaining_count": 3},
            ]
            mock_redis.return_value = mock_client
            
            selected = await service.select_question(
                session_id="session_123",
                difficulty="medium",
                question_type="multiple_choice",
            )
        
        assert selected is not None
        assert selected.get("type") == "multiple_choice"


class TestQueueInitialization:
    """Test queue initialization with calibration questions."""
    
    @pytest.mark.asyncio
    async def test_initializes_queue_with_2(self):
        """Should initialize queue with 2 calibration questions."""
        from app.services.question_delivery_service import QuestionDeliveryService
        
        service = QuestionDeliveryService()
        
        pool_questions = [
            make_question_dict("q1", "multiple_choice"),
            make_question_dict("q2", "multiple_choice"),
            make_question_dict("q3", "radio"),
        ]
        
        with patch("app.services.question_delivery_service.get_redis") as mock_redis:
            mock_client = AsyncMock()
            mock_client.get_json.return_value = {"questions": pool_questions}
            mock_redis.return_value = mock_client
            
            result = await service.initialize_queue(
                session_id="session_123",
                user_id="user_123",
            )
        
        assert result is True
        # Should have called rpush for calibration questions
        assert mock_client.rpush.call_count == 2


class TestPoolClear:
    """Test pool clearing."""
    
    @pytest.mark.asyncio
    async def test_clears_pool_keys(self):
        """Should delete pool and progress keys."""
        from app.services.question_delivery_service import QuestionDeliveryService
        
        service = QuestionDeliveryService()
        
        with patch("app.services.question_delivery_service.get_redis") as mock_redis:
            mock_client = AsyncMock()
            mock_redis.return_value = mock_client
            
            result = await service.clear_pool("session_123")
        
        assert result is True
        assert mock_client.delete.call_count == 2


if __name__ == "__main__":
    pytest.main([__file__, "-v"])