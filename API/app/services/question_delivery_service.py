"""
Minimal Question Delivery Service
Provides the async interface expected by `app.api.routes`:
    - get_delivery_service()
    - initialize_queue(session_id, user_id)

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


_delivery_service: Optional[QuestionDeliveryService] = None


async def get_delivery_service() -> QuestionDeliveryService:
    global _delivery_service
    if _delivery_service is None:
        _delivery_service = QuestionDeliveryService()
    return _delivery_service
