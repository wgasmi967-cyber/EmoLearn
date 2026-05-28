import pytest

from app.services import learning_progress_service as module
from app.services.learning_progress_service import LearningProgressService


class FakeSnapshot:
    def __init__(self, data=None):
        self._data = data
        self.exists = data is not None

    def to_dict(self):
        return dict(self._data or {})


class FakeDocRef:
    def __init__(self, db, collection, doc_id):
        self.db = db
        self.collection = collection
        self.doc_id = doc_id

    def get(self, transaction=None):
        return FakeSnapshot(self.db.data.get(self.collection, {}).get(self.doc_id))

    def delete(self):
        self.db.data.get(self.collection, {}).pop(self.doc_id, None)


class FakeCollection:
    def __init__(self, db, name):
        self.db = db
        self.name = name

    def document(self, doc_id):
        return FakeDocRef(self.db, self.name, doc_id)


class FakeTransaction:
    def __init__(self, db):
        self.db = db

    def set(self, ref, payload, merge=False):
        bucket = self.db.data.setdefault(ref.collection, {})
        existing = bucket.get(ref.doc_id, {}) if merge else {}
        bucket[ref.doc_id] = self._merge(existing, payload)

    def _merge(self, existing, payload):
        merged = dict(existing)
        for key, value in payload.items():
            if value.__class__.__name__ == "Increment":
                merged[key] = int(merged.get(key, 0)) + 1
            elif isinstance(value, dict) and isinstance(merged.get(key), dict):
                merged[key] = self._merge(merged[key], value)
            else:
                merged[key] = value
        return merged


class FakeDb:
    def __init__(self):
        self.data = {}

    def collection(self, name):
        return FakeCollection(self, name)


class TestLearningProgressService(LearningProgressService):
    async def _run_transaction(self, callback):
        return callback(FakeTransaction(self._db))


class FakeGamification:
    def __init__(self):
        self.join_calls = 0
        self.complete_calls = 0

    async def on_course_joined(self, user_id, course_id, count_join=True):
        self.join_calls += 1
        return None

    async def on_course_completed(self, user_id, course_id, count_completion=True):
        self.complete_calls += 1
        return None


@pytest.fixture
def fake_gamification(monkeypatch):
    service = FakeGamification()

    async def get_service():
        return service

    monkeypatch.setattr(module, "get_gamification_service", get_service)
    return service


@pytest.mark.asyncio
async def test_start_course_counts_enrollment_once(fake_gamification):
    db = FakeDb()
    service = TestLearningProgressService(db=db)

    await service.start_course(user_id="user_1", course_id="course_1", module="quiz")
    await service.start_course(user_id="user_1", course_id="course_1", module="summary")

    record = db.data["my_learning"]["user_1_course_1"]
    player = db.data["player_states"]["user_1"]
    assert record["enrollment_counted"] is True
    assert record["progress"]["quiz"]["started"] is True
    assert record["progress"]["summary"]["started"] is True
    assert player["joined_courses_count"] == 1
    assert fake_gamification.join_calls == 1


@pytest.mark.asyncio
async def test_tenth_quiz_answer_completes_course_once(fake_gamification):
    db = FakeDb()
    service = TestLearningProgressService(db=db)

    for _ in range(11):
        await service.record_quiz_answer(
            user_id="user_1",
            course_id="course_1",
            is_correct=True,
        )

    record = db.data["my_learning"]["user_1_course_1"]
    player = db.data["player_states"]["user_1"]
    assert record["status"] == "completed"
    assert record["overall_progress_percent"] == 100
    assert record["completion_counted"] is True
    assert record["progress"]["quiz"]["total_questions_answered"] == 11
    assert player["joined_courses_count"] == 1
    assert player["completed_courses_count"] == 1
    assert fake_gamification.complete_calls == 1
