from __future__ import annotations

from typing import Any, Literal, List, Optional
from pydantic import BaseModel, Field


class ChatStartRequest(BaseModel):
    user_id: str = Field(..., description="User identifier")


class ChatMessageRequest(BaseModel):
    conversation_id: str = Field(..., description="Conversation identifier")
    user_id: str = Field(..., description="User identifier")
    message: str = Field(..., description="User message text")


class ChatResumeRequest(BaseModel):
    conversation_id: str = Field(..., description="Conversation identifier")
    user_id: str = Field(..., description="User identifier")


class ChatEndRequest(BaseModel):
    conversation_id: str = Field(..., description="Conversation identifier")
    user_id: str = Field(..., description="User identifier")


class ChatAction(BaseModel):
    label: str
    action_type: str
    target_kind: str
    target_id: Optional[str] = None
    target_ids: List[str] = Field(default_factory=list)
    payload: Optional[dict[str, Any]] = None


class ChatStudyResult(BaseModel):
    type: str
    scope: str
    document_ids: List[str] = Field(default_factory=list)
    title: str
    payload: dict[str, Any] = Field(default_factory=dict)


class ChatUploadedDocument(BaseModel):
    document_id: str
    filename: str
    course_title: str
    uploaded_at: str


class ChatMessage(BaseModel):
    role: Literal["user", "assistant"]
    content: str
    timestamp: str
    message_type: str = "text"
    actions: List[ChatAction] = Field(default_factory=list)
    study_result: Optional[ChatStudyResult] = None


class ChatConversationState(BaseModel):
    conversation_id: str
    user_id: str
    started_at: str
    title: str = "New chat"
    last_update: Optional[str] = None
    ended: bool = False
    ended_at: Optional[str] = None
    last_message_preview: Optional[str] = None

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
    uploaded_documents: List[ChatUploadedDocument] = Field(default_factory=list)

    # Stats
    total_tokens: int = 0
