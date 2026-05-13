from __future__ import annotations

import asyncio
import httpx
from datetime import datetime
from typing import Optional

from app.chat.chat_session_service import ChatSessionService
from app.chat.chat_memory_service import ChatMemoryService
from app.chat.chat_intent_router import ChatIntentRouter
from app.chat.chat_history_service import ChatHistoryService
from app.chat.schemas import ChatMessage, ChatConversationState
from app.utils.config import settings
from app.utils.logger import logger

from app.rag.retriever import DocumentRetriever
from app.rag.vector_store import get_vector_store_manager_with_fallback


class ChatOrchestratorService:
    """Main processing pipeline for chat messages.

    process_message(...) implements the required flow:
      - load state
      - classify
      - route to mode
      - generate
      - persist messages
      - update memory
    """

    def __init__(self):
        self._session = ChatSessionService()
        self._memory = ChatMemoryService()
        self._history = ChatHistoryService()
        self._router = ChatIntentRouter()

    async def _call_hf_api(self, prompt: str) -> str:
        """Call HuggingFace router/OpenAI-compatible chat completions."""
        if settings.HF_INFERENCE_ENDPOINT:
            url = settings.HF_INFERENCE_ENDPOINT
        else:
            url = "https://router.huggingface.co/v1/chat/completions"

        headers = {
            "Authorization": f"Bearer {settings.HUGGINGFACE_TOKEN}",
            "Content-Type": "application/json",
        }

        payload = {
            "model": settings.LLM_MODEL_NAME,
            "messages": [{"role": "user", "content": prompt}],
            "max_tokens": settings.LLM_MAX_NEW_TOKENS,
            "temperature": settings.LLM_TEMPERATURE,
        }

        async with httpx.AsyncClient(timeout=120.0) as client:
            for attempt in range(1, 4):
                try:
                    logger.debug(f"LLM call attempt {attempt} | url={url}")
                    resp = await client.post(url=url, headers=headers, json=payload)
                    if resp.status_code == 200:
                        data = resp.json()
                        return data["choices"][0]["message"]["content"]
                    if resp.status_code in (429, 503):
                        # retryable
                        await asyncio.sleep(5 * attempt)
                        continue
                    # non-retryable error
                    raise RuntimeError(f"LLM error {resp.status_code}: {resp.text}")
                except httpx.RequestError as e:
                    logger.warning(f"LLM request failed: {e}")
                    await asyncio.sleep(2 * attempt)
                    continue

        raise RuntimeError("LLM call failed after retries")

    async def process_message(self, conversation_id: str, user_id: str, message_text: str) -> dict:
        # STEP 1: Load conversation state
        state = await self._session.get(conversation_id)
        if state is None:
            raise ValueError(f"Conversation not found: {conversation_id}")

        # STEP 2: Classify intent (use pre-existing state, before adding this message)
        intent = self._router.classify(message_text, state)
        mode = intent.get("mode", "general")

        # STEP 3: Route by mode and generate response
        assistant_text = ""
        try:
            if mode == "general":
                prompt_parts = []
                if state.conversation_summary:
                    prompt_parts.append(f"Conversation summary: {state.conversation_summary}")
                if state.recent_messages:
                    recent = "\n".join([f"{m.role}: {m.content}" for m in state.recent_messages])
                    prompt_parts.append(f"Recent messages:\n{recent}")
                prompt_parts.append(f"User: {message_text}")
                prompt = "\n\n".join(prompt_parts)
                assistant_text = await self._call_hf_api(prompt)

            elif mode == "memory":
                prompt_parts = ["You are a helpful assistant continuing a previous conversation. Be concise and reference prior messages when helpful."]
                if state.conversation_summary:
                    prompt_parts.append(f"Conversation summary: {state.conversation_summary}")
                if state.recent_messages:
                    recent = "\n".join([f"{m.role}: {m.content}" for m in state.recent_messages])
                    prompt_parts.append(f"Recent messages:\n{recent}")
                prompt_parts.append(f"User: {message_text}")
                prompt = "\n\n".join(prompt_parts)
                assistant_text = await self._call_hf_api(prompt)

            elif mode == "rag":
                # Determine document id from conversation context or user message
                document_id = None
                if state.last_document_context and isinstance(state.last_document_context, dict):
                    document_id = state.last_document_context.get("document_id")

                # Try to detect a UUID in the message as a fallback
                if not document_id:
                    import re

                    m = re.search(r"[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}", message_text)
                    if m:
                        document_id = m.group(0)

                if not document_id:
                    assistant_text = "I couldn't find any uploaded document or course to ground this answer. Please specify which course or upload you'd like me to use."  # explicit non-hallucination
                else:
                    try:
                        vector_manager = get_vector_store_manager_with_fallback()
                        retriever = DocumentRetriever(vector_manager)
                        query = (state.conversation_summary or "") + " " + message_text
                        chunks = retriever.retrieve(document_id=document_id, query=query, top_k=settings.RETRIEVER_TOP_K)
                        if not chunks:
                            assistant_text = "No relevant document content was found for the referenced document. I can't answer from the document without context."
                        else:
                            # Build augmented prompt
                            retrieved = "\n\n---\n\n".join([c.page_content for c in chunks])
                            recent_msgs = "\n".join([f"{m.role}: {m.content}" for m in state.recent_messages])
                            prompt = (
                                "Answer the user using ONLY the retrieved context below. If the context doesn't contain the answer, say you don't know.\n\n"
                                f"Retrieved Context:\n{retrieved}\n\n"
                                f"Conversation summary: {state.conversation_summary or 'none'}\n\n"
                                f"Recent messages:\n{recent_msgs}\n\n"
                                f"User: {message_text}\n\n"
                                "Instructions: Answer using the retrieved context and do not hallucinate."
                            )
                            assistant_text = await self._call_hf_api(prompt)
                            # store last retrieved chunk previews
                            state.last_retrieved_chunks = [c.page_content[:300] for c in chunks]
                            state.last_document_context = {"document_id": document_id}

                    except FileNotFoundError:
                        assistant_text = "No indexed document found for the referenced document id."
                    except Exception as e:
                        logger.error(f"RAG retrieval error: {e}")
                        assistant_text = "An error occurred while retrieving document context."

            else:
                # default fallback
                assistant_text = "Sorry, I couldn't determine how to answer that."

        except Exception as e:
            logger.error(f"Failed to generate assistant response for {conversation_id}: {e}")
            assistant_text = "An internal error occurred while generating a response."

        # STEP 4: Store both user and assistant messages in history
        ts = datetime.utcnow().isoformat()
        user_msg = ChatMessage(role="user", content=message_text, timestamp=ts)
        assistant_msg = ChatMessage(role="assistant", content=assistant_text, timestamp=datetime.utcnow().isoformat())

        try:
            await self._history.save_message(user_id, conversation_id, user_msg)
            await self._history.save_message(user_id, conversation_id, assistant_msg)
        except Exception as e:
            logger.warning(f"Failed to persist chat history for {conversation_id}: {e}")

        # STEP 5: Update memory (append both messages)
        try:
            await self._memory.append_message(conversation_id, user_msg)
            updated_state = await self._memory.append_message(conversation_id, assistant_msg)
            if updated_state:
                # update current_mode and persist
                updated_state.current_mode = mode
                await self._session.update(updated_state)
        except Exception as e:
            logger.warning(f"Failed to update memory for {conversation_id}: {e}")

        # STEP 6: Return response
        return {
            "conversation_id": conversation_id,
            "response": assistant_text,
            "mode_used": mode,
            "turn_count": state.turn_count,
        }


async def get_chat_orchestrator() -> ChatOrchestratorService:
    return ChatOrchestratorService()
