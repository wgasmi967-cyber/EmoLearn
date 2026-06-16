from typing import Any

from fastapi import APIRouter, Header, HTTPException, status
from firebase_admin import firestore
from pydantic import BaseModel, Field

from app.api.profile_routes import _require_user
from app.services.firebase_client import get_db


router = APIRouter(prefix="/home", tags=["Home"])


class FavoriteCourseRequest(BaseModel):
    course_id: str = Field(default="", alias="courseId")
    source_doc_id: str = Field(default="", alias="sourceDocId")
    course_title: str = Field(default="Untitled course", alias="courseTitle")
    course_instructor: str = Field(
        default="Unknown instructor",
        alias="courseInstructor",
    )
    course_description: str = Field(default="", alias="courseDescription")
    course_details: list[Any] = Field(default_factory=list, alias="courseDetails")
    starter_questions: list[Any] = Field(
        default_factory=list,
        alias="starterQuestions",
    )
    category: str = Field(default="", alias="category")
    extracted_at: str = Field(default="", alias="extractedAt")

    class Config:
        populate_by_name = True


def _doc_data(doc: Any) -> dict[str, Any]:
    if not getattr(doc, "exists", False):
        return {}
    data = doc.to_dict()
    return data if isinstance(data, dict) else {}


def _merge_recent_course(
    recent: dict[str, Any] | None,
    course_data: dict[str, Any] | None,
) -> dict[str, Any] | None:
    if not recent:
        return None
    if not course_data:
        return dict(recent)

    merged = dict(recent)
    merged["course_details"] = (
        course_data.get("course_details")
        if isinstance(course_data.get("course_details"), list)
        else course_data.get("details")
        if isinstance(course_data.get("details"), list)
        else recent.get("course_details")
        if isinstance(recent.get("course_details"), list)
        else []
    )
    merged["starter_questions"] = (
        course_data.get("starter_questions")
        if isinstance(course_data.get("starter_questions"), list)
        else recent.get("starter_questions")
        if isinstance(recent.get("starter_questions"), list)
        else []
    )
    merged.setdefault("course_title", course_data.get("course_title") or course_data.get("title"))
    merged.setdefault(
        "course_instructor",
        course_data.get("course_instructor") or course_data.get("instructor"),
    )
    merged.setdefault(
        "course_description",
        course_data.get("course_description") or course_data.get("description"),
    )
    merged.setdefault(
        "category",
        course_data.get("category") or course_data.get("course_category"),
    )
    return merged


def _load_recent_course(user_data: dict[str, Any]) -> dict[str, Any] | None:
    recent_raw = user_data.get("Recent_Course")
    recent = dict(recent_raw) if isinstance(recent_raw, dict) else None
    if not recent:
        return None

    source_doc_id = str(recent.get("source_doc_id") or recent.get("course_id") or "")
    if not source_doc_id:
        return recent

    course_doc = get_db().collection("courses").document(source_doc_id).get()
    return _merge_recent_course(recent, _doc_data(course_doc))


def _load_explore_courses(limit: int = 10) -> list[dict[str, Any]]:
    query = get_db().collection("courses").limit(limit)
    courses: list[dict[str, Any]] = []
    for doc in query.stream():
        data = _doc_data(doc)
        if data:
            courses.append({**data, "docId": doc.id})
    return courses


def _load_favorite_keys(user_id: str) -> list[str]:
    favorites = (
        get_db()
        .collection("users")
        .document(user_id)
        .collection("Favorite_Courses")
        .stream()
    )
    return [doc.id for doc in favorites]


def _load_favorite_courses(user_id: str) -> list[dict[str, Any]]:
    favorites = (
        get_db()
        .collection("users")
        .document(user_id)
        .collection("Favorite_Courses")
        .order_by("saved_at", direction=firestore.Query.DESCENDING)
        .stream()
    )
    courses: list[dict[str, Any]] = []
    for doc in favorites:
        data = _doc_data(doc)
        if data:
            courses.append({**data, "docId": doc.id})
    return courses


@router.get("/{user_id}", status_code=status.HTTP_200_OK)
async def get_home_snapshot(
    user_id: str,
    authorization: str | None = Header(default=None),
) -> dict[str, Any]:
    _require_user(user_id, authorization)
    user_doc = get_db().collection("users").document(user_id).get()
    user_data = _doc_data(user_doc)

    return {
        "user": user_data,
        "recentCourse": _load_recent_course(user_data),
        "exploreCourses": _load_explore_courses(),
        "favoriteCourseKeys": _load_favorite_keys(user_id),
    }


@router.get("/{user_id}/favorites", status_code=status.HTTP_200_OK)
async def get_favorites(
    user_id: str,
    authorization: str | None = Header(default=None),
) -> dict[str, Any]:
    _require_user(user_id, authorization)
    return {"favoriteCourseKeys": _load_favorite_keys(user_id)}


@router.get("/{user_id}/favorites/details", status_code=status.HTTP_200_OK)
async def get_favorite_courses(
    user_id: str,
    authorization: str | None = Header(default=None),
) -> dict[str, Any]:
    _require_user(user_id, authorization)
    courses = _load_favorite_courses(user_id)
    return {
        "favoriteCourses": courses,
        "favoriteCourseKeys": [doc["docId"] for doc in courses],
    }


class RecentCourseRequest(BaseModel):
    course_id: str = Field(default="", alias="courseId")
    source_doc_id: str = Field(default="", alias="sourceDocId")
    course_title: str = Field(default="Untitled course", alias="courseTitle")
    course_instructor: str = Field(
        default="Unknown instructor",
        alias="courseInstructor",
    )
    course_description: str = Field(default="", alias="courseDescription")
    course_details: list[Any] = Field(default_factory=list, alias="courseDetails")
    starter_questions: list[Any] = Field(
        default_factory=list,
        alias="starterQuestions",
    )
    category: str = Field(default="", alias="category")
    extracted_at: str = Field(default="", alias="extractedAt")

    class Config:
        populate_by_name = True


@router.put("/{user_id}/recent", status_code=status.HTTP_200_OK)
async def set_recent_course(
    user_id: str,
    request: RecentCourseRequest,
    authorization: str | None = Header(default=None),
) -> dict[str, Any]:
    _require_user(user_id, authorization)
    source_doc_id = request.source_doc_id or request.course_id
    recent = {
        "course_id": request.course_id or source_doc_id,
        "source_doc_id": source_doc_id,
        "course_title": request.course_title or "Untitled course",
        "course_instructor": request.course_instructor or "Unknown instructor",
        "course_description": request.course_description,
        "course_details": request.course_details,
        "starter_questions": request.starter_questions,
        "category": request.category,
        "extracted_at": request.extracted_at,
        "saved_at": firestore.SERVER_TIMESTAMP,
    }
    get_db().collection("users").document(user_id).set(
        {"Recent_Course": recent},
        merge=True,
    )
    return {"status": "ok"}


@router.put("/{user_id}/favorites/{course_key}", status_code=status.HTTP_200_OK)
async def add_favorite(
    user_id: str,
    course_key: str,
    request: FavoriteCourseRequest,
    authorization: str | None = Header(default=None),
) -> dict[str, Any]:
    _require_user(user_id, authorization)
    if not course_key.strip():
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Course key is required.",
        )

    source_doc_id = request.source_doc_id or request.course_id or course_key
    payload = {
        "course_id": request.course_id or source_doc_id,
        "source_doc_id": source_doc_id,
        "course_title": request.course_title or "Untitled course",
        "course_instructor": request.course_instructor or "Unknown instructor",
        "course_description": request.course_description,
        "course_details": request.course_details,
        "starter_questions": request.starter_questions,
        "category": request.category,
        "extracted_at": request.extracted_at,
        "saved_at": firestore.SERVER_TIMESTAMP,
    }

    (
        get_db()
        .collection("users")
        .document(user_id)
        .collection("Favorite_Courses")
        .document(course_key)
        .set(payload, merge=True)
    )
    return {"status": "ok", "favoriteCourseKeys": _load_favorite_keys(user_id)}


@router.delete("/{user_id}/favorites/{course_key}", status_code=status.HTTP_200_OK)
async def delete_favorite(
    user_id: str,
    course_key: str,
    authorization: str | None = Header(default=None),
) -> dict[str, Any]:
    _require_user(user_id, authorization)
    (
        get_db()
        .collection("users")
        .document(user_id)
        .collection("Favorite_Courses")
        .document(course_key)
        .delete()
    )
    return {"status": "ok", "favoriteCourseKeys": _load_favorite_keys(user_id)}
