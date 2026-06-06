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
from app.chat.chat_study_service import ChatStudyService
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
        self._study = ChatStudyService()

    async def _call_hf_api(self, prompt: str) -> str:
        """Call HuggingFace router/OpenAI-compatible chat completions."""
        if settings.LLM_API_BASE_URL:
            url = settings.LLM_API_BASE_URL
        elif settings.HF_INFERENCE_ENDPOINT:
            url = settings.HF_INFERENCE_ENDPOINT
        else:
            url = "https://router.huggingface.co/v1/chat/completions"

        api_key = settings.LLM_API_KEY or settings.HUGGINGFACE_TOKEN
        headers = {
            "Authorization": f"Bearer {api_key}",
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
            state = await self._history.rebuild_state(user_id, conversation_id)
            if state is None:
                raise ValueError(f"Conversation not found: {conversation_id}")
            await self._session.update(state)

        logger.info(
            f"process_message called | conversation_id={conversation_id} | user_id={user_id} | "
            f"turn_count={state.turn_count} | message_preview='{(message_text or '')[:120]}'"
        )

        # STEP 2: Retrieval-first flow (embed & search before deciding)
        assistant_text = ""
        mode = "smalltalk"
        message_type = "text"
        actions = []
        study_result = None
        try:
            if self._study.has_uploaded_documents(state):
                if self._study.should_offer_study_choices(message_text):
                    choice_response = self._study.build_choice_response(state)
                    assistant_text = choice_response["response"]
                    message_type = choice_response["message_type"]
                    actions = choice_response["actions"]
                    mode = "study_choice"
                else:
                    study_intent = self._study.detect_intent(message_text)
                    if study_intent:
                        generated = await self._study.generate_study_result(
                            state=state,
                            user_id=user_id,
                            message_text=message_text,
                            intent=study_intent,
                        )
                        assistant_text = f"I prepared {study_intent} for {generated.title}."
                        mode = study_intent
                        message_type = "study_result"
                        study_result = generated.model_dump()
                        actions = [
                            {
                                "label": (
                                    "Open Assignment"
                                    if study_intent == "quiz"
                                    else "Open Flashcards"
                                    if study_intent == "flashcards"
                                    else "Open Summary"
                                ),
                                "action_type": "open_study_result",
                                "target_kind": "study_result",
                                "target_ids": generated.document_ids,
                                "payload": {"mode": study_intent},
                            }
                        ]

            if assistant_text:
                raise StopAsyncIteration()

            # Determine document context (prefer conversation state)
            document_id = None
            if state.last_document_context and isinstance(state.last_document_context, dict):
                document_id = state.last_document_context.get("document_id")

            if not document_id:
                import re

                m = re.search(r"[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}", message_text)
                if m:
                    document_id = m.group(0)

            if not document_id:
                # No document to search — treat as smalltalk / general LLM path
                logger.info("No document_id found — skipping retrieval; routing to LLM smalltalk path")
                prompt_parts = []
                if state.conversation_summary:
                    prompt_parts.append(f"Conversation summary: {state.conversation_summary}")
                if state.recent_messages:
                    recent = "\n".join([f"{m.role}: {m.content}" for m in state.recent_messages])
                    prompt_parts.append(f"Recent messages:\n{recent}")
                prompt_parts.append(f"User: {message_text}")
                prompt = "\n\n".join(prompt_parts)
                assistant_text = await self._call_hf_api(prompt)
            else:
                # Run retrieval for the detected document_id
                vector_manager = get_vector_store_manager_with_fallback()
                retriever = DocumentRetriever(vector_manager)

                pre_context, is_follow_up = await self._memory.prepare_context_for_query(conversation_id, message_text)
                logger.debug(f"Pre-retrieval context | is_follow_up={is_follow_up} | pre_context_len={len(pre_context or '')}")

                query = (pre_context or "") + " " + message_text
                logger.info(f"Running retriever | document_id={document_id} | query_preview='{query[:160]}' | top_k={settings.RETRIEVER_TOP_K}")

                chunks = retriever.retrieve(document_id=document_id, query=query, top_k=settings.RETRIEVER_TOP_K)
                logger.info(f"Retriever returned {len(chunks)} chunks for document_id={document_id}")

                if not chunks:
                    assistant_text = "No relevant document content was found for the referenced document. I can't answer from the document without context."
                    logger.info("Retriever returned no chunks")
                else:
                    top_score = chunks[0].metadata.get("score", 0)
                    try:
                        top_score = float(top_score)
                    except Exception:
                        top_score = 0.0

                    # Ask router whether we should use retrieval, based on score
                    intent = self._router.classify(top_score)
                    needs_retrieval = intent.get("needs_retrieval", False)
                    mode = intent.get("mode", "smalltalk")
                    logger.info(f"Intent by score | top_score={top_score:.4f} | needs_retrieval={needs_retrieval} | mode={mode}")

                    # Near-zero handling: very low scores should result in explicit 'unknown'
                    near_zero = getattr(settings, "RETRIEVER_NEAR_ZERO_THRESHOLD", 0.02)
                    if top_score <= near_zero:
                        assistant_text = "I don't have enough information to answer that from the available documents."
                        logger.info("Top score near zero — withholding answer to avoid hallucination")
                    elif needs_retrieval:
                        # Use grouped parent contexts for LLM prompt
                        parent_contexts = retriever.group_small_to_big(chunks, parent_size=settings.PARENT_CHUNK_SIZE)
                        logger.debug(f"Grouped into {len(parent_contexts)} parent contexts")

                        recent_msgs = "\n".join([f"{m.role}: {m.content}" for m in state.recent_messages])

                        grouped_text = "\n\n---\n\n".join(parent_contexts)
                        logger.info("Calling LLM with grouped contexts")
                        assistant_text = await self._call_hf_api(
                            (
                                "Answer the user using ONLY the retrieved context below. If the context doesn't contain the answer, say you don't know.\n\n"
                                f"Retrieved Contexts (grouped):\n{grouped_text}\n\n"
                                f"Conversation summary: {state.conversation_summary or 'none'}\n\n"
                                f"Recent messages:\n{recent_msgs}\n\n"
                                f"User: {message_text}\n\n"
                                "Instructions: Answer using the retrieved context and do not hallucinate."
                            )
                        )
                        logger.info(f"LLM returned response len={len(assistant_text or '')} chars")
                        # store last retrieved chunk previews and doc context
                        state.last_retrieved_chunks = [c.page_content[:300] for c in chunks]
                        state.last_document_context = {"document_id": document_id}
                        logger.debug(f"Stored last_retrieved_chunks (count={len(state.last_retrieved_chunks)}) and last_document_context")
                    else:
                        # Score below retrieval threshold but not near-zero — answer without chunks
                        logger.info("Score below retrieval threshold — routing to LLM smalltalk path without retrieved context")
                        prompt_parts = []
                        if state.conversation_summary:
                            prompt_parts.append(f"Conversation summary: {state.conversation_summary}")
                        if state.recent_messages:
                            recent = "\n".join([f"{m.role}: {m.content}" for m in state.recent_messages])
                            prompt_parts.append(f"Recent messages:\n{recent}")
                        prompt_parts.append(f"User: {message_text}")
                        prompt = "\n\n".join(prompt_parts)
                        assistant_text = await self._call_hf_api(prompt)
        except StopAsyncIteration:
            pass
        except FileNotFoundError:
            assistant_text = "No indexed document found for the referenced document id."
            logger.info("Vector store has no index for requested document")
        except Exception as e:
            logger.error(f"RAG retrieval error: {e}")
            assistant_text = "An error occurred while retrieving document context."
        except Exception as e:
            logger.error(f"Failed to generate assistant response for {conversation_id}: {e}")
            assistant_text = "An internal error occurred while generating a response."

        # STEP 4: Store both user and assistant messages in history
        ts = datetime.utcnow().isoformat()
        user_msg = ChatMessage(role="user", content=message_text, timestamp=ts)
        assistant_msg = ChatMessage(
            role="assistant",
            content=assistant_text,
            timestamp=datetime.utcnow().isoformat(),
            message_type=message_type,
            actions=actions,
            study_result=study_result,
        )

        try:
            user_msg_id = await self._history.save_message(user_id, conversation_id, user_msg)
            assistant_msg_id = await self._history.save_message(user_id, conversation_id, assistant_msg)
            logger.debug(f"Saved history messages | user_msg_id={user_msg_id} | assistant_msg_id={assistant_msg_id}")
        except Exception as e:
            logger.warning(f"Failed to persist chat history for {conversation_id}: {e}")

        # STEP 5: Update memory (append both messages)
        try:
            await self._memory.append_message(conversation_id, user_msg)
            updated_state = await self._memory.append_message(conversation_id, assistant_msg)
            if updated_state:
                # update current_mode and persist
                updated_state.current_mode = mode
                updated_state.title = state.title
                updated_state.last_document_context = state.last_document_context
                updated_state.last_retrieved_chunks = state.last_retrieved_chunks
                updated_state.uploaded_documents = state.uploaded_documents
                updated_state.ended = False
                updated_state.ended_at = None
                await self._session.update(updated_state)
                await self._history.update_conversation_state(
                    user_id,
                    updated_state,
                    last_message=assistant_msg,
                    title_source=message_text,
                    mark_ended=False,
                )
                logger.debug(
                    f"Memory updated | conversation_id={conversation_id} | turn_count={updated_state.turn_count} | "
                    f"summary_len={len(updated_state.conversation_summary or '')}"
                )
            else:
                logger.debug(f"Memory append returned no state for conversation {conversation_id}")
        except Exception as e:
            logger.warning(f"Failed to update memory for {conversation_id}: {e}")

        # STEP 6: Return response
        return {
            "conversation_id": conversation_id,
            "response": assistant_text,
            "mode_used": mode,
            "turn_count": state.turn_count,
            "message_type": message_type,
            "actions": actions,
            "study_result": study_result,
        }


async def get_chat_orchestrator() -> ChatOrchestratorService:
    return ChatOrchestratorService()
