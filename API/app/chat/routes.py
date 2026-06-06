from __future__ import annotations

from fastapi import APIRouter, HTTPException, status, Query
from app.utils.logger import logger

from app.chat.schemas import (
    ChatStartRequest,
    ChatMessageRequest,
    ChatResumeRequest,
    ChatEndRequest,
)
from app.chat.chat_session_service import ChatSessionService
from app.chat.chat_orchestrator_service import ChatOrchestratorService
from app.chat.chat_history_service import ChatHistoryService


router = APIRouter()


@router.post("/chat/start", status_code=status.HTTP_200_OK, tags=["Chat"])
async def chat_start(request: ChatStartRequest):
    try:
        svc = ChatSessionService()
        state = await svc.create(request.user_id)
        history = ChatHistoryService()
        await history.create_conversation(request.user_id, state)
        logger.info(f"CHAT_START | user_id={request.user_id} | conversation_id={state.conversation_id}")
        return {
            "status": "started",
            "conversation_id": state.conversation_id,
            "meta": {
                "conversation_id": state.conversation_id,
                "title": state.title,
                "started_at": state.started_at,
                "last_update": state.last_update,
                "ended": state.ended,
                "last_message_preview": state.last_message_preview,
            },
        }
    except Exception as e:
        logger.error(f"Failed to start chat for user {request.user_id}: {e}")
        raise HTTPException(status_code=500, detail="Failed to start conversation")


@router.post("/chat/message", status_code=status.HTTP_200_OK, tags=["Chat"])
async def chat_message(request: ChatMessageRequest):
    try:
        logger.info(f"CHAT_MESSAGE endpoint hit | conversation_id={request.conversation_id} | user_id={request.user_id} | message_preview='{(request.message or '')[:140]}'")
        orchestrator = ChatOrchestratorService()
        result = await orchestrator.process_message(
            conversation_id=request.conversation_id,
            user_id=request.user_id,
            message_text=request.message,
        )

        return result
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Error in /chat/message: {e}")
        raise HTTPException(status_code=500, detail="Failed to process message")


@router.get("/chat/conversations", status_code=status.HTTP_200_OK, tags=["Chat"])
async def chat_conversations(user_id: str = Query(...)):
    try:
        history = ChatHistoryService()
        conversations = await history.list_conversations(user_id=user_id)
        return {"conversations": conversations}
    except Exception as e:
        logger.error(f"Failed to list chat conversations for {user_id}: {e}")
        raise HTTPException(status_code=500, detail="Failed to list conversations")


@router.get("/chat/history", status_code=status.HTTP_200_OK, tags=["Chat"])
async def chat_history(conversation_id: str = Query(...), user_id: str = Query(...)):
    try:
        history = ChatHistoryService()
        data = await history.load_history(user_id=user_id, conversation_id=conversation_id)
        return data
    except Exception as e:
        logger.error(f"Failed to load chat history for {user_id}/{conversation_id}: {e}")
        raise HTTPException(status_code=500, detail="Failed to load history")


@router.post("/chat/resume", status_code=status.HTTP_200_OK, tags=["Chat"])
async def chat_resume(request: ChatResumeRequest):
    try:
        history = ChatHistoryService()
        state = await history.rebuild_state(
            user_id=request.user_id,
            conversation_id=request.conversation_id,
        )
        if state is None:
            raise HTTPException(status_code=404, detail="Conversation not found")

        state.ended = False
        state.ended_at = None
        session_svc = ChatSessionService()
        await session_svc.update(state)
        await history.update_conversation_state(
            request.user_id,
            state,
            mark_ended=False,
        )

        payload = await history.load_history(
            user_id=request.user_id,
            conversation_id=request.conversation_id,
        )
        return payload
    except HTTPException:
        raise
    except Exception as e:
        logger.error(
            f"Failed to resume chat conversation {request.user_id}/{request.conversation_id}: {e}"
        )
        raise HTTPException(status_code=500, detail="Failed to resume conversation")


@router.post("/chat/end", status_code=status.HTTP_200_OK, tags=["Chat"])
async def chat_end(request: ChatEndRequest):
    try:
        session_svc = ChatSessionService()
        state = await session_svc.get(request.conversation_id)
        if state is None:
            history = ChatHistoryService()
            state = await history.rebuild_state(
                user_id=request.user_id,
                conversation_id=request.conversation_id,
            )
            if state is None:
                raise HTTPException(status_code=404, detail="Conversation not found")

        history = ChatHistoryService()
        await history.finalize_conversation(user_id=request.user_id, conversation_id=request.conversation_id, final_summary=state.conversation_summary)
        await session_svc.clear(request.conversation_id)

        return {"status": "ended"}
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Failed to end conversation {request.conversation_id}: {e}")
        raise HTTPException(status_code=500, detail="Failed to end conversation")
