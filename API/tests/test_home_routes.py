from fastapi import HTTPException
from starlette import status

import pytest

from app.api import home_routes


@pytest.mark.asyncio
async def test_missing_token_returns_401():
    with pytest.raises(HTTPException) as exc:
        await home_routes.get_home_snapshot("user-1", authorization=None)

    assert exc.value.status_code == status.HTTP_401_UNAUTHORIZED


class FakeDoc:
    def __init__(self, doc_id, data=None, exists=True):
        self.id = doc_id
        self._data = data or {}
        self.exists = exists
        self.deleted = False
        self.writes = []

    def to_dict(self):
        return self._data

    def set(self, payload, merge=False):
        self.writes.append((payload, merge))
        self._data.update(payload)
        self.exists = True

    def delete(self):
        self.deleted = True
        self.exists = False


class FakeCollection:
    def __init__(self, docs):
        self.docs = docs
        self.limit_value = None

    def document(self, doc_id):
        if doc_id not in self.docs:
            self.docs[doc_id] = FakeDoc(doc_id, {}, exists=False)
        return self.docs[doc_id]

    def collection(self, name):
        return self

    def limit(self, value):
        self.limit_value = value
        return self

    def stream(self):
        docs = list(self.docs.values())
        if self.limit_value is not None:
            docs = docs[: self.limit_value]
        return docs


class FakeUserDoc(FakeDoc):
    def __init__(self, doc_id, data, favorites):
        super().__init__(doc_id, data)
        self.favorites = FakeCollection(favorites)

    def collection(self, name):
        assert name == "Favorite_Courses"
        return self.favorites


class FakeDb:
    def __init__(self):
        self.favorite_doc = FakeDoc("course-1", {"course_id": "course-1"})
        self.user_doc = FakeUserDoc(
            "user-1",
            {
                "fullName": "Ada",
                "avatarType": "preset",
                "avatarValue": "girl1",
                "Recent_Course": {
                    "course_id": "course-1",
                    "source_doc_id": "course-1",
                    "course_title": "Old title",
                },
            },
            {"course-1": self.favorite_doc},
        )
        self.course_doc = FakeDoc(
            "course-1",
            {
                "course_title": "Algebra",
                "course_instructor": "Prof",
                "course_description": "Numbers",
                "course_details": ["intro"],
                "category": "science",
                "starter_questions": [{"q": "1+1?"}],
            },
        )

    def collection(self, name):
        if name == "users":
            return FakeCollection({"user-1": self.user_doc})
        if name == "courses":
            return FakeCollection({"course-1": self.course_doc})
        raise AssertionError(name)


@pytest.fixture
def fake_db(monkeypatch):
    db = FakeDb()
    monkeypatch.setattr(home_routes, "get_db", lambda: db)
    monkeypatch.setattr(
        home_routes,
        "_require_user",
        lambda user_id, authorization: {"uid": "user-1"}
        if authorization == "Bearer ok" and user_id == "user-1"
        else (_ for _ in ()).throw(
            HTTPException(status_code=status.HTTP_403_FORBIDDEN)
        ),
    )
    return db


@pytest.mark.asyncio
async def test_home_snapshot_returns_user_recent_explore_and_favorites(fake_db):
    result = await home_routes.get_home_snapshot(
        "user-1",
        authorization="Bearer ok",
    )

    assert result["user"]["fullName"] == "Ada"
    assert result["recentCourse"]["course_details"] == ["intro"]
    assert result["recentCourse"]["category"] == "science"
    assert result["exploreCourses"][0]["docId"] == "course-1"
    assert result["favoriteCourseKeys"] == ["course-1"]


@pytest.mark.asyncio
async def test_home_snapshot_rejects_uid_mismatch(fake_db):
    with pytest.raises(HTTPException) as exc:
        await home_routes.get_home_snapshot("other", authorization="Bearer ok")

    assert exc.value.status_code == status.HTTP_403_FORBIDDEN


@pytest.mark.asyncio
async def test_add_favorite_writes_expected_fields(fake_db):
    request = home_routes.FavoriteCourseRequest(
        courseId="course-2",
        sourceDocId="course-2",
        courseTitle="Geometry",
        courseInstructor="Teacher",
        courseDescription="Shapes",
        courseDetails=["lines"],
        starterQuestions=[],
        category="science",
        extractedAt="today",
    )

    await home_routes.add_favorite(
        "user-1",
        "course-2",
        request,
        authorization="Bearer ok",
    )

    favorite = fake_db.user_doc.favorites.document("course-2")
    payload, merge = favorite.writes[-1]
    assert merge is True
    assert payload["course_id"] == "course-2"
    assert payload["course_title"] == "Geometry"
    assert payload["category"] == "science"
    assert "saved_at" in payload


@pytest.mark.asyncio
async def test_delete_favorite_targets_expected_document(fake_db):
    await home_routes.delete_favorite(
        "user-1",
        "course-1",
        authorization="Bearer ok",
    )

    assert fake_db.favorite_doc.deleted is True


@pytest.mark.asyncio
async def test_missing_recent_course_returns_none(fake_db):
    fake_db.user_doc._data.pop("Recent_Course")

    result = await home_routes.get_home_snapshot(
        "user-1",
        authorization="Bearer ok",
    )

    assert result["recentCourse"] is None
