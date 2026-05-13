from __future__ import annotations

from typing import Literal, List, Optional
from pydantic import BaseModel, Field


class ChatStartRequest(BaseModel):
    user_id: str = Field(..., description="User identifier")


class ChatMessageRequest(BaseModel):
    conversation_id: str = Field(..., description="Conversation identifier")
    user_id: str = Field(..., description="User identifier")
    message: str = Field(..., description="User message text")


class ChatEndRequest(BaseModel):
    conversation_id: str = Field(..., description="Conversation identifier")
    user_id: str = Field(..., description="User identifier")


class ChatMessage(BaseModel):
    role: Literal["user", "assistant"]
    content: str
    timestamp: str


class ChatConversationState(BaseModel):
    conversation_id: str
    user_id: str
    started_at: str

    # Conversation
    turn_count: int = 0
    active_topic: Optional[str] = None
    current_mode: Optional[str] = None

    # Memory
    conversation_summary: Optional[str] = None
    recent_messages: List[ChatMessage] = Field(default_factory=list)

    # Optional retrieval context
    last_document_context: Optional[dict] = None
    last_retrieved_chunks: Optional[List[str]] = None

    # Stats
    total_tokens: int = 0
