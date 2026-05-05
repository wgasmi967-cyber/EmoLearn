import pytest
import httpx

from app.services.course_service import CourseService


@pytest.fixture
def service():
    return CourseService()


def test_extract_json_parses_plain_object(service):
    raw = """
    {
      "course_title": "Intro to AI",
      "course_instructor": "Dr. Smith",
      "course_description": "An introduction to AI."
    }
    """

    parsed = service._extract_json(raw)

    assert isinstance(parsed, dict)
    assert parsed.get("course_title") == "Intro to AI"
    assert parsed.get("course_instructor") == "Dr. Smith"


def test_extract_json_parses_markdown_fenced_object(service):
    raw = """```json
    {
      "course_title": "Data Science",
      "course_instructor": null,
      "course_description": "Data science fundamentals."
    }
    ```"""

    parsed = service._extract_json(raw)

    assert isinstance(parsed, dict)
    assert parsed.get("course_title") == "Data Science"
    assert parsed.get("course_instructor") is None


@pytest.mark.asyncio
async def test_call_hf_api_for_metadata_handles_string_content(monkeypatch):
    service = CourseService()

    class FakeResponse:
        status_code = 200
        text = "ok"

        def json(self):
            return {
                "choices": [
                    {
                        "message": {
                            "content": '{"course_title": "AI 101"}'
                        }
                    }
                ]
            }

    class FakeAsyncClient:
        def __init__(self, *args, **kwargs):
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, exc_type, exc, tb):
            return False

        async def post(self, *args, **kwargs):
            return FakeResponse()

    monkeypatch.setattr(httpx, "AsyncClient", FakeAsyncClient)

    result = await service._call_hf_api_for_metadata("prompt")

    assert result == '{"course_title": "AI 101"}'
