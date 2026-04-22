"""
tests/test_api_integration.py
────────────────────────────────────────────────────────────
Comprehensive API integration tests for EmoLearn service.

Tests all endpoints:
  - POST /documents/upload
  - POST /quiz/generate
  - GET /quiz/{quiz_id}
  - GET /health
  - POST /session/next

HOW TO RUN:
  pytest tests/test_api_integration.py -v --tb=short
  
  With coverage:
  pytest tests/test_api_integration.py --cov=app --cov-report=html

  With specific test:
  pytest tests/test_api_integration.py::test_health_check -v
────────────────────────────────────────────────────────────
"""

import pytest
import json
from httpx import AsyncClient
from unittest.mock import AsyncMock, patch, MagicMock

from app.main import app


# ────────────────────────────────────────────────────────────────────────────
# Fixtures
# ────────────────────────────────────────────────────────────────────────────

@pytest.fixture
async def client():
    """Async HTTP client for testing."""
    async with AsyncClient(app=app, base_url="http://test") as ac:
        yield ac


@pytest.fixture
def sample_pdf_bytes() -> bytes:
    """Minimal valid PDF for testing."""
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
    """Mock course metadata."""
    return {
        "course_title": "Introduction to Machine Learning",
        "course_instructor": "Dr. Jane Smith",
        "course_description": "Learn ML fundamentals including supervised and unsupervised learning."
    }


# ────────────────────────────────────────────────────────────────────────────
# Health & Status Tests
# ────────────────────────────────────────────────────────────────────────────

@pytest.mark.asyncio
async def test_health_check(client):
    """✅ Test health check endpoint."""
    response = await client.get("/health")
    assert response.status_code == 200
    data = response.json()
    assert data["status"] == "ok"
    assert "service" in data


# ────────────────────────────────────────────────────────────────────────────
# Document Upload Tests
# ────────────────────────────────────────────────────────────────────────────

@pytest.mark.asyncio
async def test_upload_document_success(client, sample_pdf_bytes, mock_course_metadata):
    """✅ Test successful PDF upload with course metadata extraction."""
    with patch("app.services.document_processor.DocumentProcessor._extract_text_from_pdf") as mock_extract, \
         patch("app.services.document_processor.DocumentProcessor.chunker") as mock_chunker, \
         patch("app.services.document_processor.VectorStoreManager.create_store"), \
         patch("app.services.course_service.CourseService._call_hf_api_for_metadata") as mock_llm, \
         patch("app.services.course_service.CourseService.store_metadata_in_firebase") as mock_firebase:
        
        mock_extract.return_value = "Machine learning course content"
        mock_chunker.chunk_text.return_value = [
            MagicMock(page_content="Chunk 1"),
            MagicMock(page_content="Chunk 2"),
        ]
        mock_llm.return_value = json.dumps(mock_course_metadata)
        mock_firebase.return_value = True

        response = await client.post(
            "/documents/upload",
            files={"file": ("ml_course.pdf", sample_pdf_bytes, "application/pdf")}
        )

        assert response.status_code == 201
        data = response.json()
        assert "document_id" in data
        assert data["course_title"] == "Introduction to Machine Learning"
        assert data["course_instructor"] == "Dr. Jane Smith"
        assert data["num_chunks"] == 2


@pytest.mark.asyncio
async def test_upload_document_non_pdf(client):
    """❌ Test upload rejection for non-PDF files."""
    response = await client.post(
        "/documents/upload",
        files={"file": ("test.txt", b"Not a PDF", "text/plain")}
    )
    assert response.status_code == 400
    assert "PDF" in response.json()["detail"]


@pytest.mark.asyncio
async def test_upload_document_empty_file(client):
    """❌ Test upload rejection for empty files."""
    response = await client.post(
        "/documents/upload",
        files={"file": ("empty.pdf", b"", "application/pdf")}
    )
    assert response.status_code == 400


@pytest.mark.asyncio
async def test_upload_document_extraction_fails(client, sample_pdf_bytes):
    """❌ Test upload rejection when text extraction fails."""
    with patch("app.services.document_processor.DocumentProcessor._extract_text_from_pdf") as mock_extract:
        mock_extract.side_effect = ValueError("Could not extract any text")
        
        response = await client.post(
            "/documents/upload",
            files={"file": ("test.pdf", sample_pdf_bytes, "application/pdf")}
        )
        assert response.status_code == 400


# ────────────────────────────────────────────────────────────────────────────
# Quiz Generation Tests
# ────────────────────────────────────────────────────────────────────────────

@pytest.mark.asyncio
async def test_generate_starting_questions_success(client):
    """✅ Test successful generation of 2 starting questions."""
    doc_id = "test-doc-123"
    
    mock_question_1 = MagicMock(
        question_id="q1",
        type="radio",
        question="What is machine learning?",
        options=["A", "B", "C", "D"],
        correct_answer="A",
        explanation="ML is a subset of AI",
        hint="Not correct: B, C",
        model_dump=lambda: {
            "question_id": "q1",
            "type": "radio",
            "question": "What is ML?",
            "options": ["A", "B", "C", "D"],
            "correct_answer": "A",
            "explanation": "ML is AI",
            "hint": "Not correct: B, C"
        }
    )

    with patch("app.services.quiz_generator.QuizGeneratorService.rag_agent") as mock_rag, \
         patch("app.services.question_registry.get_question_registry"):
        
        mock_rag.generate_quiz.return_value = AsyncMock(
            quiz_id="quiz-123",
            course_id=doc_id,
            difficulty="medium",
            num_questions=2,
            questions=[mock_question_1, mock_question_1]
        )()

        response = await client.post(
            "/quiz/generate",
            json={"document_id": doc_id, "difficulty": "medium", "num_questions": 10}
        )

        assert response.status_code == 201
        data = response.json()
        assert "quiz_id" in data
        assert data["num_questions"] == 2  # Always 2 starting questions


@pytest.mark.asyncio
async def test_generate_quiz_document_not_found(client):
    """❌ Test quiz generation fails with non-existent document."""
    with patch("app.services.quiz_generator.QuizGeneratorService.rag_agent") as mock_rag:
        mock_rag.generate_quiz.side_effect = FileNotFoundError("Document not indexed")
        
        response = await client.post(
            "/quiz/generate",
            json={"document_id": "nonexistent", "difficulty": "easy", "num_questions": 5}
        )
        assert response.status_code == 404


@pytest.mark.asyncio
async def test_generate_quiz_invalid_difficulty(client):
    """❌ Test quiz generation with invalid difficulty."""
    response = await client.post(
        "/quiz/generate",
        json={"document_id": "doc-123", "difficulty": "super_hard", "num_questions": 5}
    )
    assert response.status_code == 422


@pytest.mark.asyncio
async def test_generate_quiz_too_many_questions(client):
    """❌ Test quiz generation with too many questions."""
    response = await client.post(
        "/quiz/generate",
        json={"document_id": "doc-123", "difficulty": "medium", "num_questions": 50}
    )
    assert response.status_code == 422  # Max is 20


# ────────────────────────────────────────────────────────────────────────────
# Quiz Retrieval Tests
# ────────────────────────────────────────────────────────────────────────────

@pytest.mark.asyncio
async def test_get_quiz_success(client):
    """✅ Test successful quiz retrieval."""
    quiz_id = "quiz-123"
    mock_quiz = MagicMock(
        quiz_id=quiz_id,
        course_id="doc-123",
        difficulty="medium",
        num_questions=2,
        questions=[]
    )

    with patch("app.services.quiz_generator.QuizGeneratorService.get_quiz") as mock_get:
        mock_get.return_value = mock_quiz

        response = await client.get(f"/quiz/{quiz_id}")
        assert response.status_code == 200
        data = response.json()
        assert data["quiz_id"] == quiz_id


@pytest.mark.asyncio
async def test_get_quiz_not_found(client):
    """❌ Test quiz retrieval fails for non-existent quiz."""
    with patch("app.services.quiz_generator.QuizGeneratorService.get_quiz") as mock_get:
        mock_get.return_value = None

        response = await client.get("/quiz/nonexistent-quiz")
        assert response.status_code == 404
        assert "not found" in response.json()["detail"].lower()


# ────────────────────────────────────────────────────────────────────────────
# Session/RL Adaptation Tests
# ────────────────────────────────────────────────────────────────────────────

@pytest.mark.asyncio
async def test_session_next_success(client):
    """✅ Test successful RL adaptation and question generation."""
    mock_ks = MagicMock(
        mastery_estimate=0.45,
        recent_accuracy=0.6,
        hint_rate_norm=0.3,
        questions_completed=5,
        rl_vector=[0.45, 0.6, 0.3, 0.25]
    )

    with patch("app.services.knowledge_state_service.get_knowledge_state_service") as mock_ks_svc, \
         patch("app.RL.rl_state_builder.RLStateBuilder.build_state_vector") as mock_state, \
         patch("app.RL.rule_based_policy.RuleBasedPolicy.decide") as mock_policy, \
         patch("app.RL.action_executor.ActionExecutor.execute_action") as mock_executor, \
         patch("app.services.session_manager.SessionManager.log_rl_decision"):
        
        mock_ks_svc.return_value = AsyncMock()
        mock_ks_svc.return_value.get = AsyncMock(return_value=mock_ks)

        mock_state.return_value = {
            "state_vector": [0.45, 0.6, 0.3, 0.25, 0.3, 0.2, 0.1, 0.4],
            "mastery_zone": "zone_2"
        }

        mock_policy.return_value = {
            "difficulty": "medium",
            "question_type": "radio",
            "trigger_hint": True,
            "_emergency_triggered": False
        }

        mock_executor.return_value = AsyncMock(
            question={"question_id": "q-new", "type": "radio"},
            hint="Not correct: A, D",
            session_ended=False
        )()

        response = await client.post(
            "/session/next",
            json={
                "user_id": "user-123",
                "session_id": "session-456",
                "document_id": "doc-789",
                "quiz_id": "quiz-012",
                "lstm_vector": {"CONCENTRATING": 0.3, "BORED": 0.2, "FRUSTRATED": 0.1, "CONFUSED": 0.4}
            }
        )

        assert response.status_code == 200
        data = response.json()
        assert "question" in data
        assert "adaptation_summary" in data
        assert data["adaptation_summary"]["difficulty"] == "medium"


@pytest.mark.asyncio
async def test_session_next_no_session(client):
    """❌ Test session/next fails when user has no active session."""
    with patch("app.services.knowledge_state_service.get_knowledge_state_service") as mock_ks_svc:
        mock_ks_svc.return_value = AsyncMock()
        mock_ks_svc.return_value.get = AsyncMock(return_value=None)

        response = await client.post(
            "/session/next",
            json={
                "user_id": "unknown-user",
                "session_id": "session-123",
                "document_id": "doc-123",
                "quiz_id": "quiz-123",
                "lstm_vector": {}
            }
        )
        assert response.status_code == 404


@pytest.mark.asyncio
async def test_session_next_with_fer(client):
    """✅ Test session/next with FER emotion data."""
    mock_ks = MagicMock(
        mastery_estimate=0.7,
        recent_accuracy=0.8,
        hint_rate_norm=0.1,
        rl_vector=[0.7, 0.8, 0.1, 0.5]
    )

    with patch("app.services.knowledge_state_service.get_knowledge_state_service") as mock_ks_svc, \
         patch("app.RL.rl_state_builder.RLStateBuilder.build_state_vector") as mock_state, \
         patch("app.RL.rule_based_policy.RuleBasedPolicy.decide") as mock_policy, \
         patch("app.RL.action_executor.ActionExecutor.execute_action") as mock_executor, \
         patch("app.services.session_manager.SessionManager.log_rl_decision"):
        
        mock_ks_svc.return_value = AsyncMock()
        mock_ks_svc.return_value.get = AsyncMock(return_value=mock_ks)

        mock_state.return_value = {
            "state_vector": [0.7, 0.8, 0.1, 0.5, 0.2, 0.3, 0.4, 0.1, 0.5, 0.3, 0.2],
            "fer_available": True,
            "mastery_zone": "zone_3"
        }

        mock_policy.return_value = {"difficulty": "hard", "question_type": "prompt"}
        mock_executor.return_value = AsyncMock(
            question={"question_id": "q1"},
            session_ended=False
        )()

        response = await client.post(
            "/session/next",
            json={
                "user_id": "user-123",
                "session_id": "session-456",
                "document_id": "doc-123",
                "quiz_id": "quiz-123",
                "lstm_vector": {"CONCENTRATING": 0.5, "BORED": 0.1, "FRUSTRATED": 0.1, "CONFUSED": 0.3},
                "fer_vector": {"happy": 0.1, "neutral": 0.5, "confused": 0.4}
            }
        )
        assert response.status_code == 200


@pytest.mark.asyncio
async def test_session_next_missing_fields(client):
    """❌ Test session/next validation with missing fields."""
    response = await client.post(
        "/session/next",
        json={"user_id": "user-123"}  # Missing required fields
    )
    assert response.status_code == 422


# ────────────────────────────────────────────────────────────────────────────
# End-to-End Workflow Test
# ────────────────────────────────────────────────────────────────────────────

@pytest.mark.asyncio
async def test_full_workflow_upload_generate_retrieve(client, sample_pdf_bytes, mock_course_metadata):
    """✅ Test complete workflow: upload → generate → retrieve."""
    
    # Step 1: Upload
    with patch("app.services.document_processor.DocumentProcessor._extract_text_from_pdf") as mock_extract, \
         patch("app.services.document_processor.DocumentProcessor.chunker") as mock_chunker, \
         patch("app.services.document_processor.VectorStoreManager.create_store"), \
         patch("app.services.course_service.CourseService._call_hf_api_for_metadata") as mock_llm, \
         patch("app.services.course_service.CourseService.store_metadata_in_firebase"):
        
        mock_extract.return_value = "Course content"
        mock_chunker.chunk_text.return_value = [MagicMock(page_content="Chunk")]
        mock_llm.return_value = json.dumps(mock_course_metadata)

        upload_resp = await client.post(
            "/documents/upload",
            files={"file": ("course.pdf", sample_pdf_bytes)}
        )
        assert upload_resp.status_code == 201
        doc_id = upload_resp.json()["document_id"]

    # Step 2: Generate
    with patch("app.services.quiz_generator.QuizGeneratorService.rag_agent") as mock_rag, \
         patch("app.services.question_registry.get_question_registry"):
        
        mock_rag.generate_quiz.return_value = AsyncMock(
            quiz_id="quiz-1",
            num_questions=2,
            questions=[MagicMock(question_id="q1"), MagicMock(question_id="q2")]
        )()

        gen_resp = await client.post(
            "/quiz/generate",
            json={"document_id": doc_id, "difficulty": "medium"}
        )
        assert gen_resp.status_code == 201
        quiz_id = gen_resp.json()["quiz_id"]

    # Step 3: Retrieve
    with patch("app.services.quiz_generator.QuizGeneratorService.get_quiz") as mock_get:
        mock_get.return_value = MagicMock(quiz_id=quiz_id)
        get_resp = await client.get(f"/quiz/{quiz_id}")
        assert get_resp.status_code == 200


if __name__ == "__main__":
    pytest.main([__file__, "-v", "--tb=short"])