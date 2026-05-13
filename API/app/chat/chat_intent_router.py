from __future__ import annotations

from typing import Optional
from app.chat.schemas import ChatConversationState


class ChatIntentRouter:
    """Lightweight, rule-based intent classifier for the chat subsystem.

    Returns a dict: {"mode": "general"|"memory"|"rag"}
    """

    RAG_KEYWORDS = [
        "my course",
        "my document",
        "uploaded file",
        "uploaded notes",
        "chapter",
        "based on my notes",
        "from my pdf",
        "pdf",
        "my pdf",
    ]

    MEMORY_KEYWORDS = [
        "that",
        "this",
        "clarify",
        "simplify",
        "another example",
        "what do you mean",
        "explain that",
        "explain this",
    ]

    GENERAL_KEYWORDS = [
        "hi",
        "hello",
        "what is",
        "explain",
        "help",
        "how do i",
    ]

    def classify(self, message: str, state: Optional[ChatConversationState] = None) -> dict:
        m = (message or "").lower()

        # RAG indicators (highest priority)
        for kw in self.RAG_KEYWORDS:
            if kw in m:
                return {"mode": "rag"}

        # Memory follow-up — requires prior context (turns or summary)
        has_context = bool(state and (state.recent_messages or state.conversation_summary))
        for kw in self.MEMORY_KEYWORDS:
            if kw in m and has_context:
                return {"mode": "memory"}

        # General conversational triggers
        for kw in self.GENERAL_KEYWORDS:
            if kw in m:
                return {"mode": "general"}

        # Default to general
        return {"mode": "general"}


async def get_chat_intent_router() -> ChatIntentRouter:
    return ChatIntentRouter()
