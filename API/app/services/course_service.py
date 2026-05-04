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
import time
from datetime import datetime

from app.schemas.course_schema import CourseMetadata
from app.services.firebase_client import get_db
from app.utils.config import settings
from app.utils.logger import logger


class CourseService:
    """
    Service for managing course metadata extraction and storage.
    """

    def __init__(self):
        self.headers = {
            "Authorization": f"Bearer {settings.HUGGINGFACE_TOKEN}",
            "Content-Type": "application/json",
        }
        logger.info("CourseService initialized")

    async def _call_hf_api_for_metadata(self, prompt: str) -> str:
        """
        Call HuggingFace API to extract metadata.
        Same as RAG agent but returns parsed metadata JSON.
        """
        if settings.HF_INFERENCE_ENDPOINT:
            url = settings.HF_INFERENCE_ENDPOINT
        else:
            url = "https://router.huggingface.co/v1/chat/completions"

        payload = {
            "model": f"{settings.LLM_MODEL_NAME}:fastest",
            "messages": [
                {"role": "user", "content": prompt}
            ],
            "max_tokens": settings.LLM_MAX_NEW_TOKENS,
            "temperature": settings.LLM_TEMPERATURE,
        }

        logger.info(f"Calling HF API for metadata extraction | url={url}")

        async with httpx.AsyncClient(timeout=120.0) as client:
            for attempt in range(1, 4):
                logger.info(f"Metadata extraction attempt {attempt}/3")

                response = await client.post(url=url, headers=self.headers, json=payload)

                if response.status_code == 200:
                    data = response.json()
                    generated_text = data["choices"][0]["message"]["content"]
                    logger.info(f"Metadata extraction successful | length={len(generated_text)} chars")
                    return generated_text

                elif response.status_code == 503:
                    logger.warning("Model loading, waiting 20s...")
                    time.sleep(20)
                    continue

                elif response.status_code == 401:
                    raise RuntimeError("HuggingFace API: 401 Unauthorized")

                elif response.status_code == 429:
                    logger.warning("Rate limit hit, waiting 60s...")
                    time.sleep(60)
                    continue

                else:
                    raise RuntimeError(f"HF API error: {response.status_code}")

        raise RuntimeError("Metadata extraction failed after 3 attempts")

    def _build_metadata_extraction_prompt(self, text: str, filename: str) -> str:
        """
        Build prompt to extract course metadata from document text.
        """
        # Take first 2000 chars for analysis
        sample_text = text[:2000]

        prompt = f"""[INST] You are an expert at extracting course metadata from educational documents.

Analyze this document and extract the following metadata:

DOCUMENT SAMPLE:
{sample_text}

FILENAME: {filename}

EXTRACT and return ONLY valid JSON (no explanation, no markdown):
{
  "course_title": "The main title or subject of the course",
  "course_instructor": "The instructor/author name if mentioned, or null if not found",
  "course_description": "A 1-2 sentence description of what this course covers",
  "course_details": ["Key topic 1", "Key topic 2", "Key topic 3"]
}

Requirements:
- course_title: Must be a clear, descriptive title. If not found explicitly, infer from content.
- course_instructor: Can be null if not found in document.
- course_description: Should summarize the main topics/objectives.
- course_details: A list of 3-5 main topics or key points covered in the document.
- Return ONLY the JSON, no other text. [/INST]"""

        return prompt

    def _extract_json(self, raw_text: str) -> dict:
        """Extract JSON from LLM response."""
        import re
        
        # Try direct JSON parse
        try:
            return json.loads(raw_text.strip())
        except json.JSONDecodeError:
            pass

        # Try finding {} block
        for match in re.findall(r'\{[\s\S]*\}', raw_text):
            try:
                return json.loads(match)
            except json.JSONDecodeError:
                continue

        raise ValueError(f"No valid JSON found in metadata extraction response: {raw_text[:300]}")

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
            # Build prompt and call LLM
            prompt = self._build_metadata_extraction_prompt(text, filename)
            raw_output = await self._call_hf_api_for_metadata(prompt)

            # Parse JSON response
            raw_json = self._extract_json(raw_output)

            # Build CourseMetadata object
            metadata = CourseMetadata(
                course_id=document_id,
                course_title=raw_json.get("course_title", "Unknown Course"),
                course_instructor=raw_json.get("course_instructor"),
                course_description=raw_json.get("course_description", "No description available"),
                course_details=raw_json.get("course_details", []),
            )

            logger.info(
                f"Metadata extracted | document_id={document_id} | "
                f"title={metadata.course_title} | "
                f"instructor={metadata.course_instructor}"
            )
            return metadata

        except Exception as e:
            logger.error(f"Metadata extraction failed: {e}")
            # Fallback to default metadata
            return CourseMetadata(
                course_id=document_id,
                course_title=filename.replace(".pdf", "").replace("_", " ").strip(),
                course_instructor=None,
                course_description="Course content uploaded to EmoLearn platform",
                course_details=["General course content"],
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
            
            # Store in Firestore under courses collection
            db.collection("courses").document(metadata.course_id).set(
                metadata.to_firestore_dict()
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
            db = get_db()
            doc = db.collection("courses").document(course_id).get()

            if doc.exists:
                metadata = CourseMetadata.from_firestore_dict(doc.to_dict())
                logger.info(f"Course metadata retrieved from Firebase | course_id={course_id}")
                return metadata

            logger.warning(f"Course metadata not found | course_id={course_id}")
            return None

        except Exception as e:
            logger.error(f"Failed to retrieve course metadata from Firebase: {e}")
            return None


# Module-level convenience function
_course_service_instance = None


async def get_course_service() -> CourseService:
    """Get or create singleton CourseService instance."""
    global _course_service_instance
    if _course_service_instance is None:
        _course_service_instance = CourseService()
    return _course_service_instance
