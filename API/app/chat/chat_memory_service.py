from __future__ import annotations

from typing import List, Tuple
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

    async def prepare_context_for_query(self, conversation_id: str, message_text: str) -> Tuple[str, bool]:
        """Prepare contextual text for a retrieval query.

        Returns a tuple `(context_text, is_follow_up)` where `is_follow_up`
        indicates whether the current message appears to be a follow-up that
        should be resolved against recent conversation turns (and summary)
        before running a broader document retrieval.
        """
        state = await self._session_service.get(conversation_id)
        if state is None:
            logger.debug(f"prepare_context_for_query: no state for conversation {conversation_id}")
            return ("", False)

        m = (message_text or "").strip().lower()
        logger.debug(f"prepare_context_for_query | conversation_id={conversation_id} | message_preview='{m[:120]}'")
        follow_up_phrases = [
            "explain more",
            "explain that",
            "explain this",
            "tell me more",
            "more on",
            "what about",
            "expand on",
            "elaborate",
            "clarify",
            "another example",
            "that",
            "it",
        ]

        is_follow_up = False
        for p in follow_up_phrases:
            if p in m:
                is_follow_up = True
                break

        words = m.split()
        if not is_follow_up and len(words) <= 3 and any(w in ("explain", "more", "again", "elaborate", "clarify") for w in words):
            is_follow_up = True

        context_parts = []
        if state.conversation_summary:
            context_parts.append(state.conversation_summary)

        if is_follow_up and state.recent_messages:
            recent_text = " ".join([msg.content for msg in state.recent_messages[-RECENT_LIMIT:]])
            context_parts.append(recent_text)

        context = " ".join([p for p in context_parts if p])
        logger.info(f"prepare_context_for_query | conversation_id={conversation_id} | is_follow_up={is_follow_up} | context_len={len(context)}")
        return (context.strip(), is_follow_up)


async def get_chat_memory_service() -> ChatMemoryService:
    return ChatMemoryService()
