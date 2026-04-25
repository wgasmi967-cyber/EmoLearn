"""
app/services/course_service.py
────────────────────────────────────────────────────────────────────────────
Course metadata extraction and storage service.
Uses QuizGeneratorService for single-source generation.
────────────────────────────────────────────────────────────────────────────
"""

import json
import httpx

from app.schemas.course_schema import CourseMetadata
from app.services.quiz_generator import QuizGeneratorService
from app.services.firebase_client import get_db
from app.services.redis_client import get_redis, TTL_QUIZ_REGISTRY
from app.rag.vector_store import get_vector_store_manager_with_fallback
from app.utils.config import settings
from app.utils.logger import logger


class CourseService:
    """Service for managing course metadata and storage."""

    def __init__(self):
        self.headers = {
            "Authorization": f"Bearer {settings.HUGGINGFACE_TOKEN}",
            "Content-Type": "application/json",
        }
        self._quiz_generator = None
        logger.info("CourseService initialized")

    @property
    def quiz_generator(self) -> QuizGeneratorService:
        if self._quiz_generator is None:
            vs = get_vector_store_manager_with_fallback()
            self._quiz_generator = QuizGeneratorService(vs)
        return self._quiz_generator

    @staticmethod
    def _cache_key(course_id: str) -> str:
        return f"coursemeta:{course_id}"

    async def _call_hf_api(self, prompt: str) -> str:
        if settings.HF_INFERENCE_ENDPOINT:
            url = settings.HF_INFERENCE_ENDPOINT
        else:
            url = "https://router.huggingface.co/v1/chat/completions"

        payload = {
            "model": settings.LLM_MODEL_NAME,
            "messages": [{"role": "user", "content": prompt}],
            "max_tokens": settings.LLM_MAX_NEW_TOKENS,
            "temperature": settings.LLM_TEMPERATURE,
        }

        async with httpx.AsyncClient(timeout=120.0) as client:
            for attempt in range(1, 4):
                response = await client.post(url=url, headers=self.headers, json=payload)
                if response.status_code == 200:
                    data = response.json()
                    return data["choices"][0]["message"]["content"]
                elif response.status_code == 503:
                    import asyncio
                    await asyncio.sleep(20)
                    continue
                else:
                    raise RuntimeError(f"HF API error: {response.status_code} — {response.text}")

        raise RuntimeError("HF call failed after 3 attempts")

    def _build_metadata_prompt(self, text: str, filename: str) -> str:
        sample = text[:2000]
        return f"""[INST] Extract course metadata. JSON only:

{{
  "course_title": "Title",
  "course_instructor": null,
  "course_description": "Description",
  "course_details": ["topic1", "topic2", "topic3"]
}}

Filename: {filename}
Sample: {sample}
[/INST]"""

    def _extract_json(self, raw_text: str) -> dict:
        import re
        cleaned = re.sub(r"```(?:json)?|```", "", raw_text).strip()
        try:
            return json.loads(cleaned)
        except json.JSONDecodeError:
            match = re.search(r"\{[\s\S]*\}", cleaned)
            if match:
                return json.loads(match.group(0))
        raise ValueError(f"Invalid JSON: {raw_text[:200]}")

    async def extract_course_package(self, document_id: str, text: str, filename: str) -> CourseMetadata:
        """Extract course metadata and starter questions in one HF call."""
        logger.info(f"Extracting course package | document_id={document_id}")

        try:
            prompt = self._build_course_package_prompt(text, filename)
            raw_output = await self._call_hf_api(prompt)

            raw_json = self._extract_json(raw_output)
            try:
                if isinstance(raw_json, str):
                    raw_json = json.loads(raw_json)
            except json.JSONDecodeError as e:
                logger.error(f"Failed to parse JSON string in course package: {str(e)}")
                raise ValueError("Invalid JSON format in LLM response")

            starter_questions = []
            for q_data in raw_json.get("starter_questions", [])[:2]:
                q_type_value = q_data.get("type", "prompt")
                starter_questions.append(
                    Question(
                        type=QuestionType(q_type_value) if q_type_value in {t.value for t in QuestionType} else QuestionType.PROMPT,
                        question=q_data.get("question", ""),
                        options=q_data.get("options"),
                        correct_answer=q_data.get("correct_answer", ""),
                        explanation=q_data.get("explanation", "No explanation provided."),
                        hint=q_data.get("hint"),
                    )
                )

            metadata = CourseMetadata(
                course_id=document_id,
                course_title=raw_json.get("course_title", "Unknown Course"),
                course_instructor=raw_json.get("course_instructor"),
                course_description=raw_json.get("course_description", "No description available"),
                course_details=raw_json.get("course_details", []),
                starter_questions=starter_questions,
            )

            logger.info(
                f"Course package extracted | document_id={document_id} | "
                f"title={metadata.course_title} | starter_questions={len(starter_questions)}"
            )
            return metadata

        except Exception as e:
            logger.error(f"Course package extraction failed: {str(e)}")
            return CourseMetadata(
                course_id=document_id,
                course_title=filename.replace(".pdf", "").replace("_", " ").strip(),
                course_instructor=None,
                course_description="Course content uploaded to EmoLearn platform",
                course_details=["General course content"],
                starter_questions=[],
            )

    async def extract_metadata(self, document_id: str, text: str, filename: str) -> CourseMetadata:
        logger.info(f"Extracting metadata | document_id={document_id}")

        try:
            prompt = self._build_metadata_prompt(text, filename)
            raw = await self._call_hf_api(prompt)
            meta = self._extract_json(raw)

            pool = await self.quiz_generator.generate_question_pool(document_id)

            return CourseMetadata(
                course_id=document_id,
                course_title=meta.get("course_title", filename),
                course_instructor=meta.get("course_instructor"),
                course_description=meta.get("course_description", ""),
                course_details=meta.get("course_details", []),
                question_pool=pool,
            )
        except Exception as e:
            logger.error(f"Extraction failed: {e}")
            return CourseMetadata(
                course_id=document_id,
                course_title=filename.replace(".pdf", ""),
                course_instructor=None,
                course_description="Course content",
                course_details=["General"],
                question_pool=[],
            )

    async def store_metadata_in_firebase(self, metadata: CourseMetadata) -> bool:
        try:
            db = get_db()
            db.collection("courses").document(metadata.course_id).set(
                metadata.to_firestore_dict()
            )
            redis = await get_redis()
            await redis.set_json(self._cache_key(metadata.course_id), metadata.to_firestore_dict(), ttl=TTL_QUIZ_REGISTRY)
            logger.info(f"Stored | course_id={metadata.course_id} | pool_size={len(metadata.question_pool)}")
            return True
        except Exception as e:
            logger.error(f"Store failed: {e}")
            return False

    async def get_metadata_from_firebase(self, course_id: str) -> CourseMetadata | None:
        try:
            redis = await get_redis()
            cached = await redis.get_json(self._cache_key(course_id))
            if cached:
                return CourseMetadata.from_firestore_dict(cached)

            db = get_db()
            doc = db.collection("courses").document(course_id).get()
            if doc.exists:
                meta = CourseMetadata.from_firestore_dict(doc.to_dict())
                await redis.set_json(self._cache_key(course_id), meta.to_firestore_dict(), ttl=TTL_QUIZ_REGISTRY)
                return meta
            return None
        except Exception as e:
            logger.error(f"Get failed: {e}")
            return None


_course_service_instance = None


async def get_course_service() -> CourseService:
    global _course_service_instance
    if _course_service_instance is None:
        _course_service_instance = CourseService()
    return _course_service_instance