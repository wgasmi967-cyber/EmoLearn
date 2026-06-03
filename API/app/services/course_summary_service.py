"""
app/services/course_summary_service.py
────────────────────────────────────────────────────────────
Course cheatsheet generation and caching.

Builds a structured summary from stored course chunks, caches it in
Firestore, and returns a stable response contract for the frontend.
────────────────────────────────────────────────────────────
"""

from __future__ import annotations

import json
import re
from datetime import datetime, timezone
from typing import Any, Optional

from app.rag.rag_agent import RAGAgent
from app.rag.retriever import DocumentRetriever
from app.rag.vector_store import get_vector_store_manager_with_fallback
from app.schemas.course_schema import CourseMetadata
from app.schemas.course_summary_schema import (
    CourseSummaryResponse,
    CourseSummaryStored,
    SummaryCheatsheet,
    SummaryConcept,
    SummaryFormulaOrSyntax,
)
from app.services.course_service import get_course_service
from app.services.firebase_client import get_db
from app.utils.logger import logger


class CourseSummaryService:
    def _summary_key(self, course_id: str) -> str:
        return f"summary:{course_id}"

    def _normalize_language(self, language: str) -> str:
        return language if language in {"en", "fr", "ar"} else "en"

    def _build_retrieval_query(self, metadata: CourseMetadata) -> str:
        title = (metadata.course_title or "").strip()
        description = (metadata.course_description or "").strip()
        topics = ", ".join(str(item) for item in metadata.course_details if str(item).strip())
        base = "course summary key points, definitions, rules, formulas, and takeaways"
        parts = [base]
        if title:
            parts.append(f"title: {title}")
        if description:
            parts.append(f"description: {description}")
        if topics:
            parts.append(f"topics: {topics}")
        return " | ".join(parts)

    def _emoji_for_course(self, metadata: CourseMetadata) -> str:
        if metadata.category:
            mapping = {
                "science": "🧪",
                "art": "🎨",
                "technology": "💻",
                "language": "🗣️",
            }
            return mapping.get(metadata.category.value, "📚")

        title = (metadata.course_title or "").lower()
        if any(word in title for word in ["math", "physics", "science", "chem", "bio"]):
            return "🧪"
        if any(word in title for word in ["art", "design", "draw", "music"]):
            return "🎨"
        if any(word in title for word in ["code", "python", "software", "computer", "tech"]):
            return "💻"
        if any(word in title for word in ["english", "franc", "arab", "spanish", "language"]):
            return "🗣️"
        return "📚"

    def _difficulty_color(self, text: str, section_count: int) -> str:
        word_count = len(text.split())
        if word_count < 900 and section_count <= 4:
            return "green"
        if word_count < 2200 and section_count <= 8:
            return "yellow"
        return "red"

    def _estimated_read_time_seconds(self, text: str) -> int:
        word_count = len(text.split())
        minutes = max(1, round(word_count / 180))
        return int(minutes * 60)

    def _extract_json(self, raw_text: str) -> dict[str, Any]:
        cleaned_text = re.sub(r"```(?:json)?|```", "", raw_text).strip()

        try:
            parsed = json.loads(cleaned_text)
            if isinstance(parsed, dict):
                return parsed
        except json.JSONDecodeError:
            pass

        match = re.search(r"\{[\s\S]*\}", cleaned_text)
        if match:
            parsed = json.loads(match.group(0))
            if isinstance(parsed, dict):
                return parsed

        raise ValueError("No valid JSON found in summary response")

    def _course_prompt(self, *, course_text: str, metadata: CourseMetadata, language: str) -> str:
        language_map = {"en": "English", "fr": "French", "ar": "Arabic"}
        language_label = language_map.get(language, "English")

        return f"""[INST] You are an expert teacher.

Summarize this course as a cheatsheet in {language_label}.
Include only: key concepts, must-know definitions, important rules, quick tips, and a 3-line takeaway.
Be concise. No fluff.

Return ONLY valid JSON with exactly this structure:
{{
  "courseId": "{metadata.course_id}",
  "title": "{metadata.course_title}",
  "emoji": "one emoji",
  "generated_at": "ISO timestamp",
  "cheatsheet": {{
    "key_concepts": [{{"term": "string", "definition": "max 20 words"}}],
    "must_know_rules": ["short rule, max 15 words"],
    "quick_tips": ["actionable tip, max 15 words"],
    "key_formula_or_syntax": [{{"label": "string", "value": "string"}}],
    "takeaway": "3 sentences max"
  }},
  "difficulty_color": "green | yellow | red",
  "estimated_read_time_seconds": 0,
  "sections_covered": ["string"]
}}

COURSE TITLE: {metadata.course_title}
COURSE DESCRIPTION: {metadata.course_description}
COURSE DETAILS: {json.dumps(metadata.course_details, ensure_ascii=False)}

COURSE CONTENT:
{course_text}

Return only JSON. [/INST]"""

    def _fallback_summary(self, metadata: CourseMetadata, course_text: str, language: str) -> CourseSummaryResponse:
        details = [item for item in metadata.course_details if str(item).strip()]
        if not details:
            details = [metadata.course_description] if metadata.course_description else [metadata.course_title]

        key_concepts = [
            SummaryConcept(term=str(item)[:40], definition=str(item)[:80])
            for item in details[:6]
        ]
        quick_tips = [
            f"Review {item[:30]}".strip()
            for item in details[:4]
        ]
        takeaway = metadata.course_description or f"{metadata.course_title} explained through core ideas and practice."

        cheatsheet = SummaryCheatsheet(
            key_concepts=key_concepts,
            must_know_rules=[f"Remember {item[:35]}" for item in details[:4]],
            quick_tips=quick_tips,
            key_formula_or_syntax=[],
            takeaway=takeaway[:260],
        )

        return CourseSummaryResponse(
            courseId=metadata.course_id,
            title=metadata.course_title,
            emoji=self._emoji_for_course(metadata),
            generated_at=datetime.now(timezone.utc),
            cheatsheet=cheatsheet,
            difficulty_color=self._difficulty_color(course_text, len(details)),
            estimated_read_time_seconds=self._estimated_read_time_seconds(course_text),
            sections_covered=details[:8],
        )

    def _response_from_payload(self, payload: dict[str, Any], metadata: CourseMetadata, course_text: str) -> CourseSummaryResponse:
        cheatsheet_data = payload.get("cheatsheet", {}) if isinstance(payload, dict) else {}

        key_concepts = [
            SummaryConcept(**item)
            for item in cheatsheet_data.get("key_concepts", [])[:6]
            if isinstance(item, dict)
        ]
        formulas = [
            SummaryFormulaOrSyntax(**item)
            for item in cheatsheet_data.get("key_formula_or_syntax", [])
            if isinstance(item, dict)
        ]

        generated_at = payload.get("generated_at") or datetime.now(timezone.utc).isoformat()
        if isinstance(generated_at, str):
            try:
                generated_at_value = datetime.fromisoformat(generated_at.replace("Z", "+00:00"))
            except ValueError:
                generated_at_value = datetime.now(timezone.utc)
        else:
            generated_at_value = datetime.now(timezone.utc)

        return CourseSummaryResponse(
            courseId=str(payload.get("courseId", metadata.course_id)),
            title=str(payload.get("title", metadata.course_title)),
            emoji=str(payload.get("emoji", self._emoji_for_course(metadata))),
            generated_at=generated_at_value,
            cheatsheet=SummaryCheatsheet(
                key_concepts=key_concepts,
                must_know_rules=[str(item) for item in cheatsheet_data.get("must_know_rules", [])][:10],
                quick_tips=[str(item) for item in cheatsheet_data.get("quick_tips", [])][:10],
                key_formula_or_syntax=formulas,
                takeaway=str(cheatsheet_data.get("takeaway", ""))[:320],
            ),
            difficulty_color=str(payload.get("difficulty_color", self._difficulty_color(course_text, len(metadata.course_details)) or "yellow")),
            estimated_read_time_seconds=int(payload.get("estimated_read_time_seconds", self._estimated_read_time_seconds(course_text))),
            sections_covered=[str(item) for item in payload.get("sections_covered", metadata.course_details)][:12],
        )

    async def generate_summary_payload(
        self,
        *,
        metadata: CourseMetadata,
        course_text: str,
        language: str = "en",
    ) -> CourseSummaryResponse:
        normalized_language = self._normalize_language(language)
        vector_manager = get_vector_store_manager_with_fallback()
        retriever = DocumentRetriever(vector_manager)
        rag_agent = RAGAgent(retriever=retriever)

        prompt = self._course_prompt(
            course_text=course_text[:12000],
            metadata=metadata,
            language=normalized_language,
        )

        try:
            raw_output = await rag_agent.generate_from_prompt(prompt)
            payload = self._extract_json(raw_output)
            return self._response_from_payload(payload, metadata, course_text)
        except Exception as exc:
            logger.warning("Summary generation fallback used | course_id={} | error={}", metadata.course_id, exc)
            return self._fallback_summary(metadata, course_text, normalized_language)

    async def get_summary(
        self,
        *,
        course_id: str,
        user_id: str,
        language: str = "en",
        force_regenerate: bool = False,
        metadata_override: CourseMetadata | None = None,
    ) -> CourseSummaryStored:
        db = get_db()
        doc_ref = db.collection("courses").document(course_id)
        doc = doc_ref.get()

        if not doc.exists:
            raise FileNotFoundError(f"Course not found: {course_id}")

        stored = doc.to_dict() or {}
        cached = stored.get("summary_cache")
        if cached and not force_regenerate:
            logger.info("Summary cache hit | course_id={}", course_id)
            return CourseSummaryStored.model_validate(cached)

        metadata = metadata_override
        if metadata is None:
            course_service = await get_course_service()
            metadata = await course_service.get_metadata_from_firebase(course_id)
            if metadata is None:
                raise FileNotFoundError(f"Course metadata not found: {course_id}")

        vector_manager = get_vector_store_manager_with_fallback()
        retriever = DocumentRetriever(vector_manager)

        course_text = ""
        try:
            retrieval_query = self._build_retrieval_query(metadata)
            chunks = retriever.retrieve(document_id=course_id, query=retrieval_query)
            course_text = "\n\n".join(chunk.page_content for chunk in chunks).strip()
        except Exception as exc:
            logger.warning("Summary retrieval failed | course_id={} | error={}", course_id, exc)

        if not course_text:
            chunks = vector_manager.get_all_chunks(course_id)
            course_text = "\n\n".join(chunk.page_content for chunk in chunks).strip()
        if not course_text:
            course_text = f"{metadata.course_title}\n{metadata.course_description}\n" + "\n".join(metadata.course_details)
        response = await self.generate_summary_payload(
            metadata=metadata,
            course_text=course_text,
            language=language,
        )

        stored_summary = response.model_dump(by_alias=True)
        stored_summary["created_by_user_id"] = user_id
        stored_summary["generated_at"] = response.generated_at.isoformat()

        doc_ref.set({"summary_cache": stored_summary}, merge=True)
        logger.info("Summary stored | course_id={} | user_id={}", course_id, user_id)

        return CourseSummaryStored.model_validate(stored_summary)


_course_summary_service_instance: Optional[CourseSummaryService] = None


async def get_course_summary_service() -> CourseSummaryService:
    global _course_summary_service_instance
    if _course_summary_service_instance is None:
        _course_summary_service_instance = CourseSummaryService()
    return _course_summary_service_instance
