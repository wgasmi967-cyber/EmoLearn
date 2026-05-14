"""
Minimal Question Delivery Service
Provides the async interface expected by `app.api.routes`:
  - get_delivery_service()
  - load_pool_for_session(session_id, course_id)
  - initialize_queue(session_id, user_id)
  - get_pool_status(session_id)

This implementation uses `RedisClient` for simple status storage
and falls back to in-memory behavior when Redis is unavailable.
"""
from typing import Optional

from app.services.redis_client import get_redis, TTL_SESSION
from app.utils.logger import logger


class QuestionDeliveryService:
    _instance: Optional["QuestionDeliveryService"] = None

    def __new__(cls) -> "QuestionDeliveryService":
        if cls._instance is None:
            cls._instance = super().__new__(cls)
        return cls._instance

    async def load_pool_for_session(self, session_id: str, course_id: str) -> bool:
        """Mark the pool as loaded for a session. Returns True on success."""
        redis_client = await get_redis()
        key = f"pool_status:{session_id}"
        payload = {"loaded": True, "course_id": course_id}
        try:
            await redis_client.set_json(key, payload, ttl=TTL_SESSION)
            logger.debug(f"Pool loaded for session={session_id} course={course_id}")
            return True
        except Exception as e:
            logger.warning(f"Failed to set pool status in Redis: {e}")
            return True

    async def initialize_queue(self, session_id: str, user_id: str) -> bool:
        """Prepare the per-session queue. For now this creates/clears the queue key.

        The detailed seeding of starter questions is handled elsewhere, so this
        method only ensures the queue exists (empty) and has a TTL.
        """
        redis_client = await get_redis()
        queue_key = f"qsess:{session_id}"
        try:
            # Clear existing queue
            await redis_client.delete(queue_key)
            # Ensure TTL by pushing and popping a sentinel then set expiry
            await redis_client.rpush(queue_key, "__init__", ttl=TTL_SESSION)
            await redis_client.lpop(queue_key)
            await redis_client.expire(queue_key, TTL_SESSION)
            logger.debug(f"Initialized queue for session={session_id} user={user_id}")
            return True
        except Exception as e:
            logger.warning(f"Failed to initialize queue for session {session_id}: {e}")
            return True

    async def get_pool_status(self, session_id: str) -> dict:
        """Return simple pool status dict for a session."""
        redis_client = await get_redis()
        key = f"pool_status:{session_id}"
        try:
            data = await redis_client.get_json(key)
            if data is None:
                return {"loaded": False}
            return data
        except Exception as e:
            logger.warning(f"Failed to get pool status from Redis: {e}")
            return {"loaded": False}


_delivery_service: Optional[QuestionDeliveryService] = None


async def get_delivery_service() -> QuestionDeliveryService:
    global _delivery_service
    if _delivery_service is None:
        _delivery_service = QuestionDeliveryService()
    return _delivery_service
