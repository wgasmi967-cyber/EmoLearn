from __future__ import annotations

import asyncio
from datetime import datetime
from typing import Optional

from firebase_admin import firestore

from app.services.firebase_client import get_db
from app.chat.schemas import ChatConversationState, ChatMessage
from app.utils.logger import logger


RECENT_RESTORE_LIMIT = 8


class ChatHistoryService:
    """Persist chat threads into Firestore under:

    chat_histories/{user_id}/conversations/{conversation_id}
    """

    def __init__(self):
        self._db = get_db()

    def _conversation_ref(self, user_id: str, conversation_id: str):
        return (
            self._db.collection("chat_histories").document(user_id)
            .collection("conversations").document(conversation_id)
        )

    async def _set_document(self, ref, payload: dict, *, merge: bool = True) -> None:
        await asyncio.to_thread(lambda: ref.set(payload, merge=merge))

    def _now_iso(self) -> str:
        return datetime.utcnow().isoformat()

    def _coerce_iso(self, value, fallback: Optional[str] = None) -> Optional[str]:
        if value is None:
            return fallback
        if isinstance(value, str):
            return value
        if hasattr(value, "isoformat"):
            try:
                return value.isoformat()
            except Exception:
                return fallback
        return fallback

    def _trim_preview(self, text: str, *, limit: int = 140) -> str:
        normalized = " ".join((text or "").split())
        if len(normalized) <= limit:
            return normalized
        return normalized[:limit].rsplit(" ", 1)[0] + "..."

    def _derive_title(self, text: str) -> str:
        normalized = " ".join((text or "").split())
        if not normalized:
            return "New chat"
        title = normalized[:60].strip()
        if len(normalized) > 60:
            title = title.rsplit(" ", 1)[0] or title
        return title or "New chat"

    def _state_meta_payload(self, state: ChatConversationState) -> dict:
        return {
            "conversation_id": state.conversation_id,
            "user_id": state.user_id,
            "title": state.title or "New chat",
            "started_at": state.started_at,
            "last_update": state.last_update or state.started_at,
            "ended": bool(state.ended),
            "ended_at": state.ended_at,
            "last_message_preview": state.last_message_preview,
            "conversation_summary": state.conversation_summary,
            "current_mode": state.current_mode,
            "active_topic": state.active_topic,
            "turn_count": int(state.turn_count or 0),
            "total_tokens": int(state.total_tokens or 0),
            "uploaded_documents": [
                doc.model_dump() if hasattr(doc, "model_dump") else doc.dict()
                for doc in state.uploaded_documents
            ],
            "last_document_context": state.last_document_context,
        }

    async def create_conversation(
        self,
        user_id: str,
        state: ChatConversationState,
    ) -> None:
        if not state.last_update:
            state.last_update = state.started_at
        payload = self._state_meta_payload(state)
        await self._set_document(
            self._conversation_ref(user_id, state.conversation_id),
            payload,
            merge=True,
        )

    async def save_message(
        self,
        user_id: str,
        conversation_id: str,
        message: ChatMessage,
    ) -> Optional[str]:
        conv_ref = self._conversation_ref(user_id, conversation_id)

        try:
            msg_dict = (
                message.model_dump()
                if hasattr(message, "model_dump")
                else message.__dict__
            )
            res = await asyncio.to_thread(conv_ref.collection("messages").add, msg_dict)
            try:
                doc_ref = res[0]
                return getattr(doc_ref, "id", None)
            except Exception:
                return None
        except Exception as e:
            logger.error(
                f"Failed to save chat message for {user_id}/{conversation_id}: {e}"
            )
            return None

    async def update_conversation_state(
        self,
        user_id: str,
        state: ChatConversationState,
        *,
        last_message: Optional[ChatMessage] = None,
        title_source: Optional[str] = None,
        mark_ended: Optional[bool] = None,
    ) -> bool:
        now_iso = self._now_iso()
        state.last_update = now_iso

        if title_source and (not state.title or state.title.strip().lower() == "new chat"):
            state.title = self._derive_title(title_source)

        if last_message is not None:
            state.last_message_preview = self._trim_preview(last_message.content)

        if mark_ended is not None:
            state.ended = mark_ended
            state.ended_at = now_iso if mark_ended else None

        try:
            await self._set_document(
                self._conversation_ref(user_id, state.conversation_id),
                self._state_meta_payload(state),
                merge=True,
            )
            return True
        except Exception as e:
            logger.error(
                f"Failed to persist chat conversation meta for {user_id}/{state.conversation_id}: {e}"
            )
            return False

    async def load_conversation_meta(
        self,
        user_id: str,
        conversation_id: str,
    ) -> Optional[dict]:
        conv_ref = self._conversation_ref(user_id, conversation_id)
        try:
            doc_snap = await asyncio.to_thread(conv_ref.get)
        except Exception as e:
            logger.error(
                f"Failed to read chat conversation meta for {user_id}/{conversation_id}: {e}"
            )
            raise

        if not doc_snap or not doc_snap.exists:
            return None

        meta = doc_snap.to_dict() or {}
        meta["conversation_id"] = conversation_id
        meta["user_id"] = user_id
        return meta

    async def load_history(self, user_id: str, conversation_id: str) -> dict:
        conv_ref = self._conversation_ref(user_id, conversation_id)
        meta = await self.load_conversation_meta(user_id, conversation_id) or {}

        try:
            query = conv_ref.collection("messages").order_by("timestamp").limit(1000)
            snaps = await asyncio.to_thread(query.get)
        except Exception:
            snaps = []

        messages = []
        for snap in snaps:
            try:
                messages.append(snap.to_dict() or {})
            except Exception:
                continue

        return {
            "conversation_id": conversation_id,
            "messages": messages,
            "meta": meta,
        }

    async def list_conversations(self, user_id: str, limit: int = 100) -> list[dict]:
        root_ref = self._db.collection("chat_histories").document(user_id)
        conv_ref = root_ref.collection("conversations")

        try:
            query = conv_ref.order_by("last_update", direction=firestore.Query.DESCENDING).limit(limit)
            snaps = await asyncio.to_thread(query.get)
        except Exception as e:
            logger.error(f"Failed to list chat conversations for {user_id}: {e}")
            return []

        conversations: list[dict] = []
        for snap in snaps:
            try:
                data = snap.to_dict() or {}
                data["conversation_id"] = snap.id
                data["user_id"] = user_id
                conversations.append(data)
            except Exception:
                continue
        return conversations

    async def rebuild_state(
        self,
        user_id: str,
        conversation_id: str,
        *,
        recent_limit: int = RECENT_RESTORE_LIMIT,
    ) -> Optional[ChatConversationState]:
        meta = await self.load_conversation_meta(user_id, conversation_id)
        if not meta:
            return None

        conv_ref = self._conversation_ref(user_id, conversation_id)
        try:
            query = conv_ref.collection("messages").order_by(
                "timestamp",
                direction=firestore.Query.DESCENDING,
            ).limit(recent_limit)
            snaps = await asyncio.to_thread(query.get)
        except Exception as e:
            logger.warning(
                f"Failed to load recent messages for state rebuild {user_id}/{conversation_id}: {e}"
            )
            snaps = []

        recent_messages = []
        for snap in reversed(list(snaps)):
            try:
                payload = snap.to_dict() or {}
                if hasattr(ChatMessage, "model_validate"):
                    recent_messages.append(ChatMessage.model_validate(payload))
                else:
                    recent_messages.append(ChatMessage(**payload))
            except Exception:
                continue

        state_payload = {
            "conversation_id": conversation_id,
            "user_id": user_id,
            "started_at": self._coerce_iso(meta.get("started_at"), self._now_iso()),
            "title": (meta.get("title") or "New chat"),
            "last_update": self._coerce_iso(meta.get("last_update")),
            "ended": bool(meta.get("ended", False)),
            "ended_at": self._coerce_iso(meta.get("ended_at")),
            "last_message_preview": meta.get("last_message_preview"),
            "turn_count": int(meta.get("turn_count") or len(recent_messages)),
            "active_topic": meta.get("active_topic"),
            "current_mode": meta.get("current_mode"),
            "conversation_summary": meta.get("conversation_summary"),
            "recent_messages": [
                message.model_dump() if hasattr(message, "model_dump") else message.dict()
                for message in recent_messages
            ],
            "last_document_context": meta.get("last_document_context"),
            "uploaded_documents": meta.get("uploaded_documents") or [],
            "total_tokens": int(meta.get("total_tokens") or 0),
        }

        try:
            if hasattr(ChatConversationState, "model_validate"):
                return ChatConversationState.model_validate(state_payload)
            return ChatConversationState(**state_payload)
        except Exception as e:
            logger.error(
                f"Failed to rebuild conversation state for {user_id}/{conversation_id}: {e}"
            )
            return None

    async def finalize_conversation(
        self,
        user_id: str,
        conversation_id: str,
        final_summary: Optional[str] = None,
    ) -> bool:
        state = await self.rebuild_state(user_id, conversation_id)
        if state is None:
            meta = await self.load_conversation_meta(user_id, conversation_id)
            if meta is None:
                return False
            state = ChatConversationState(
                conversation_id=conversation_id,
                user_id=user_id,
                started_at=self._coerce_iso(meta.get("started_at"), self._now_iso()) or self._now_iso(),
                title=(meta.get("title") or "New chat"),
                last_update=self._coerce_iso(meta.get("last_update")),
                ended=bool(meta.get("ended", False)),
                ended_at=self._coerce_iso(meta.get("ended_at")),
                last_message_preview=meta.get("last_message_preview"),
                turn_count=int(meta.get("turn_count") or 0),
                active_topic=meta.get("active_topic"),
                current_mode=meta.get("current_mode"),
                conversation_summary=meta.get("conversation_summary"),
                uploaded_documents=meta.get("uploaded_documents") or [],
                last_document_context=meta.get("last_document_context"),
                total_tokens=int(meta.get("total_tokens") or 0),
            )

        if final_summary:
            state.conversation_summary = final_summary

        return await self.update_conversation_state(
            user_id,
            state,
            mark_ended=True,
        )


async def get_chat_history_service() -> ChatHistoryService:
    return ChatHistoryService()
