from types import SimpleNamespace

import pytest
from fastapi import HTTPException
from starlette import status

from app.api import profile_routes


class FakeDoc:
    exists = True

    def __init__(self, data):
        self._data = data

    def to_dict(self):
        return self._data


class FakeDocRef:
    def __init__(self, data=None):
        self.data = data or {}
        self.writes = []

    def get(self):
        return FakeDoc(self.data)

    def set(self, payload, merge=False):
        self.writes.append((payload, merge))


class FakeCollection:
    def __init__(self, doc_ref):
        self.doc_ref = doc_ref

    def document(self, user_id):
        return self.doc_ref


class FakeDb:
    def __init__(self, user_doc_ref, player_doc_ref):
        self.user_doc_ref = user_doc_ref
        self.player_doc_ref = player_doc_ref

    def collection(self, name):
        if name == "users":
            return FakeCollection(self.user_doc_ref)
        if name == "player_states":
            return FakeCollection(self.player_doc_ref)
        raise AssertionError(name)


@pytest.fixture
def firebase_mocks(monkeypatch):
    user_doc_ref = FakeDocRef(
        {
            "fullName": "Ada Lovelace",
            "name": "Ada",
            "age": 29,
            "avatarType": "preset",
            "avatarValue": "girl1",
        }
    )
    player_doc_ref = FakeDocRef(
        {
            "owned_avatar_preset_ids": ["boy1", "boy2", "girl1", "girl2"],
        }
    )
    monkeypatch.setattr(profile_routes, "ensure_firebase_app", lambda: None)
    monkeypatch.setattr(
        profile_routes,
        "get_db",
        lambda: FakeDb(user_doc_ref, player_doc_ref),
    )
    monkeypatch.setattr(
        profile_routes.auth,
        "verify_id_token",
        lambda token: {"uid": "user-1"},
    )
    monkeypatch.setattr(
        profile_routes.auth,
        "get_user",
        lambda uid: SimpleNamespace(email="ada@example.com"),
    )
    monkeypatch.setattr(profile_routes.auth, "update_user", lambda uid, password: None)
    return SimpleNamespace(user_doc_ref=user_doc_ref, player_doc_ref=player_doc_ref)


@pytest.mark.asyncio
async def test_get_profile_returns_firebase_user_and_firestore_data(firebase_mocks):
    result = await profile_routes.get_profile(
        "user-1",
        authorization="Bearer valid-token",
    )

    assert result["userId"] == "user-1"
    assert result["email"] == "ada@example.com"
    assert result["fullName"] == "Ada Lovelace"
    assert result["avatarValue"] == "girl1"


@pytest.mark.asyncio
async def test_update_profile_writes_expected_fields(firebase_mocks):
    await profile_routes.update_profile(
        "user-1",
        profile_routes.ProfileUpdateRequest(fullName="Grace Hopper", age=31),
        authorization="Bearer valid-token",
    )

    payload, merge = firebase_mocks.user_doc_ref.writes[-1]
    assert merge is True
    assert payload["fullName"] == "Grace Hopper"
    assert payload["name"] == "Grace Hopper"
    assert payload["age"] == 31
    assert "updatedAt" in payload


@pytest.mark.asyncio
async def test_update_avatar_writes_preset_and_custom(firebase_mocks):
    await profile_routes.update_avatar(
        "user-1",
        profile_routes.AvatarUpdateRequest(
            avatarType="preset",
            avatarValue="boy1",
        ),
        authorization="Bearer valid-token",
    )
    await profile_routes.update_avatar(
        "user-1",
        profile_routes.AvatarUpdateRequest(
            avatarType="custom",
            avatarValue="data:image/jpeg;base64,abc",
        ),
        authorization="Bearer valid-token",
    )

    preset_payload, _ = firebase_mocks.user_doc_ref.writes[-2]
    custom_payload, _ = firebase_mocks.user_doc_ref.writes[-1]
    assert preset_payload["avatarType"] == "preset"
    assert preset_payload["avatarValue"] == "boy1"
    assert custom_payload["avatarType"] == "custom"
    assert custom_payload["avatarValue"].startswith("data:image")


@pytest.mark.asyncio
async def test_missing_token_returns_401(firebase_mocks):
    with pytest.raises(HTTPException) as exc:
        await profile_routes.get_profile("user-1", authorization=None)

    assert exc.value.status_code == status.HTTP_401_UNAUTHORIZED


@pytest.mark.asyncio
async def test_uid_mismatch_returns_403(firebase_mocks):
    with pytest.raises(HTTPException) as exc:
        await profile_routes.get_profile("other-user", authorization="Bearer valid-token")

    assert exc.value.status_code == status.HTTP_403_FORBIDDEN


@pytest.mark.asyncio
async def test_wrong_current_password_returns_friendly_error(firebase_mocks, monkeypatch):
    async def reject_password(email, password):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Incorrect current password.",
        )

    monkeypatch.setattr(profile_routes, "_verify_current_password", reject_password)

    with pytest.raises(HTTPException) as exc:
        await profile_routes.change_password(
            "user-1",
            profile_routes.PasswordChangeRequest(
                currentPassword="oldpass",
                newPassword="newpass",
            ),
            authorization="Bearer valid-token",
        )

    assert exc.value.status_code == status.HTTP_400_BAD_REQUEST
    assert exc.value.detail == "Incorrect current password."
