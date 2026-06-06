from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime, timezone
from typing import Iterable

from app.chat.chat_session_service import ChatSessionService
from app.chat.chat_history_service import ChatHistoryService
from app.chat.schemas import (
    ChatAction,
    ChatConversationState,
    ChatStudyResult,
    ChatUploadedDocument,
)
from app.rag.rag_agent import RAGAgent
from app.rag.retriever import DocumentRetriever
from app.rag.vector_store import get_vector_store_manager_with_fallback
from app.schemas.course_schema import CourseMetadata
from app.schemas.quiz_schema import DifficultyLevel
from app.services.course_service import get_course_service
from app.services.course_summary_service import get_course_summary_service
from app.services.flashcard_service import get_flashcard_service
from app.utils.logger import logger


@dataclass
class ResolvedStudyTarget:
    documents: list[ChatUploadedDocument]
    scope: str


class ChatStudyService:
    def __init__(self) -> None:
        self._session = ChatSessionService()
        self._history = ChatHistoryService()

    async def register_uploaded_document(
        self,
        *,
        conversation_id: str,
        document_id: str,
        filename: str,
        course_title: str,
    ) -> None:
        state = await self._session.get(conversation_id)
        if state is None:
            logger.warning("Chat upload registration skipped, conversation missing | conversation_id={}", conversation_id)
            return

        uploaded_at = datetime.now(timezone.utc).isoformat()
        state.last_document_context = {"document_id": document_id}

        state.uploaded_documents = [
            doc for doc in state.uploaded_documents if doc.document_id != document_id
        ]
        state.uploaded_documents.append(
            ChatUploadedDocument(
                document_id=document_id,
                filename=filename,
                course_title=course_title or filename,
                uploaded_at=uploaded_at,
            )
        )
        await self._session.update(state)
        await self._history.update_conversation_state(
            state.user_id,
            state,
            mark_ended=False,
        )

    def has_uploaded_documents(self, state: ChatConversationState) -> bool:
        return bool(state.uploaded_documents)

    def should_offer_study_choices(self, message_text: str) -> bool:
        text = (message_text or "").strip().lower()
        if not text:
            return True
        generic_prompts = (
            "what can you do",
            "what should i do",
            "what do you want",
            "what next",
            "help me study",
            "study this",
            "use this pdf",
        )
        return any(prompt in text for prompt in generic_prompts)

    def detect_intent(self, message_text: str) -> str | None:
        text = f" {(message_text or '').strip().lower()} "
        if not text.strip():
            return None
        if any(token in text for token in (" summary ", " summarize ", " summarise ", " recap ", " cheatsheet ", " cheat sheet ")):
            return "summary"
        if any(token in text for token in (" flashcard ", " flashcards ", " study cards ", " cards from ")):
            return "flashcards"
        if any(token in text for token in (" quiz ", " mcq ", " multiple choice ", " test me ", " generate questions ", " make questions ")):
            return "quiz"
        return None

    def build_choice_actions(self, document_ids: Iterable[str]) -> list[ChatAction]:
        ids = list(document_ids)
        return [
            ChatAction(label="Build Assignment", action_type="study_mode", target_kind="documents", target_ids=ids, payload={"mode": "quiz"}),
            ChatAction(label="Flip Flashcards", action_type="study_mode", target_kind="documents", target_ids=ids, payload={"mode": "flashcards"}),
            ChatAction(label="Quick Summary", action_type="study_mode", target_kind="documents", target_ids=ids, payload={"mode": "summary"}),
        ]

    def build_choice_response(self, state: ChatConversationState) -> dict:
        docs = sorted(state.uploaded_documents, key=lambda item: item.uploaded_at)
        latest = docs[-1] if docs else None
        response = (
            f"Your PDF is ready: {latest.course_title}. Want me to turn it into an assignment, a flashcard deck, or a quick study snapshot?"
            if latest
            else "Your PDF is ready. I can turn it into an assignment, a flashcard deck, or a quick study snapshot."
        )
        return {
            "response": response,
            "message_type": "study_choice",
            "actions": [action.model_dump() for action in self.build_choice_actions(doc.document_id for doc in docs)],
        }

    def resolve_target_documents(
        self,
        *,
        state: ChatConversationState,
        message_text: str,
    ) -> ResolvedStudyTarget:
        docs = sorted(state.uploaded_documents, key=lambda item: item.uploaded_at)
        if not docs:
            return ResolvedStudyTarget(documents=[], scope="none")

        text = (message_text or "").lower()
        if "all pdf" in text or "all the pdf" in text or "all documents" in text or "all files" in text:
            return ResolvedStudyTarget(documents=docs, scope="merged")

        matched = []
        for doc in docs:
            title = (doc.course_title or "").lower()
            filename = (doc.filename or "").lower()
            if title and title in text:
                matched.append(doc)
            elif filename and filename in text:
                matched.append(doc)

        if matched:
            return ResolvedStudyTarget(
                documents=matched,
                scope="single" if len(matched) == 1 else "merged",
            )

        if len(docs) == 1:
            return ResolvedStudyTarget(documents=docs, scope="single")

        return ResolvedStudyTarget(documents=docs, scope="merged")

    async def generate_study_result(
        self,
        *,
        state: ChatConversationState,
        user_id: str,
        message_text: str,
        intent: str,
    ) -> ChatStudyResult:
        target = self.resolve_target_documents(state=state, message_text=message_text)
        metadata_items = await self._load_metadata(target.documents)
        merged_metadata = self._merge_metadata(metadata_items, target.documents)
        vector_manager = get_vector_store_manager_with_fallback()
        retriever = DocumentRetriever(vector_manager)

        if intent == "summary":
            summary_service = await get_course_summary_service()
            course_text = self._collect_course_text(
                retriever=retriever,
                metadata=merged_metadata,
                document_ids=[doc.document_id for doc in target.documents],
                fallback_query="course summary key points",
            )
            summary = await summary_service.generate_summary_payload(
                metadata=merged_metadata,
                course_text=course_text,
                language="en",
            )
            return ChatStudyResult(
                type="summary",
                scope=target.scope,
                document_ids=[doc.document_id for doc in target.documents],
                title=summary.title,
                payload=summary.model_dump(by_alias=True),
            )

        if intent == "flashcards":
            flashcard_service = await get_flashcard_service()
            course_text = self._collect_course_text(
                retriever=retriever,
                metadata=merged_metadata,
                document_ids=[doc.document_id for doc in target.documents],
                fallback_query="flashcard study points",
            )
            flashcards = await flashcard_service.generate_flashcards_payload(
                metadata=merged_metadata,
                course_text=course_text,
                language="en",
                difficulty="medium",
            )
            return ChatStudyResult(
                type="flashcards",
                scope=target.scope,
                document_ids=[doc.document_id for doc in target.documents],
                title=flashcards.title,
                payload=flashcards.model_dump(by_alias=True),
            )

        quiz = await self._generate_quiz_payload(
            retriever=retriever,
            metadata=merged_metadata,
            document_ids=[doc.document_id for doc in target.documents],
        )
        return ChatStudyResult(
            type="quiz",
            scope=target.scope,
            document_ids=[doc.document_id for doc in target.documents],
            title=merged_metadata.course_title,
            payload=quiz,
        )

    async def _load_metadata(self, documents: list[ChatUploadedDocument]) -> list[CourseMetadata]:
        course_service = await get_course_service()
        metadata_items: list[CourseMetadata] = []
        for doc in documents:
            metadata = await course_service.get_metadata_from_firebase(doc.document_id)
            if metadata is None:
                metadata = CourseMetadata(
                    course_id=doc.document_id,
                    course_title=doc.course_title or doc.filename,
                    course_instructor=None,
                    course_description=f"Uploaded PDF: {doc.course_title or doc.filename}",
                    course_details=[],
                    starter_questions=[],
                )
            metadata_items.append(metadata)
        return metadata_items

    def _merge_metadata(
        self,
        metadata_items: list[CourseMetadata],
        documents: list[ChatUploadedDocument],
    ) -> CourseMetadata:
        latest = documents[-1]
        if len(metadata_items) == 1:
            return metadata_items[0]

        details: list[str] = []
        for item in metadata_items:
            for detail in item.course_details:
                if detail and detail not in details:
                    details.append(detail)

        merged_title = f"Combined course: {latest.course_title} + {len(metadata_items) - 1} more"
        merged_description = "Combined study context from multiple uploaded PDFs."
        return CourseMetadata(
            course_id=f"chat-merged-{latest.document_id}",
            course_title=merged_title,
            course_instructor=None,
            course_description=merged_description,
            course_details=details[:12],
            starter_questions=[],
            category=metadata_items[-1].category,
        )

    def _collect_course_text(
        self,
        *,
        retriever: DocumentRetriever,
        metadata: CourseMetadata,
        document_ids: list[str],
        fallback_query: str,
    ) -> str:
        collected: list[tuple[float, str]] = []
        seen: set[str] = set()
        query = fallback_query
        if metadata.course_title:
            query = f"{fallback_query} | title: {metadata.course_title}"

        for document_id in document_ids:
            try:
                chunks = retriever.retrieve(document_id=document_id, query=query, top_k=8)
            except Exception:
                chunks = retriever.vector_store_manager.get_all_chunks(document_id)[:8]

            for chunk in chunks:
                text = (chunk.page_content or "").strip()
                if not text or text in seen:
                    continue
                seen.add(text)
                score = float(chunk.metadata.get("score", 0.0) or 0.0)
                collected.append((score, text))

        if not collected:
            return f"{metadata.course_title}\n{metadata.course_description}\n" + "\n".join(metadata.course_details)

        collected.sort(key=lambda item: item[0], reverse=True)
        return "\n\n".join(text for _, text in collected[:12])[:14000]

    async def _generate_quiz_payload(
        self,
        *,
        retriever: DocumentRetriever,
        metadata: CourseMetadata,
        document_ids: list[str],
    ) -> dict:
        context_chunks: list[str] = []
        query = retriever.build_retrieval_query(DifficultyLevel.MEDIUM.value, 5)
        seen: set[str] = set()
        for document_id in document_ids:
            try:
                chunks = retriever.retrieve(document_id, query, top_k=6)
            except Exception:
                chunks = retriever.vector_store_manager.get_all_chunks(document_id)[:6]
            for chunk in chunks:
                text = (chunk.page_content or "").strip()
                if text and text not in seen:
                    seen.add(text)
                    context_chunks.append(text)

        rag_agent = RAGAgent(retriever=retriever)
        quiz = await rag_agent._generate_from_context(
            metadata.course_id,
            DifficultyLevel.MEDIUM,
            5,
            None,
            context_chunks[:10],
        )
        return quiz.model_dump(mode="json")
