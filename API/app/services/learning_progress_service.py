from __future__ import annotations

import asyncio
from datetime import datetime, timezone
from typing import Any, Optional

from firebase_admin import firestore

from app.services.firebase_client import get_db
from app.services.gamification_service import get_gamification_service
from app.utils.logger import logger


COURSE_COMPLETION_QUESTION_THRESHOLD = 10


class LearningProgressService:
    def __init__(self, db: Any | None = None):
        self._db = db or get_db()

    def _doc_ref(self, user_id: str, course_id: str):
        return self._db.collection("my_learning").document(f"{user_id}_{course_id}")

    def _player_ref(self, user_id: str):
        return self._db.collection("player_states").document(user_id)

    def _course_ref(self, course_id: str):
        return self._db.collection("courses").document(course_id)

    def _now(self) -> str:
        return datetime.now(timezone.utc).isoformat()

    def _int_value(self, value: Any) -> int:
        if isinstance(value, bool):
            return int(value)
        if isinstance(value, (int, float)):
            return int(value)
        try:
            return int(str(value))
        except Exception:
            return 0

    def _string_value(self, value: Any, fallback: str = "") -> str:
        text = str(value or "").strip()
        return text or fallback

    def _map_value(self, value: Any) -> dict[str, Any]:
        return dict(value) if isinstance(value, dict) else {}

    def _first_text(self, data: dict[str, Any], keys: list[str], fallback: str = "") -> str:
        for key in keys:
            text = self._string_value(data.get(key))
            if text:
                return text
        return fallback

    def _resolve_meta(self, course_id: str, course_data: Optional[dict[str, Any]]) -> dict[str, str]:
        source = dict(course_data or {})
        if not source:
            try:
                snapshot = self._course_ref(course_id).get()
                if getattr(snapshot, "exists", False):
                    source = snapshot.to_dict() or {}
            except Exception as exc:
                logger.warning("Failed to resolve course metadata for %s: %s", course_id, exc)

        return {
            "courseTitle": self._first_text(source, ["course_title", "courseTitle", "title", "name"], course_id),
            "courseThumbnail": self._first_text(
                source,
                ["course_thumbnail", "courseThumbnail", "thumbnail", "image_url", "image", "cover", "cover_image"],
            ),
            "courseCategory": self._first_text(
                source,
                ["course_category", "courseCategory", "category", "domain", "track", "subject"],
            ),
            "source_doc_id": self._first_text(
                source,
                ["source_doc_id", "sourceDocId", "docId"],
                course_id,
            ),
        }

    def _base_record(
        self,
        *,
        user_id: str,
        course_id: str,
        meta: dict[str, str],
        existing: Optional[dict[str, Any]],
    ) -> dict[str, Any]:
        now = self._now()
        source = dict(existing or {})
        progress = self._map_value(source.get("progress"))
        quiz = self._map_value(progress.get("quiz"))
        flashcards = self._map_value(progress.get("flashcards"))
        summary = self._map_value(progress.get("summary"))

        return {
            "id": f"{user_id}_{course_id}",
            "userId": user_id,
            "courseId": course_id,
            "courseTitle": meta.get("courseTitle") or source.get("courseTitle") or course_id,
            "courseThumbnail": meta.get("courseThumbnail") or source.get("courseThumbnail") or "",
            "courseCategory": meta.get("courseCategory") or source.get("courseCategory") or "",
            "source_doc_id": meta.get("source_doc_id") or source.get("source_doc_id") or course_id,
            "first_accessed_at": source.get("first_accessed_at") or source.get("firstAccessedAt") or now,
            "last_accessed_at": now,
            "enrollment_counted": source.get("enrollment_counted") is True,
            "completion_counted": source.get("completion_counted") is True,
            "completed_at": source.get("completed_at"),
            "progress": {
                "quiz": {
                    "started": quiz.get("started") is True,
                    "total_questions_answered": self._int_value(quiz.get("total_questions_answered")),
                    "total_correct": self._int_value(quiz.get("total_correct")),
                    "sessions_completed": self._int_value(quiz.get("sessions_completed")),
                    "last_score_percent": self._int_value(quiz.get("last_score_percent")),
                },
                "flashcards": {
                    "started": flashcards.get("started") is True,
                    "total_cards_seen": self._int_value(flashcards.get("total_cards_seen")),
                    "sessions_completed": self._int_value(flashcards.get("sessions_completed")),
                    "fully_completed_sessions": self._int_value(flashcards.get("fully_completed_sessions")),
                },
                "summary": {
                    "started": summary.get("started") is True,
                    "total_time_spent_seconds": self._int_value(summary.get("total_time_spent_seconds")),
                    "times_opened": self._int_value(summary.get("times_opened")),
                    "completed": summary.get("completed") is True,
                },
            },
        }

    def _finalize_record(self, record: dict[str, Any]) -> dict[str, Any]:
        quiz = record["progress"]["quiz"]
        answered = self._int_value(quiz.get("total_questions_answered"))
        completed = answered >= COURSE_COMPLETION_QUESTION_THRESHOLD or record.get("completion_counted") is True
        if completed:
            record["status"] = "completed"
            record["overall_progress_percent"] = 100
            if not record.get("completed_at"):
                record["completed_at"] = self._now()
            return record

        progress = min(answered * 10, 99)
        if progress > 0 or any(module.get("started") is True for module in record["progress"].values()):
            record["status"] = "in_progress"
        else:
            record["status"] = "not_started"
        record["overall_progress_percent"] = progress
        return record

    async def _run_transaction(self, callback):
        transaction = self._db.transaction()

        @firestore.transactional
        def update(transaction):
            return callback(transaction)

        return await asyncio.to_thread(update, transaction)

    async def _award_join_badges_if_needed(self, user_id: str, course_id: str, joined_now: bool) -> None:
        if not joined_now:
            return
        try:
            gam_service = await get_gamification_service()
            await gam_service.on_course_joined(user_id, course_id, count_join=False)
        except Exception as exc:
            logger.warning("Learning progress join badge update failed: %s", exc)

    async def start_course(
        self,
        *,
        user_id: str,
        course_id: str,
        module: str = "quiz",
        course_data: Optional[dict[str, Any]] = None,
    ) -> dict[str, Any]:
        meta = self._resolve_meta(course_id, course_data)
        normalized_module = self._normalize_module(module)

        def work(transaction):
            ref = self._doc_ref(user_id, course_id)
            snapshot = ref.get(transaction=transaction)
            existing = snapshot.to_dict() if getattr(snapshot, "exists", False) else None
            record = self._base_record(user_id=user_id, course_id=course_id, meta=meta, existing=existing)
            joined_now = not record["enrollment_counted"]
            record["enrollment_counted"] = True
            record["progress"][normalized_module]["started"] = True
            record["progress"][normalized_module].setdefault("started_at", self._now())
            record = self._finalize_record(record)
            transaction.set(ref, record, merge=True)
            if joined_now:
                transaction.set(
                    self._player_ref(user_id),
                    {"user_id": user_id, "joined_courses_count": firestore.Increment(1)},
                    merge=True,
                )
            return {"record": record, "joined_now": joined_now}

        result = await self._run_transaction(work)
        await self._award_join_badges_if_needed(user_id, course_id, bool(result["joined_now"]))
        return result["record"]

    async def record_quiz_answer(
        self,
        *,
        user_id: str,
        course_id: str,
        is_correct: bool,
        course_data: Optional[dict[str, Any]] = None,
    ) -> dict[str, Any]:
        meta = self._resolve_meta(course_id, course_data)

        def work(transaction):
            ref = self._doc_ref(user_id, course_id)
            snapshot = ref.get(transaction=transaction)
            existing = snapshot.to_dict() if getattr(snapshot, "exists", False) else None
            record = self._base_record(user_id=user_id, course_id=course_id, meta=meta, existing=existing)
            joined_now = not record["enrollment_counted"]
            record["enrollment_counted"] = True
            quiz = record["progress"]["quiz"]
            quiz["started"] = True
            quiz["total_questions_answered"] = self._int_value(quiz.get("total_questions_answered")) + 1
            quiz["total_correct"] = self._int_value(quiz.get("total_correct")) + (1 if is_correct else 0)
            answered = self._int_value(quiz["total_questions_answered"])
            correct = self._int_value(quiz["total_correct"])
            quiz["last_score_percent"] = round((correct / answered) * 100) if answered else 0

            completed_now = (
                answered >= COURSE_COMPLETION_QUESTION_THRESHOLD
                and record.get("completion_counted") is not True
            )
            if completed_now:
                record["completion_counted"] = True
                record["completed_at"] = self._now()
            record = self._finalize_record(record)
            transaction.set(ref, record, merge=True)
            player_update = {"user_id": user_id}
            if joined_now:
                player_update["joined_courses_count"] = firestore.Increment(1)
            if completed_now:
                player_update["completed_courses_count"] = firestore.Increment(1)
            if len(player_update) > 1:
                transaction.set(self._player_ref(user_id), player_update, merge=True)
            return {"record": record, "joined_now": joined_now, "completed_now": completed_now}

        result = await self._run_transaction(work)
        await self._award_join_badges_if_needed(user_id, course_id, bool(result["joined_now"]))
        if result["completed_now"]:
            try:
                gam_service = await get_gamification_service()
                xp = await gam_service.on_course_completed(user_id, course_id, count_completion=False)
                result["course_completion_xp"] = xp
            except Exception as exc:
                logger.warning("Course completion gamification failed: %s", exc)
                result["course_completion_xp"] = None
        return result

    async def record_summary_opened(self, *, user_id: str, course_id: str, course_data: Optional[dict[str, Any]] = None):
        return await self._increment_module_field(
            user_id=user_id,
            course_id=course_id,
            module="summary",
            field="times_opened",
            amount=1,
            course_data=course_data,
        )

    async def record_summary_elapsed(
        self,
        *,
        user_id: str,
        course_id: str,
        elapsed_seconds: int,
        course_data: Optional[dict[str, Any]] = None,
    ):
        if elapsed_seconds <= 0:
            return None
        record = await self._increment_module_field(
            user_id=user_id,
            course_id=course_id,
            module="summary",
            field="total_time_spent_seconds",
            amount=elapsed_seconds,
            course_data=course_data,
        )
        return record

    async def record_flashcard_swipe(self, *, user_id: str, course_id: str, course_data: Optional[dict[str, Any]] = None):
        return await self._increment_module_field(
            user_id=user_id,
            course_id=course_id,
            module="flashcards",
            field="total_cards_seen",
            amount=1,
            course_data=course_data,
        )

    async def finalize_flashcard_session(
        self,
        *,
        user_id: str,
        course_id: str,
        cards_seen_in_session: int,
        total_cards_in_deck: int,
        course_data: Optional[dict[str, Any]] = None,
    ):
        if cards_seen_in_session <= 0:
            return None
        meta = self._resolve_meta(course_id, course_data)

        def work(transaction):
            ref = self._doc_ref(user_id, course_id)
            snapshot = ref.get(transaction=transaction)
            existing = snapshot.to_dict() if getattr(snapshot, "exists", False) else None
            record = self._base_record(user_id=user_id, course_id=course_id, meta=meta, existing=existing)
            joined_now = not record["enrollment_counted"]
            record["enrollment_counted"] = True
            flashcards = record["progress"]["flashcards"]
            flashcards["started"] = True
            threshold = total_cards_in_deck if total_cards_in_deck > 0 else 20
            if cards_seen_in_session >= threshold:
                flashcards["sessions_completed"] = self._int_value(flashcards.get("sessions_completed")) + 1
                flashcards["fully_completed_sessions"] = self._int_value(flashcards.get("fully_completed_sessions")) + 1
            record = self._finalize_record(record)
            transaction.set(ref, record, merge=True)
            if joined_now:
                transaction.set(
                    self._player_ref(user_id),
                    {"user_id": user_id, "joined_courses_count": firestore.Increment(1)},
                    merge=True,
                )
            return {"record": record, "joined_now": joined_now}

        result = await self._run_transaction(work)
        await self._award_join_badges_if_needed(user_id, course_id, bool(result["joined_now"]))
        return result["record"]

    async def _increment_module_field(
        self,
        *,
        user_id: str,
        course_id: str,
        module: str,
        field: str,
        amount: int,
        course_data: Optional[dict[str, Any]],
    ):
        meta = self._resolve_meta(course_id, course_data)
        normalized_module = self._normalize_module(module)

        def work(transaction):
            ref = self._doc_ref(user_id, course_id)
            snapshot = ref.get(transaction=transaction)
            existing = snapshot.to_dict() if getattr(snapshot, "exists", False) else None
            record = self._base_record(user_id=user_id, course_id=course_id, meta=meta, existing=existing)
            joined_now = not record["enrollment_counted"]
            record["enrollment_counted"] = True
            module_progress = record["progress"][normalized_module]
            module_progress["started"] = True
            module_progress[field] = self._int_value(module_progress.get(field)) + amount
            if normalized_module == "summary" and field == "total_time_spent_seconds":
                module_progress["completed"] = self._int_value(module_progress[field]) >= 120
            record = self._finalize_record(record)
            transaction.set(ref, record, merge=True)
            if joined_now:
                transaction.set(
                    self._player_ref(user_id),
                    {"user_id": user_id, "joined_courses_count": firestore.Increment(1)},
                    merge=True,
                )
            return {"record": record, "joined_now": joined_now}

        result = await self._run_transaction(work)
        await self._award_join_badges_if_needed(user_id, course_id, bool(result["joined_now"]))
        return result["record"]

    async def delete_course(self, *, user_id: str, course_id: str) -> None:
        await asyncio.to_thread(self._doc_ref(user_id, course_id).delete)

    async def list_user_courses(self, *, user_id: str) -> dict[str, Any]:
        def fetch():
            docs = (
                self._db.collection("my_learning")
                .where("userId", "==", user_id)
                .stream()
            )
            courses = []
            for doc in docs:
                data = doc.to_dict() or {}
                courses.append(data)
            courses.sort(
                key=lambda item: self._string_value(item.get("last_accessed_at")),
                reverse=True,
            )
            return {
                "user_id": user_id,
                "course_ids": [
                    self._string_value(item.get("courseId"))
                    for item in courses
                    if self._string_value(item.get("courseId"))
                ],
                "courses": courses,
            }

        return await asyncio.to_thread(fetch)

    def _normalize_module(self, module: str) -> str:
        normalized = (module or "quiz").strip().lower()
        if normalized in {"summary"}:
            return "summary"
        if normalized in {"flashcard", "flashcards", "cards"}:
            return "flashcards"
        return "quiz"


async def get_learning_progress_service() -> LearningProgressService:
    return LearningProgressService()
