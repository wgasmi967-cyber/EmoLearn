from __future__ import annotations

import uuid
from datetime import datetime
from typing import Optional

from app.chat.schemas import ChatConversationState
from app.services.redis_client import get_redis
from app.utils.logger import logger


CHAT_TTL = 21600  # 6 hours


class ChatSessionService:
    """Manage chat conversation state in Redis.

    Redis key: chat:{conversation_id}
    """

    def __init__(self):
        self._redis = None

    async def _ensure_redis(self):
        if self._redis is None:
            self._redis = await get_redis()
        return self._redis

    async def create(self, user_id: str) -> ChatConversationState:
        redis = await self._ensure_redis()
        conversation_id = str(uuid.uuid4())
        started_at = datetime.utcnow().isoformat()

        state = ChatConversationState(
            conversation_id=conversation_id,
            user_id=user_id,
            started_at=started_at,
            last_update=started_at,
            turn_count=0,
        )

        key = f"chat:{conversation_id}"
        ok = await redis.set_json(key, state.model_dump(), ttl=CHAT_TTL)
        if not ok:
            logger.warning(f"Failed to persist chat session for {conversation_id}")

        return state

    async def get(self, conversation_id: str) -> Optional[ChatConversationState]:
        redis = await self._ensure_redis()
        key = f"chat:{conversation_id}"
        data = await redis.get_json(key)
        if not data:
            return None

        try:
            # Pydantic v2 compatibility: try model_validate then fallback
            return ChatConversationState.model_validate(data) if hasattr(ChatConversationState, "model_validate") else ChatConversationState(**data)
        except Exception:
            # Best-effort construction
            try:
                return ChatConversationState(**data)
            except Exception as e:
                logger.error(f"Failed to parse conversation state for {conversation_id}: {e}")
                return None

    async def update(self, state: ChatConversationState) -> bool:
        redis = await self._ensure_redis()
        key = f"chat:{state.conversation_id}"
        try:
            return await redis.set_json(key, state.model_dump(), ttl=CHAT_TTL)
        except Exception as e:
            logger.error(f"Failed to update chat state {state.conversation_id}: {e}")
            return False

    async def clear(self, conversation_id: str) -> bool:
        redis = await self._ensure_redis()
        key = f"chat:{conversation_id}"
        try:
            return await redis.delete(key)
        except Exception as e:
            logger.error(f"Failed to clear chat state {conversation_id}: {e}")
            return False


async def get_chat_session_service() -> ChatSessionService:
    return ChatSessionService()
