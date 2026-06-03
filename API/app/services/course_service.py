"""
app/services/course_service.py
────────────────────────────────────────────────────────────
Course metadata extraction and storage service.

Handles:
  1. Extract course metadata from document text using LLM
  2. Store course metadata in Firebase
  3. Retrieve course metadata from Firebase

Uses the same RAG agent for LLM calls (HuggingFace router).
────────────────────────────────────────────────────────────
"""

import json
import httpx
from app.schemas.course_schema import CourseMetadata
from app.schemas.quiz_schema import Question, QuestionType
from app.services.firebase_client import get_db
from app.services.redis_client import get_redis, TTL_QUIZ_REGISTRY
from app.rag.vector_store import get_vector_store_manager_with_fallback
from app.utils.config import settings
from app.utils.logger import logger


class CourseService:
    """
    Service for managing course metadata extraction and storage.
    """

    def __init__(self):
        api_key = settings.LLM_API_KEY or settings.HUGGINGFACE_TOKEN
        self.headers = {
            "Authorization": f"Bearer {api_key}",
            "Content-Type": "application/json",
        }
        logger.info("CourseService initialized")

    @staticmethod
    def _cache_key(course_id: str) -> str:
        return f"coursemeta:{course_id}"

    async def _call_hf_api(self, prompt: str) -> str:
        """Call HuggingFace API and return the generated text."""
        if settings.LLM_API_BASE_URL:
            url = settings.LLM_API_BASE_URL
        elif settings.HF_INFERENCE_ENDPOINT:
            url = settings.HF_INFERENCE_ENDPOINT
        else:
            url = "https://router.huggingface.co/v1/chat/completions"

        payload = {
            "model": settings.LLM_MODEL_NAME,
            "messages": [
                {"role": "user", "content": prompt}
            ],
            "max_tokens": settings.LLM_MAX_NEW_TOKENS,
            "temperature": settings.LLM_TEMPERATURE,
        }

        logger.info(f"Calling HF API | url={url}")

        async with httpx.AsyncClient(timeout=120.0) as client:
            for attempt in range(1, 4):
                logger.info(f"HF call attempt {attempt}/3")
                response = await client.post(url=url, headers=self.headers, json=payload)
                logger.info(f"HF raw response ({response.status_code}): {response.text[:200]}")
                data = response.json()

                if "choices" in data:
                    message = data["choices"][0]["message"]
                    content = message.get("content")
                    if isinstance(content, dict):
                        generated_text = content.get("content", "")
                    else:
                        generated_text = content or ""
                    logger.info(f"HF call successful | length={len(generated_text)} chars")
                    return generated_text

                elif response.status_code == 503:
                    import asyncio
                    await asyncio.sleep(60)
                    continue

                elif response.status_code == 401:
                    raise RuntimeError(
                        "LLM API: 401 Unauthorized. "
                        "Set a valid LLM_API_KEY in API/.env."
                    )

                elif response.status_code == 429:
                    import asyncio
                    await asyncio.sleep(60)
                    continue

                else:
                    raise RuntimeError(f"LLM API error: {response.status_code} — {response.text}")

        raise RuntimeError("HF call failed after 3 attempts")

    def _build_course_package_prompt(self, text: str, filename: str) -> str:
        """Build a prompt that extracts metadata and the first two starter questions."""
        sample_text = text[:2000]

        prompt = f"""[INST] You are an expert at extracting course metadata and starter quiz questions from educational documents.

Analyze this document and return ONLY valid JSON with this exact structure:

DOCUMENT SAMPLE:
{sample_text}

FILENAME: {filename}

Return ONLY valid JSON, no explanation, no markdown:
{{
  "course_title": "The main title or subject of the course",
    "category": "One of: science, art, technology, language",
  "course_instructor": "The instructor/author name if mentioned, or null if not found",
  "course_description": "A 1-2 sentence description of what this course covers",
  "course_details": ["Key topic 1", "Key topic 2", "Key topic 3"],
  "starter_questions": [
    {{
      "type": "radio",
      "question": "Question text",
      "options": ["A", "B", "C", "D"],
      "correct_answer": "A",
      "explanation": "Why this answer is correct",
      "hint": "Optional hint"
    }},
    {{
      "type": "fill_blank",
      "question": "The ___ is ...",
      "options": null,
      "correct_answer": "answer",
      "explanation": "Why this answer is correct",
      "hint": null
    }}
  ]
}}

Requirements:
- course_title: Must be a clear, descriptive title. If not found explicitly, infer from content.
- course_instructor: Can be null if not found in document.
- course_description: Should summarize the main topics/objectives.
- course_details: A list of 3-5 main topics or key points covered in the document.
- starter_questions: Exactly 2 starter questions, grounded in the document content, easy-to-medium difficulty, and suitable for the session start.
- For radio questions, provide exactly 4 options.
- For fill_blank or prompt questions, set options to null.
- Return ONLY the JSON, no other text. [/INST]"""

        return prompt

    def _extract_json(self, raw_text: str) -> dict:
        """Extract JSON from LLM response."""
        import re

        if not isinstance(raw_text, str):
            raise TypeError(f"Expected string LLM output, got {type(raw_text).__name__}")

        cleaned_text = re.sub(r"```(?:json)?|```", "", raw_text).strip()

        try:
            parsed = json.loads(cleaned_text)
            if isinstance(parsed, dict):
                return parsed
            raise ValueError("LLM output JSON must be an object")
        except json.JSONDecodeError:
            pass

        match = re.search(r"\{[\s\S]*?\}", cleaned_text)
        if match:
            try:
                parsed = json.loads(match.group(0))
                if isinstance(parsed, dict):
                    return parsed
                raise ValueError("LLM output JSON must be an object")
            except json.JSONDecodeError:
                pass

        raise ValueError(f"No valid JSON found in metadata extraction response: {raw_text[:300]}")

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
                category=CourseMetadata.parse_category(raw_json.get("category")) or CourseMetadata.infer_category(
                    course_title=raw_json.get("course_title", "Unknown Course"),
                    course_description=raw_json.get("course_description", "No description available"),
                    course_details=raw_json.get("course_details", []),
                ),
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
                category=CourseMetadata.infer_category(
                    course_title=filename.replace(".pdf", "").replace("_", " ").strip(),
                    course_description="Course content uploaded to EmoLearn platform",
                    course_details=["General course content"],
                ),
            )

    async def increment_visitors(self, course_id: str) -> None:
        """Increment the visitors count for a course."""
        db = get_db()
        try:
            from firebase_admin import firestore
            await db.collection("courses").document(course_id).set(
                {"visitors_count": firestore.Increment(1)},
                merge=True,
            )
        except Exception as e:
            logger.warning(f"Failed to increment visitors for {course_id}: {e}")

    async def increment_learners(self, course_id: str, user_id: str) -> None:
        """Increment the learners count for a course if the user is new."""
        db = get_db()
        try:
            from firebase_admin import firestore
            from datetime import datetime
            learner_ref = db.collection("courses").document(course_id).collection("learners").document(user_id)

            @firestore.transactional
            def work(transaction):
                snapshot = learner_ref.get(transaction=transaction)
                if getattr(snapshot, "exists", False):
                    return False
                transaction.set(learner_ref, {"started_at": datetime.utcnow().isoformat()})
                transaction.set(
                    db.collection("courses").document(course_id),
                    {"learners_count": firestore.Increment(1)},
                    merge=True,
                )
                return True

            transaction = db.transaction()
            await asyncio.to_thread(work, transaction)
        except Exception as e:
            logger.warning(f"Failed to increment learners for {course_id}: {e}")

    async def extract_metadata(self, document_id: str, text: str, filename: str) -> CourseMetadata:
        """
        Extract course metadata from document text using LLM.

        Args:
            document_id: The document ID
            text: Full extracted text from PDF
            filename: Original filename

        Returns:
            CourseMetadata object
        """
        logger.info(f"Extracting course metadata | document_id={document_id}")

        try:
            return await self.extract_course_package(document_id, text, filename)

        except Exception as e:
            logger.error(f"Metadata extraction failed: {e}")
            return CourseMetadata(
                course_id=document_id,
                course_title=filename.replace(".pdf", "").replace("_", " ").strip(),
                course_instructor=None,
                course_description="Course content uploaded to EmoLearn platform",
                course_details=["General course content"],
                starter_questions=[],
                category=CourseMetadata.infer_category(
                    course_title=filename.replace(".pdf", "").replace("_", " ").strip(),
                    course_description="Course content uploaded to EmoLearn platform",
                    course_details=["General course content"],
                ),
            )

    async def store_metadata_in_firebase(self, metadata: CourseMetadata) -> bool:
        """
        Store course metadata in Firebase.

        Storage structure:
          /courses/{course_id}/metadata

        Args:
            metadata: CourseMetadata object

        Returns:
            True if storage succeeded
        """
        try:
            db = get_db()
            
            db.collection("courses").document(metadata.course_id).set(
                metadata.to_firestore_dict()
            )
            redis_client = await get_redis()
            await redis_client.set_json(
                self._cache_key(metadata.course_id),
                metadata.to_firestore_dict(),
                ttl=TTL_QUIZ_REGISTRY,
            )

            logger.info(f"Course metadata stored in Firebase | course_id={metadata.course_id}")
            return True

        except Exception as e:
            logger.error(f"Failed to store course metadata in Firebase: {e}")
            return False

    async def get_metadata_from_firebase(self, course_id: str) -> CourseMetadata | None:
        """
        Retrieve course metadata from Firebase.

        Args:
            course_id: The course ID

        Returns:
            CourseMetadata if found, None otherwise
        """
        try:
            redis_client = await get_redis()
            cached = await redis_client.get_json(self._cache_key(course_id))
            if cached:
                return CourseMetadata.from_firestore_dict(cached)

            db = get_db()
            doc = db.collection("courses").document(course_id).get()

            if doc.exists:
                metadata = CourseMetadata.from_firestore_dict(doc.to_dict())
                await redis_client.set_json(
                    self._cache_key(course_id),
                    metadata.to_firestore_dict(),
                    ttl=TTL_QUIZ_REGISTRY,
                )
                logger.info(f"Course metadata retrieved from Firebase | course_id={course_id}")
                return metadata

            logger.warning(f"Course metadata not found | course_id={course_id}")
            return None

        except Exception as e:
            logger.error(f"Failed to retrieve course metadata from Firebase: {e}")
            return None


_course_service_instance = None


async def get_course_service() -> CourseService:
    """Get or create singleton CourseService instance."""
    global _course_service_instance
    if _course_service_instance is None:
        _course_service_instance = CourseService()
    return _course_service_instance
