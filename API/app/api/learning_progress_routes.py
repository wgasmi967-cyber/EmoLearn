from typing import Any, Optional

from fastapi import APIRouter, Depends, status
from pydantic import BaseModel, Field

from app.services.learning_progress_service import (
    LearningProgressService,
    get_learning_progress_service,
)


router = APIRouter(prefix="/learning/progress", tags=["Learning Progress"])


@router.get("/{user_id}", status_code=status.HTTP_200_OK)
async def list_user_course_progress(
    user_id: str,
    service: LearningProgressService = Depends(get_learning_progress_service),
) -> dict[str, Any]:
    return await service.list_user_courses(user_id=user_id)


class CourseProgressRequest(BaseModel):
    user_id: str = Field(alias="userId")
    course_id: str = Field(alias="courseId")
    module: str = "quiz"
    course_data: Optional[dict[str, Any]] = Field(default=None, alias="courseData")

    class Config:
        populate_by_name = True


class SummaryElapsedRequest(BaseModel):
    user_id: str = Field(alias="userId")
    course_id: str = Field(alias="courseId")
    elapsed_seconds: int = Field(alias="elapsedSeconds", ge=0)
    course_data: Optional[dict[str, Any]] = Field(default=None, alias="courseData")

    class Config:
        populate_by_name = True


class FlashcardSessionRequest(BaseModel):
    user_id: str = Field(alias="userId")
    course_id: str = Field(alias="courseId")
    cards_seen_in_session: int = Field(alias="cardsSeenInSession", ge=0)
    total_cards_in_deck: int = Field(alias="totalCardsInDeck", ge=0)
    course_data: Optional[dict[str, Any]] = Field(default=None, alias="courseData")

    class Config:
        populate_by_name = True


@router.post("/start", status_code=status.HTTP_200_OK)
async def start_course_progress(
    request: CourseProgressRequest,
    service: LearningProgressService = Depends(get_learning_progress_service),
) -> dict[str, Any]:
    record = await service.start_course(
        user_id=request.user_id,
        course_id=request.course_id,
        module=request.module,
        course_data=request.course_data,
    )
    return {"status": "ok", "record": record}


@router.post("/summary/opened", status_code=status.HTTP_200_OK)
async def summary_opened(
    request: CourseProgressRequest,
    service: LearningProgressService = Depends(get_learning_progress_service),
) -> dict[str, Any]:
    record = await service.record_summary_opened(
        user_id=request.user_id,
        course_id=request.course_id,
        course_data=request.course_data,
    )
    return {"status": "ok", "record": record}


@router.post("/summary/elapsed", status_code=status.HTTP_200_OK)
async def summary_elapsed(
    request: SummaryElapsedRequest,
    service: LearningProgressService = Depends(get_learning_progress_service),
) -> dict[str, Any]:
    record = await service.record_summary_elapsed(
        user_id=request.user_id,
        course_id=request.course_id,
        elapsed_seconds=request.elapsed_seconds,
        course_data=request.course_data,
    )
    return {"status": "ok", "record": record}


@router.post("/flashcards/swipe", status_code=status.HTTP_200_OK)
async def flashcard_swipe(
    request: CourseProgressRequest,
    service: LearningProgressService = Depends(get_learning_progress_service),
) -> dict[str, Any]:
    record = await service.record_flashcard_swipe(
        user_id=request.user_id,
        course_id=request.course_id,
        course_data=request.course_data,
    )
    return {"status": "ok", "record": record}


@router.post("/flashcards/session", status_code=status.HTTP_200_OK)
async def flashcard_session(
    request: FlashcardSessionRequest,
    service: LearningProgressService = Depends(get_learning_progress_service),
) -> dict[str, Any]:
    record = await service.finalize_flashcard_session(
        user_id=request.user_id,
        course_id=request.course_id,
        cards_seen_in_session=request.cards_seen_in_session,
        total_cards_in_deck=request.total_cards_in_deck,
        course_data=request.course_data,
    )
    return {"status": "ok", "record": record}


@router.delete("/{user_id}/{course_id}", status_code=status.HTTP_200_OK)
async def delete_course_progress(
    user_id: str,
    course_id: str,
    service: LearningProgressService = Depends(get_learning_progress_service),
) -> dict[str, Any]:
    await service.delete_course(user_id=user_id, course_id=course_id)
    return {"status": "deleted", "user_id": user_id, "course_id": course_id}
