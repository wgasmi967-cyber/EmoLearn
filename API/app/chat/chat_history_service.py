from __future__ import annotations

import asyncio
from typing import List, Optional

from firebase_admin import firestore

from app.services.firebase_client import get_db
from app.chat.schemas import ChatMessage
from app.utils.logger import logger


class ChatHistoryService:
    """Persist chat histories into Firestore under:

    chat_histories/{user_id}/conversations/{conversation_id}
    """

    def __init__(self):
        self._db = get_db()

    async def save_message(self, user_id: str, conversation_id: str, message: ChatMessage) -> Optional[str]:
        conv_ref = (
            self._db.collection("chat_histories").document(user_id)
            .collection("conversations").document(conversation_id)
        )

        try:
            # Add to messages subcollection
            msg_dict = message.model_dump() if hasattr(message, "model_dump") else message.__dict__
            res = await asyncio.to_thread(conv_ref.collection("messages").add, msg_dict)

            # Update conversation metadata (last update)
            await asyncio.to_thread(conv_ref.set, {"last_update": firestore.SERVER_TIMESTAMP}, merge=True)

            # res is (DocumentReference, write_time) in blocking client; when called in thread we get a tuple
            try:
                doc_ref = res[0]
                return getattr(doc_ref, "id", None)
            except Exception:
                return None

        except Exception as e:
            logger.error(f"Failed to save chat message for {user_id}/{conversation_id}: {e}")
            return None

    async def load_history(self, user_id: str, conversation_id: str) -> dict:
        conv_ref = (
            self._db.collection("chat_histories").document(user_id)
            .collection("conversations").document(conversation_id)
        )

        try:
            doc_snap = await asyncio.to_thread(conv_ref.get)
        except Exception as e:
            logger.error(f"Failed to read chat conversation meta for {user_id}/{conversation_id}: {e}")
            raise

        meta = doc_snap.to_dict() if doc_snap and doc_snap.exists else {}

        try:
            # Retrieve messages (may be many; limit to 1000 here)
            query = conv_ref.collection("messages").order_by("timestamp").limit(1000)
            snaps = await asyncio.to_thread(query.get)
        except Exception:
            snaps = []

        messages = []
        for s in snaps:
            try:
                d = s.to_dict() or {}
                messages.append(d)
            except Exception:
                continue

        return {
            "conversation_id": conversation_id,
            "messages": messages,
            "meta": meta,
        }

    async def finalize_conversation(self, user_id: str, conversation_id: str, final_summary: Optional[str] = None) -> bool:
        conv_ref = (
            self._db.collection("chat_histories").document(user_id)
            .collection("conversations").document(conversation_id)
        )

        payload = {"ended": True, "endedAt": firestore.SERVER_TIMESTAMP}
        if final_summary:
            payload["conversation_summary"] = final_summary

        try:
            await asyncio.to_thread(conv_ref.set, payload, False)
            return True
        except Exception as e:
            logger.error(f"Failed to finalize conversation {user_id}/{conversation_id}: {e}")
            return False


async def get_chat_history_service() -> ChatHistoryService:
    return ChatHistoryService()
