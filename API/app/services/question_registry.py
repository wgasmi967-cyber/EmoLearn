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

Used by:
  - affect_router.log_action: resolves skill from question_id
  - knowledge_state_service: updates skill accuracy tracking
"""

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

    def to_dict(self) -> dict:
        return {
            "question_id": self.question_id,
            "quiz_id": self.quiz_id,
            "course_id": self.course_id,
            "difficulty": self.difficulty,
            "skill": self.skill,
        }

    @classmethod
    def from_dict(cls, data: dict) -> "QuestionMetadata":
        return cls(
            question_id=data["question_id"],
            quiz_id=data["quiz_id"],
            course_id=data["course_id"],
            difficulty=data["difficulty"],
            skill=data["skill"],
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

    # ─────────────────────────────────────────────────────────────────────────
    # Registration (called by quiz_generator)
    # ─────────────────────────────────────────────────────────────────────────

    async def register(
        self,
        question_id: str,
        quiz_id: str,
        course_id: str,
        difficulty: str,
        skill: str = "UNK",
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


# Module-level convenience
_registry: Optional[QuestionRegistry] = None


async def get_question_registry() -> QuestionRegistry:
    """Get or create the QuestionRegistry singleton."""
    global _registry
    if _registry is None:
        _registry = QuestionRegistry()
    return _registry
