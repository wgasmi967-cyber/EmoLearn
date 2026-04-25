"""
QuestionRegistry Service
========================
Stores per-question metadata for RL and Knowledge State lookups.
Backed by Redis with 24-hour TTL.

Question metadata:
  - question_id: unique identifier (UUID)
  - quiz_id: which quiz this question belongs to
  - course_id: which document/course this question is from
  - difficulty: hard | medium | easy
  - skill: topic/skill category (extracted from question text or metadata)
  - question_order: the position of the question in the session flow
  - question_payload: the full question dict ready to return from /next

Used by:
  - affect_router.log_action: resolves skill from question_id
  - knowledge_state_service: updates skill accuracy tracking
  - session/start: seeds the per-session queue
  - session/next: pops the next queued question payload
"""

import json
from dataclasses import dataclass
from typing import Optional

from app.services.redis_client import RedisClient, get_redis, TTL_QUIZ_REGISTRY
from app.utils.logger import logger


@dataclass
class QuestionMetadata:
    """Metadata for a single question."""
    question_id: str
    quiz_id: str
    course_id: str
    difficulty: str
    skill: str
    question_order: int | None = None
    question_payload: dict | None = None
    is_last_question: bool = False

    def to_dict(self) -> dict:
        payload = {
            "question_id": self.question_id,
            "quiz_id": self.quiz_id,
            "course_id": self.course_id,
            "difficulty": self.difficulty,
            "skill": self.skill,
            "question_order": self.question_order,
            "question_payload": self.question_payload,
            "is_last_question": self.is_last_question,
        }
        return payload

    @classmethod
    def from_dict(cls, data: dict) -> "QuestionMetadata":
        return cls(
            question_id=data["question_id"],
            quiz_id=data["quiz_id"],
            course_id=data["course_id"],
            difficulty=data["difficulty"],
            skill=data["skill"],
            question_order=data.get("question_order"),
            question_payload=data.get("question_payload"),
            is_last_question=data.get("is_last_question", False),
        )


class QuestionRegistry:
    """
    In-memory dict backed by Redis for question metadata.
    TTL: 24 hours (TTL_QUIZ_REGISTRY)
    """

    _instance: Optional["QuestionRegistry"] = None
    _redis_client: Optional[RedisClient] = None
    # In-memory fallback: question_id -> QuestionMetadata
    _local_cache: dict[str, QuestionMetadata] = {}
    # In-memory prepared questions: quiz_id -> {order: question_payload}
    _prepared_cache: dict[str, dict[int, dict]] = {}

    def __new__(cls) -> "QuestionRegistry":
        if cls._instance is None:
            cls._instance = super().__new__(cls)
        return cls._instance

    async def _get_redis(self) -> RedisClient:
        """Lazy initialization of Redis client."""
        if self._redis_client is None:
            self._redis_client = await get_redis()
        return self._redis_client

    # ─────────────────────────────────────────────────────────────────────────
    # Key generation
    # ─────────────────────────────────────────────────────────────────────────

    @staticmethod
    def _key(question_id: str) -> str:
        """Redis key for a question's metadata."""
        return f"qreg:{question_id}"

    @staticmethod
    def _prepared_key(quiz_id: str, question_order: int) -> str:
        """Redis key for a prepared question payload."""
        return f"qprep:{quiz_id}:{question_order}"

    @staticmethod
    def _session_queue_key(session_id: str) -> str:
        """Redis key for the session question queue."""
        return f"qsess:{session_id}"

    # ─────────────────────────────────────────────────────────────────────────
    # Registration (called by quiz_generator/session starter seeding)
    # ─────────────────────────────────────────────────────────────────────────

    async def register(
        self,
        question_id: str,
        quiz_id: str,
        course_id: str,
        difficulty: str,
        skill: str = "UNK",
        question_order: int | None = None,
        question_payload: dict | None = None,
        is_last_question: bool = False,
    ) -> bool:
        """
        Register a question's metadata.
        Called after quiz generation.
        
        Args:
            question_id: unique question identifier (UUID)
            quiz_id: which quiz this belongs to
            course_id: which document/course (also used as course_id in KS)
            difficulty: hard | medium | easy
            skill: topic/skill category (fallback "UNK" if not provided)
        
        Returns:
            True if registration succeeded
        """
        metadata = QuestionMetadata(
            question_id=question_id,
            quiz_id=quiz_id,
            course_id=course_id,
            difficulty=difficulty,
            skill=skill,
            question_order=question_order,
            question_payload=question_payload,
            is_last_question=is_last_question,
        )

        # Store in-memory
        self._local_cache[question_id] = metadata

        # Store in Redis
        redis_client = await self._get_redis()
        try:
            await redis_client.set_json(
                self._key(question_id),
                metadata.to_dict(),
                ttl=TTL_QUIZ_REGISTRY,
            )
            logger.debug(f"Registered question {question_id} with skill={skill}")
            return True
        except Exception as e:
            logger.warning(f"Failed to register question in Redis: {e}")
            # Keep in-memory even if Redis fails
            return True

    async def store_prepared_question(
        self,
        quiz_id: str,
        question_order: int,
        question_payload: dict,
    ) -> bool:
        """Store a prepared question payload keyed by quiz and order."""
        self._prepared_cache.setdefault(quiz_id, {})[question_order] = question_payload

        redis_client = await self._get_redis()
        try:
            await redis_client.set_json(
                self._prepared_key(quiz_id, question_order),
                question_payload,
                ttl=TTL_QUIZ_REGISTRY,
            )
            return True
        except Exception as e:
            logger.warning(f"Failed to store prepared question in Redis: {e}")
            return True

    async def seed_session_queue(
        self,
        session_id: str,
        questions: list[dict],
        ttl: int = TTL_QUIZ_REGISTRY,
    ) -> int:
        """
        Replace the session queue with the provided questions.

        Each queue item is stored as a JSON object so the retrieval path can
        stay stateless and Redis-friendly.
        """
        redis_client = await self._get_redis()
        queue_key = self._session_queue_key(session_id)
        await redis_client.delete(queue_key)

        count = 0
        for question in questions:
            await redis_client.rpush(queue_key, json.dumps(question), ttl=ttl)
            count += 1
        logger.debug(f"Seeded session queue | session_id={session_id} | questions={count}")
        return count

    async def enqueue_session_question(
        self,
        session_id: str,
        question: dict,
        ttl: int = TTL_QUIZ_REGISTRY,
    ) -> bool:
        """Append a new question to the session queue."""
        redis_client = await self._get_redis()
        queue_key = self._session_queue_key(session_id)
        await redis_client.rpush(queue_key, json.dumps(question), ttl=ttl)
        logger.debug(
            f"Enqueued session question | session_id={session_id} | "
            f"question_id={question.get('question_id')} | question_order={question.get('question_order')}"
        )
        return True

    async def pop_session_question(self, session_id: str) -> Optional[dict]:
        """Pop the next question from the session queue."""
        redis_client = await self._get_redis()
        queue_key = self._session_queue_key(session_id)
        raw = await redis_client.lpop(queue_key)
        if raw is None:
            return None
        try:
            return json.loads(raw)
        except json.JSONDecodeError:
            logger.warning(f"Failed to decode queued question for session_id={session_id}")
            return None

    async def session_queue_length(self, session_id: str) -> int:
        """Return the current session queue length."""
        redis_client = await self._get_redis()
        return await redis_client.llen(self._session_queue_key(session_id))

    async def register_batch(
        self,
        questions: list[dict],
    ) -> int:
        """
        Register multiple questions at once.
        
        Args:
            questions: list of dicts with keys:
                question_id, quiz_id, course_id, difficulty, skill
        
        Returns:
            Number of successfully registered questions
        """
        count = 0
        for q in questions:
            success = await self.register(
                question_id=q.get("question_id", ""),
                quiz_id=q.get("quiz_id", ""),
                course_id=q.get("course_id", ""),
                difficulty=q.get("difficulty", "medium"),
                skill=q.get("skill", "UNK"),
            )
            if success:
                count += 1
        return count

    # ─────────────────────────────────────────────────────────────────────────
    # Lookup (called by affect_router.log_action)
    # ─────────────────────────────────────────────────────────────────────────

    async def get(self, question_id: str) -> Optional[QuestionMetadata]:
        """
        Get question metadata by question_id.
        Checks in-memory first, then Redis.
        
        Returns:
            QuestionMetadata if found, None otherwise
        """
        # Check in-memory first (fast path)
        if question_id in self._local_cache:
            return self._local_cache[question_id]

        # Check Redis
        redis_client = await self._get_redis()
        try:
            data = await redis_client.get_json(self._key(question_id))
            if data:
                metadata = QuestionMetadata.from_dict(data)
                # Populate in-memory cache for future lookups
                self._local_cache[question_id] = metadata
                return metadata
        except Exception as e:
            logger.warning(f"Failed to get question from Redis: {e}")

        return None

    async def get_prepared_question(self, quiz_id: str, question_order: int) -> Optional[dict]:
        """Get a prepared question payload for a quiz order."""
        quiz_cache = self._prepared_cache.get(quiz_id, {})
        if question_order in quiz_cache:
            return quiz_cache[question_order]

        redis_client = await self._get_redis()
        try:
            data = await redis_client.get_json(self._prepared_key(quiz_id, question_order))
            if data:
                self._prepared_cache.setdefault(quiz_id, {})[question_order] = data
                return data
        except Exception as e:
            logger.warning(f"Failed to get prepared question from Redis: {e}")

        return None

    async def get_skill(self, question_id: str) -> str:
        """Convenience: get only the skill for a question."""
        metadata = await self.get(question_id)
        return metadata.skill if metadata else "UNK"

    async def get_quiz_id(self, question_id: str) -> Optional[str]:
        """Convenience: get the quiz_id for a question."""
        metadata = await self.get(question_id)
        return metadata.quiz_id if metadata else None

    async def get_course_id(self, question_id: str) -> Optional[str]:
        """Convenience: get the course_id for a question."""
        metadata = await self.get(question_id)
        return metadata.course_id if metadata else None

    async def get_difficulty(self, question_id: str) -> str:
        """Convenience: get the difficulty for a question (defaults to 'medium')."""
        metadata = await self.get(question_id)
        return metadata.difficulty if metadata else "medium"

    # ─────────────────────────────────────────────────────────────────────────
    # Cleanup
    # ─────────────────────────────────────────────────────────────────────────

    async def unregister(self, question_id: str) -> bool:
        """Remove a question from the registry."""
        # Remove from in-memory
        if question_id in self._local_cache:
            del self._local_cache[question_id]

        # Remove from Redis
        redis_client = await self._get_redis()
        try:
            await redis_client.delete(self._key(question_id))
            return True
        except Exception as e:
            logger.warning(f"Failed to unregister question from Redis: {e}")
            return True

    def clear_local(self) -> None:
        """Clear in-memory cache (useful for testing)."""
        self._local_cache.clear()

    # ─────────────────────────────────────────────────────────────────────────
    # Stats
    # ─────────────────────────────────────────────────────────────────────────

    @property
    def size(self) -> int:
        """Number of registered questions (in-memory only)."""
        return len(self._local_cache)


def infer_skill_from_question_text(text: str) -> str:
    """Best-effort skill inference used as a fallback for starter questions."""
    import re

    normalized = (text or "").lower().strip()
    if not normalized:
        return "UNK"

    skill_match = re.search(r'\[skill:\s*([^\]]+)\]|\(skill:\s*([^\)]+)\)', normalized)
    if skill_match:
        return skill_match.group(1) or skill_match.group(2) or "UNK"

    about_match = re.search(r'(?:about|regarding|concerning)\s+(\w+)', normalized)
    if about_match:
        return about_match.group(1)

    words = normalized.split()
    skip_words = {
        "what", "which", "who", "where", "when", "why", "how", "explain",
        "describe", "define", "the", "a", "an"
    }
    for word in words:
        if word not in skip_words and len(word) > 2:
            clean_word = re.sub(r'[^\w]', '', word)
            if clean_word:
                return clean_word

    return "UNK"


# Module-level convenience
_registry: Optional[QuestionRegistry] = None


async def get_question_registry() -> QuestionRegistry:
    """Get or create the QuestionRegistry singleton."""
    global _registry
    if _registry is None:
        _registry = QuestionRegistry()
    return _registry
