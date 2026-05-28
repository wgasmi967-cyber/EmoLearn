"""
Integration tests for the current EmoLearn API flow.

Current flow covered here:
  - POST /documents/upload seeds Firebase metadata and starter questions
  - POST /session/start initializes the learner session on course selection
  - GET /session/next returns precomputed questions from Firebase or Redis
  - POST /affect/log/action updates KS and prepares the next question
  - GET /quiz/{quiz_id} returns cached quizzes when present
  - GET /health reports service health
"""

from unittest.mock import AsyncMock, MagicMock, patch

import pytest
from httpx import AsyncClient

from app.main import app


@pytest.fixture
async def client():
    async with AsyncClient(app=app, base_url="http://test") as ac:
        yield ac


@pytest.fixture
def sample_pdf_bytes() -> bytes:
    return b"""%PDF-1.4
1 0 obj
<< /Type /Catalog /Pages 2 0 R >>
endobj
2 0 obj
<< /Type /Pages /Kids [3 0 R] /Count 1 >>
endobj
3 0 obj
<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R >>
endobj
4 0 obj
<< /Length 50 >>
stream
BT
/F1 12 Tf
100 700 Td
(Machine Learning Course) Tj
ET
endstream
endobj
xref
0 5
0000000000 65535 f
0000000009 00000 n
0000000058 00000 n
0000000115 00000 n
0000000244 00000 n
trailer
<< /Size 5 /Root 1 0 R >>
startxref
345
%%EOF"""


@pytest.fixture
def mock_course_metadata():
    return {
        "course_title": "Introduction to Machine Learning",
        "course_instructor": "Dr. Jane Smith",
        "course_description": "Learn ML fundamentals including supervised and unsupervised learning.",
        "course_details": ["Supervised learning", "Unsupervised learning"],
        "starter_questions": [
            {
                "type": "radio",
                "question": "What is machine learning?",
                "options": ["A", "B", "C", "D"],
                "correct_answer": "A",
                "explanation": "ML is a subset of AI",
                "hint": "Not correct: B, C",
            },
            {
                "type": "fill_blank",
                "question": "The ___ improves with data.",
                "options": None,
                "correct_answer": "model",
                "explanation": "Models learn from data",
                "hint": None,
            },
        ],
    }


@pytest.mark.asyncio
async def test_health_check(client):
    response = await client.get("/health")
    assert response.status_code == 200
    data = response.json()
    assert data["status"] == "ok"


@pytest.mark.asyncio
async def test_upload_document_returns_starter_questions(client, sample_pdf_bytes, mock_course_metadata):
    with patch("app.services.document_processor.DocumentProcessor._extract_text_from_pdf") as mock_extract, \
         patch("app.services.document_processor.DocumentChunker.chunk_text") as mock_chunk_text, \
         patch("app.services.document_processor.VectorStoreManager.create_store"), \
         patch("app.services.document_processor.get_course_service") as mock_get_course_service, \
         patch("app.services.document_processor.get_question_registry") as mock_get_registry, \
         patch("app.api.routes.get_gamification_service") as mock_get_gamification:

        mock_extract.return_value = "Machine learning course content"
        mock_chunk_text.return_value = [
            MagicMock(page_content="Chunk 1"),
            MagicMock(page_content="Chunk 2"),
        ]
        mock_course_service = AsyncMock()
        mock_course_service.extract_course_package = AsyncMock(return_value=MagicMock(
            course_id="doc-123",
            course_title=mock_course_metadata["course_title"],
            course_instructor=mock_course_metadata["course_instructor"],
            course_description=mock_course_metadata["course_description"],
            course_details=mock_course_metadata["course_details"],
            starter_questions=[
                MagicMock(model_dump=lambda: mock_course_metadata["starter_questions"][0], is_last_question=False, question="What is machine learning?"),
                MagicMock(model_dump=lambda: mock_course_metadata["starter_questions"][1], is_last_question=False, question="The ___ improves with data."),
            ],
        ))
        mock_course_service.store_metadata_in_firebase = AsyncMock(return_value=True)
        mock_get_course_service.return_value = mock_course_service
        mock_get_registry.return_value = AsyncMock()
        mock_gam_service = AsyncMock()
        mock_gam_service.on_document_uploaded = AsyncMock()
        mock_get_gamification.return_value = mock_gam_service

        response = await client.post(
            "/documents/upload",
            data={"user_id": "user-1"},
            files={"file": ("ml_course.pdf", sample_pdf_bytes, "application/pdf")},
        )

        assert response.status_code == 201
        data = response.json()
        assert data["document_id"]
        assert data["course_name"] == mock_course_metadata["course_title"]
        assert len(data["starter_questions"]) == 2
        assert data["assistant_message"].endswith("start the session now.")
        mock_gam_service.on_document_uploaded.assert_awaited_once_with("user-1")


@pytest.mark.asyncio
async def test_upload_document_requires_user_id(client, sample_pdf_bytes):
    response = await client.post(
        "/documents/upload",
        files={"file": ("ml_course.pdf", sample_pdf_bytes, "application/pdf")},
    )

    assert response.status_code == 422


@pytest.mark.asyncio
async def test_session_start_initializes_context(client):
    mock_ks = MagicMock(
        current_course_id=None,
        current_quiz_id=None,
        current_difficulty="medium",
    )
    mock_course_schema = MagicMock(
        course_id="doc-123",
        starter_questions=[MagicMock(), MagicMock()],
    )

    with patch("app.api.routes.SessionManager.initialize_session", new=AsyncMock(return_value=None)) as mock_init, \
         patch("app.api.routes.get_knowledge_state_service") as mock_ks_svc, \
         patch("app.api.routes.get_course_service") as mock_course_service, \
         patch("app.api.routes.get_question_registry") as mock_registry, \
         patch("app.api.routes.get_learning_progress_service") as mock_learning_progress:
        mock_ks_svc.return_value = AsyncMock()
        mock_ks_svc.return_value.get = AsyncMock(return_value=mock_ks)
        mock_ks_svc.return_value._save = AsyncMock(return_value=True)
        mock_course_service.return_value = AsyncMock()
        mock_course_service.return_value.get_metadata_from_firebase = AsyncMock(return_value=mock_course_schema)
        mock_registry.return_value = AsyncMock()
        mock_registry.return_value.seed_session_queue = AsyncMock(return_value=2)
        mock_learning_progress.return_value = AsyncMock()
        mock_learning_progress.return_value.start_course = AsyncMock(return_value={})

        response = await client.post(
            "/session/start",
            json={
                "user_id": "user-1",
                "session_id": "session-123",
                "course_id": "doc-123",
                "quiz_id": "quiz-123",
            },
        )

        assert response.status_code == 200
        data = response.json()
        assert data["status"] == "started"
        assert data["current_difficulty"] == "medium"
        assert data["queued_question_count"] == 2
        mock_learning_progress.return_value.start_course.assert_awaited_once()


@pytest.mark.asyncio
async def test_session_next_returns_prepared_question(client):
    mock_ks = MagicMock(
        questions_completed=1,
        current_course_id="doc-123",
        current_quiz_id="quiz-123",
        session_id="session-123",
    )
    mock_course_schema = MagicMock(
        course_id="doc-123",
        course_title="Intro ML",
        course_description="Learn ML fundamentals.",
        course_details=["Topic 1", "Topic 2"],
        starter_questions=[
            MagicMock(model_dump=lambda: {"question_id": "q1", "question": "Q1"}),
            MagicMock(model_dump=lambda: {"question_id": "q2", "question": "Q2"}),
        ],
    )

    with patch("app.api.routes.get_knowledge_state_service") as mock_ks_svc, \
         patch("app.api.routes.get_course_service") as mock_course_service, \
         patch("app.api.routes.get_question_registry") as mock_registry, \
         patch("app.services.quiz_generator.QuizGeneratorService.get_prepared_question") as mock_prepared:
        mock_ks_svc.return_value = AsyncMock()
        mock_ks_svc.return_value.get = AsyncMock(return_value=mock_ks)
        mock_course_service.return_value = AsyncMock()
        mock_course_service.return_value.get_metadata_from_firebase = AsyncMock(return_value=mock_course_schema)
        mock_registry.return_value = AsyncMock()
        mock_registry.return_value.pop_session_question = AsyncMock(
            return_value={
                "question_id": "q2",
                "quiz_id": "quiz-123",
                "course_id": "doc-123",
                "question_order": 2,
                "question_payload": {"question_id": "q2", "question": "Q2"},
                "is_last_question": False,
            }
        )
        mock_prepared.return_value = {"question_id": "q3", "question": "Prepared next question"}

        response = await client.get(
            "/session/next",
            params={
                "user_id": "user-1",
                "session_id": "session-123",
                "document_id": "doc-123",
                "quiz_id": "quiz-123",
            },
        )

        assert response.status_code == 200
        data = response.json()
        assert data["question_order"] == 2
        assert data["question"]["question_id"] == "q2"


@pytest.mark.asyncio
async def test_log_action_prepares_next_question(client):
    mock_ks = MagicMock(
        session_id="session-1",
        current_course_id="doc-123",
        current_quiz_id="quiz-123",
        questions_completed=1,
    )
    mock_question_meta = MagicMock(
        course_id="doc-123",
        quiz_id="quiz-123",
        skill="algebra",
        difficulty="medium",
        is_last_question=False,
    )

    with patch("app.affect.affect_router.get_question_registry") as mock_registry, \
         patch("app.affect.affect_router.get_knowledge_state_service") as mock_ks_svc, \
         patch("app.services.affect_service.affect_model.predict") as mock_predict, \
         patch("app.RL.rl_state_builder.RLStateBuilder.build_state_vector") as mock_state, \
         patch("app.RL.rl_state_builder.RLStateBuilder.extract_ks_metrics_for_policy") as mock_metrics, \
         patch("app.RL.rule_based_policy.RuleBasedPolicy.decide") as mock_policy, \
         patch("app.services.session_manager.SessionManager.log_rl_decision") as mock_log, \
         patch("app.RL.action_executor.ActionExecutor.execute_action") as mock_execute, \
         patch("app.affect.affect_router.get_gamification_service") as mock_gamification, \
         patch("app.affect.affect_router.get_learning_progress_service") as mock_learning_progress:
        mock_registry.return_value = AsyncMock()
        mock_registry.return_value.get = AsyncMock(return_value=mock_question_meta)
        mock_ks_svc.return_value = AsyncMock()
        mock_ks_svc.return_value.update_from_action = AsyncMock(return_value=mock_ks)
        mock_predict.return_value = {"CONCENTRATING": 0.25, "BORED": 0.25, "FRUSTRATED": 0.25, "CONFUSED": 0.25}
        mock_state.return_value = {"mastery_zone": "zone_1", "lstm_deltas": [0.1, 0.2]}
        mock_metrics.return_value = {"mastery_estimate": 0.4}
        mock_policy.return_value = {"difficulty": "medium", "question_type": "radio", "trigger_hint": False}
        mock_log.return_value = None
        mock_execute.return_value = {"question": {"question_id": "q3", "question": "Prepared question"}}
        mock_gamification.return_value = AsyncMock()
        mock_gamification.return_value.on_answer_submitted = AsyncMock(
            return_value=MagicMock(xp_earned=10, xp_total=10, level=1, new_badges=[])
        )
        mock_learning_progress.return_value = AsyncMock()
        mock_learning_progress.return_value.record_quiz_answer = AsyncMock(
            return_value={"completed_now": True, "course_completion_xp": None}
        )

        response = await client.post(
            "/affect/log/action",
            json={
                "user_id": "user-1",
                "question_id": "q2",
                "correct": 1,
                "hint_count": 0,
                "attempt_count": 1,
                "start_time": "2026-04-24T10:00:00",
                "end_time": "2026-04-24T10:00:05",
                "ms_first_response": 5000,
            },
        )

        assert response.status_code == 200
        data = response.json()
        assert data["status"] == "logged"
        assert data["course_completed"] is True
        assert data["course_id"] == "doc-123"
        mock_execute.assert_awaited()


@pytest.mark.asyncio
async def test_get_quiz_from_cache(client):
    mock_quiz = MagicMock(quiz_id="quiz-123")

    with patch("app.api.routes.QuizGeneratorService.get_quiz", return_value=mock_quiz):
        response = await client.get("/quiz/quiz-123")
        assert response.status_code == 200


if __name__ == "__main__":
    pytest.main([__file__, "-v", "--tb=short"])
