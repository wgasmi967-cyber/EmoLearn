"""
Flashcard generation and caching service.

Builds structured flashcards from course content, caches them in Firestore,
and records per-user progress for resume support and gamification.
"""

from __future__ import annotations

# pyright: reportMissingImports=false, reportUnknownVariableType=false, reportUnknownMemberType=false, reportUnknownArgumentType=false, reportUnknownParameterType=false

import json
import re
from datetime import datetime, timezone
from typing import cast

from google.cloud.firestore import DocumentSnapshot

from ..rag.rag_agent import RAGAgent
from ..rag.retriever import DocumentRetriever
from ..rag.vector_store import get_vector_store_manager_with_fallback
from ..schemas.course_schema import CourseMetadata
from ..schemas.flashcard_schema import (
    FlashcardItem,
    FlashcardProgressRecord,
    FlashcardResponse,
    FlashcardStored,
)
from ..schemas.quiz_schema import QuestionType
from .course_service import get_course_service
from .firebase_client import get_db
from .gamification_service import get_gamification_service
from loguru import logger


class FlashcardService:
    def _flashcard_key(self, course_id: str) -> str:
        return f"flashcards:{course_id}"

    def _progress_key(self, user_id: str, course_id: str) -> str:
        return f"{user_id}:{course_id}"

    def _normalize_language(self, language: str) -> str:
        return language if language in {"en", "fr", "ar"} else "en"

    def _normalize_difficulty(self, difficulty: str) -> str:
        return difficulty if difficulty in {"easy", "medium", "hard"} else "medium"

    def _topic_emoji(self, index: int) -> str:
        palette = ["📘", "🧠", "🔎", "✨", "📎", "🎯", "🧩", "🚀"]
        return palette[index % len(palette)]

    def _card_type_for_index(self, index: int) -> str:
        cycle = ["definition", "true_false", "fill_blank", "application"]
        return cycle[index % len(cycle)]

    def _estimated_study_time_seconds(self, total_cards: int) -> int:
        return max(90, total_cards * 75)

    def _build_retrieval_query(self, difficulty: str) -> str:
        difficulty_hints = {
            "easy": "basic definitions, key terms, simple facts",
            "medium": "core concepts, explanations, comparisons",
            "hard": "advanced concepts, analysis, real-world applications",
        }
        hint = difficulty_hints.get(difficulty, difficulty_hints["medium"])
        return (
            f"flashcard study points: {hint}. "
            "Include key definitions, true/false facts, fill-in-the-blank cues, and applied examples."
        )

    def _extract_json(self, raw_text: str) -> dict[str, object]:
        cleaned_text = re.sub(r"```(?:json)?|```", "", raw_text).strip()

        try:
            parsed = cast(object, json.loads(cleaned_text))
            if isinstance(parsed, dict):
                return cast(dict[str, object], parsed)
        except json.JSONDecodeError:
            pass

        match = re.search(r"\{[\s\S]*\}", cleaned_text)
        if match:
            parsed = cast(object, json.loads(match.group(0)))
            if isinstance(parsed, dict):
                return cast(dict[str, object], parsed)

        raise ValueError("No valid JSON found in flashcard response")

    def _payload_str(self, payload: dict[str, object], key: str, default: str = "") -> str:
        value = payload.get(key, default)
        if value is None:
            return default
        return str(value)

    def _payload_int(self, payload: dict[str, object], key: str, default: int) -> int:
        value = payload.get(key)
        if isinstance(value, int):
            return value
        if isinstance(value, str):
            try:
                return int(value)
            except ValueError:
                return default
        return default

    def _payload_list(self, payload: dict[str, object], key: str) -> list[object]:
        value = payload.get(key)
        return cast(list[object], value) if isinstance(value, list) else []

    def _build_prompt(
        self,
        *,
        course_text: str,
        metadata: CourseMetadata,
        language: str,
        difficulty: str,
    ) -> str:
        language_map = {"en": "English", "fr": "French", "ar": "Arabic"}
        language_label = language_map.get(language, "English")

        return f"""[INST] You are an expert learning designer.

Generate flashcards from this course in {language_label}.
Difficulty target: {difficulty}.

Strict requirements:
- Each flashcard front must be a short question or term, max 12 words.
- Each flashcard back must be a clear concise answer, max 30 words.
- Cover all key concepts.
- Vary question types: definitions, true/false, fill-in-the-blank, application-based.
- Return ONLY valid JSON with exactly this structure:
{{
  "courseId": "{metadata.course_id}",
  "title": "{metadata.course_title}",
  "generated_at": "ISO timestamp",
  "total_cards": 0,
  "flashcards": [
    {{
      "id": 1,
      "type": "definition | true_false | fill_blank | application",
      "front": "string",
      "back": "string",
      "hint": "optional short hint",
      "difficulty": "easy | medium | hard",
      "emoji": "one emoji"
    }}
  ],
  "estimated_study_time_seconds": 0,
  "topics_covered": ["string"]
}}

COURSE TITLE: {metadata.course_title}
COURSE DESCRIPTION: {metadata.course_description}
COURSE DETAILS: {json.dumps(metadata.course_details, ensure_ascii=False)}

COURSE CONTENT:
{course_text}

Return only JSON. [/INST]"""

    def _fallback_cards(self, metadata: CourseMetadata, difficulty: str) -> FlashcardResponse:
        topics = [item for item in metadata.course_details if str(item).strip()]
        if not topics:
            topics = [metadata.course_description or metadata.course_title]

        cards: list[FlashcardItem] = []
        for index, topic in enumerate(topics[:10], start=1):
            topic_text = str(topic).strip()
            cards.append(
                FlashcardItem(
                    id=index,
                    type=self._card_type_for_index(index - 1),
                    front=topic_text[:12] if len(topic_text.split()) <= 12 else "What is " + " ".join(topic_text.split()[:10]),
                    back=topic_text[:30],
                    hint=topic_text.split()[0] if topic_text.split() else None,
                    difficulty=difficulty,
                    emoji=self._topic_emoji(index - 1),
                )
            )

        return FlashcardResponse(
            courseId=metadata.course_id,
            title=metadata.course_title,
            generated_at=datetime.now(timezone.utc),
            total_cards=len(cards),
            flashcards=cards,
            estimated_study_time_seconds=self._estimated_study_time_seconds(len(cards)),
            topics_covered=topics[:8],
        )

    def _coerce_type(self, value: object | None, index: int) -> str:
        raw = str(value or "").strip().lower()
        if raw in {item.value for item in QuestionType}:
            return raw
        return self._card_type_for_index(index)

    def _response_from_payload(
        self,
        payload: dict[str, object],
        metadata: CourseMetadata,
        difficulty: str,
    ) -> FlashcardResponse:
        raw_cards = self._payload_list(payload, "flashcards")
        cards: list[FlashcardItem] = []
        for index, item in enumerate(raw_cards, start=1):
            if not isinstance(item, dict):
                continue
            card = cast(dict[str, object], item)
            cards.append(
                FlashcardItem(
                    id=self._payload_int(card, "id", index),
                    type=self._coerce_type(card.get("type"), index - 1),
                    front=self._payload_str(card, "front")[:80],
                    back=self._payload_str(card, "back")[:120],
                    hint=(self._payload_str(card, "hint")[:28] if card.get("hint") else None),
                    difficulty=self._normalize_difficulty(self._payload_str(card, "difficulty", difficulty)),
                    emoji=self._payload_str(card, "emoji", self._topic_emoji(index - 1))[:4],
                )
            )

        if not cards:
            return self._fallback_cards(metadata, difficulty)

        generated_at = payload.get("generated_at") or datetime.now(timezone.utc).isoformat()
        if isinstance(generated_at, str):
            try:
                generated_at_value = datetime.fromisoformat(generated_at.replace("Z", "+00:00"))
            except ValueError:
                generated_at_value = datetime.now(timezone.utc)
        else:
            generated_at_value = datetime.now(timezone.utc)

        raw_topics = self._payload_list(payload, "topics_covered")
        topics_covered = [str(item) for item in raw_topics] if raw_topics else [str(item) for item in metadata.course_details]
        topics_covered = [item for item in topics_covered if item.strip()][:12]

        return FlashcardResponse(
            courseId=self._payload_str(payload, "courseId", metadata.course_id),
            title=self._payload_str(payload, "title", metadata.course_title),
            generated_at=generated_at_value,
            total_cards=len(cards),
            flashcards=cards,
            estimated_study_time_seconds=self._payload_int(
                payload,
                "estimated_study_time_seconds",
                self._estimated_study_time_seconds(len(cards)),
            ),
            topics_covered=topics_covered,
        )

    async def generate_flashcards_payload(
        self,
        *,
        metadata: CourseMetadata,
        course_text: str,
        language: str = "en",
        difficulty: str = "medium",
    ) -> FlashcardResponse:
        normalized_language = self._normalize_language(language)
        normalized_difficulty = self._normalize_difficulty(difficulty)
        vector_manager = get_vector_store_manager_with_fallback()
        retriever = DocumentRetriever(vector_manager)
        rag_agent = RAGAgent(retriever=retriever)

        prompt = self._build_prompt(
            course_text=course_text[:14000],
            metadata=metadata,
            language=normalized_language,
            difficulty=normalized_difficulty,
        )

        try:
            raw_output = await rag_agent.generate_from_prompt(prompt)
            payload = self._extract_json(raw_output)
            return self._response_from_payload(payload, metadata, normalized_difficulty)
        except Exception as exc:
            logger.warning("Flashcard generation fallback used | course_id={} | error={}", metadata.course_id, exc)
            return self._fallback_cards(metadata, normalized_difficulty)

    async def get_flashcards(
        self,
        *,
        course_id: str,
        user_id: str,
        language: str = "en",
        difficulty: str = "medium",
        force_regenerate: bool = False,
        metadata_override: CourseMetadata | None = None,
    ) -> FlashcardStored:
        db = get_db()
        doc_ref = db.collection("courses").document(course_id)
        doc = cast(DocumentSnapshot, doc_ref.get())

        if not doc.exists:
            raise FileNotFoundError(f"Course not found: {course_id}")

        stored = doc.to_dict() or {}
        cached = stored.get("flashcards_cache")
        if cached and not force_regenerate:
            logger.info("Flashcard cache hit | course_id={}", course_id)
            return FlashcardStored.model_validate(cached)

        metadata = metadata_override
        if metadata is None:
            course_service = await get_course_service()
            metadata = await course_service.get_metadata_from_firebase(course_id)
            if metadata is None:
                raise FileNotFoundError(f"Course metadata not found: {course_id}")

        normalized_difficulty = self._normalize_difficulty(difficulty)

        vector_manager = get_vector_store_manager_with_fallback()
        retriever = DocumentRetriever(vector_manager)

        course_text = ""
        try:
            retrieval_query = self._build_retrieval_query(normalized_difficulty)
            chunks = retriever.retrieve(document_id=course_id, query=retrieval_query)
            course_text = "\n\n".join(chunk.page_content for chunk in chunks).strip()
        except Exception as exc:
            logger.warning("Flashcard retrieval failed | course_id={} | error={}", course_id, exc)

        if not course_text:
            chunks = vector_manager.get_all_chunks(course_id)
            course_text = "\n\n".join(chunk.page_content for chunk in chunks).strip()
        if not course_text:
            course_text = f"{metadata.course_title}\n{metadata.course_description}\n" + "\n".join(metadata.course_details)
        response = await self.generate_flashcards_payload(
            metadata=metadata,
            course_text=course_text,
            language=language,
            difficulty=difficulty,
        )

        stored_flashcards = response.model_dump(by_alias=True)
        stored_flashcards["created_by_user_id"] = user_id
        stored_flashcards["language"] = self._normalize_language(language)
        stored_flashcards["difficulty"] = normalized_difficulty
        stored_flashcards["generated_at"] = response.generated_at.isoformat()

        doc_ref.set({"flashcards_cache": stored_flashcards}, merge=True)
        logger.info("Flashcards stored | course_id={} | user_id={}", course_id, user_id)

        return FlashcardStored.model_validate(stored_flashcards)

    async def store_progress(
        self,
        *,
        course_id: str,
        user_id: str,
        known_cards: list[int],
        learning_cards: list[int],
        session_completed: bool,
        total_cards_reviewed: int,
        total_cards: int,
    ) -> FlashcardProgressRecord:
        db = get_db()
        progress_ref = (
            db.collection("users")
            .document(user_id)
            .collection("flashcard_sessions")
            .document(course_id)
        )

        record = FlashcardProgressRecord(
            courseId=course_id,
            userId=user_id,
            known_cards=sorted(set(known_cards)),
            learning_cards=sorted(set(learning_cards)),
            sessionCompleted=session_completed,
            totalCardsReviewed=total_cards_reviewed,
            totalCards=total_cards,
            updated_at=datetime.now(timezone.utc),
        )
        progress_ref.set(record.model_dump(by_alias=True), merge=True)
        return record

    async def complete_session(
        self,
        *,
        course_id: str,
        user_id: str,
        known_cards: list[int],
        learning_cards: list[int],
        total_cards_reviewed: int,
        total_cards: int,
    ) -> dict[str, object]:
        progress = await self.store_progress(
            course_id=course_id,
            user_id=user_id,
            known_cards=known_cards,
            learning_cards=learning_cards,
            session_completed=True,
            total_cards_reviewed=total_cards_reviewed,
            total_cards=total_cards,
        )

        gamification = await get_gamification_service()
        xp_change = await gamification.on_flashcard_session_completed(
            user_id=user_id,
            course_id=course_id,
            known_cards=len(set(known_cards)),
            learning_cards=len(set(learning_cards)),
            total_cards_reviewed=total_cards_reviewed,
        )

        return {
            "progress": progress.model_dump(by_alias=True),
            "gamification": xp_change.model_dump(),
        }


_flashcard_service_instance: FlashcardService | None = None


async def get_flashcard_service() -> FlashcardService:
    global _flashcard_service_instance
    if _flashcard_service_instance is None:
        _flashcard_service_instance = FlashcardService()
    return _flashcard_service_instance
