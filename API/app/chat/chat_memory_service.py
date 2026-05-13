from __future__ import annotations

from typing import List
from app.chat.schemas import ChatConversationState, ChatMessage
from app.chat.chat_session_service import ChatSessionService
from app.utils.logger import logger


RECENT_LIMIT = 8


class ChatMemoryService:
    """Manage in-conversation short-term memory stored inside the conversation state.

    Rules:
    - Keep the last `RECENT_LIMIT` messages in `recent_messages`.
    - When messages exceed the limit, compress older messages into `conversation_summary`.
    """

    def __init__(self):
        self._session_service = ChatSessionService()

    def _summarize_text(self, text: str) -> str:
        # Lightweight summarization fallback: truncate and normalize
        if not text:
            return ""
        s = " ".join(text.split())
        if len(s) <= 200:
            return s
        return s[:200].rsplit(" ", 1)[0] + "..."

    async def append_message(self, conversation_id: str, message: ChatMessage) -> ChatConversationState | None:
        state = await self._session_service.get(conversation_id)
        if state is None:
            logger.warning(f"append_message: no state for conversation {conversation_id}")
            return None

        # Append message
        state.recent_messages.append(message)
        # Increment turn count for any message
        try:
            state.turn_count = int(state.turn_count) + 1
        except Exception:
            state.turn_count = (state.turn_count or 0) + 1

        # If we exceed the recent limit, compress older messages into summary
        if len(state.recent_messages) > RECENT_LIMIT:
            older = state.recent_messages[:-RECENT_LIMIT]
            remaining = state.recent_messages[-RECENT_LIMIT:]

            older_text = " ".join([m.content for m in older])
            new_summary_piece = self._summarize_text(older_text)

            existing = state.conversation_summary or ""
            if existing:
                state.conversation_summary = (existing + " ") + new_summary_piece
            else:
                state.conversation_summary = new_summary_piece

            state.recent_messages = remaining

        # Persist updated state
        try:
            await self._session_service.update(state)
        except Exception as e:
            logger.error(f"Failed to persist memory for {conversation_id}: {e}")

        return state

    async def get_recent(self, conversation_id: str) -> List[ChatMessage]:
        state = await self._session_service.get(conversation_id)
        if not state:
            return []
        return state.recent_messages


async def get_chat_memory_service() -> ChatMemoryService:
    return ChatMemoryService()
