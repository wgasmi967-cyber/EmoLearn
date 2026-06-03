from types import SimpleNamespace

import pytest
from fastapi import HTTPException
from starlette import status

from app.api import auth_routes
from app.services import auth_service


class FakeDocSnapshot:
    def __init__(self, data=None, exists=True):
        self._data = data or {}
        self.exists = exists

    def to_dict(self):
        return self._data


class FakeDocRef:
    def __init__(self, data=None, exists=False):
        self.data = data or {}
        self.exists = exists
        self.writes = []

    def get(self):
        return FakeDocSnapshot(self.data, self.exists)

    def set(self, payload, merge=False):
        self.writes.append((payload, merge))
        self.data = payload
        self.exists = True


class FakeCollection:
    def __init__(self, docs):
        self.docs = docs

    def document(self, user_id):
        return self.docs.setdefault(user_id, FakeDocRef())


class FakeDb:
    def __init__(self):
        self.docs = {}

    def collection(self, name):
        assert name == "users"
        return FakeCollection(self.docs)


@pytest.fixture
def service_env(monkeypatch):
    fake_db = FakeDb()
    monkeypatch.setattr(auth_service, "ensure_firebase_app", lambda: None)
    monkeypatch.setattr(auth_service, "get_db", lambda: fake_db)
    return auth_service.AuthService(), fake_db


@pytest.mark.asyncio
async def test_register_writes_expected_user_fields(service_env, monkeypatch):
    service, fake_db = service_env
    monkeypatch.setattr(
        auth_service.auth,
        "create_user",
        lambda **kwargs: SimpleNamespace(uid="user-123"),
    )

    result = await auth_routes.register(
        auth_routes.RegisterRequest(
            email="ada@example.com",
            password="secret123",
            fullName="Ada Lovelace",
            age=29,
        ),
        service=service,
    )

    payload, merge = fake_db.docs["user-123"].writes[-1]
    assert merge is False
    assert result == {"uid": "user-123"}
    assert payload["fullName"] == "Ada Lovelace"
    assert payload["age"] == 29
    assert payload["email"] == "ada@example.com"
    assert payload["uid"] == "user-123"
    assert payload["provider"] == "email"
    assert payload["themeName"] == "purpleWhite"
    assert payload["fcmTokens"] == []
    assert payload["onboarding_completed"] is False
    assert "createdAt" in payload


@pytest.mark.asyncio
async def test_register_existing_email_returns_conflict(service_env, monkeypatch):
    service, _ = service_env

    class FakeEmailAlreadyExistsError(Exception):
        pass

    monkeypatch.setattr(
        auth_service.auth,
        "EmailAlreadyExistsError",
        FakeEmailAlreadyExistsError,
    )

    def raise_existing(**kwargs):
        raise FakeEmailAlreadyExistsError()

    monkeypatch.setattr(auth_service.auth, "create_user", raise_existing)

    with pytest.raises(HTTPException) as exc:
        await auth_routes.register(
            auth_routes.RegisterRequest(
                email="ada@example.com",
                password="secret123",
                fullName="Ada Lovelace",
                age=29,
            ),
            service=service,
        )

    assert exc.value.status_code == status.HTTP_409_CONFLICT
    assert exc.value.detail == "An account already exists with this email."


@pytest.mark.asyncio
async def test_login_returns_custom_token(service_env, monkeypatch):
    service, _ = service_env

    async def fake_verify(**kwargs):
        return {"localId": "user-1"}

    monkeypatch.setattr(service, "_verify_email_password", fake_verify)
    monkeypatch.setattr(
        auth_service.auth,
        "create_custom_token",
        lambda uid: b"custom-token",
    )

    result = await auth_routes.login(
        auth_routes.LoginRequest(email="ada@example.com", password="secret123"),
        service=service,
    )

    assert result == {"uid": "user-1", "customToken": "custom-token"}


@pytest.mark.asyncio
async def test_login_wrong_password_returns_401_friendly(service_env, monkeypatch):
    service, _ = service_env

    async def fake_verify(**kwargs):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Incorrect email or password.",
        )

    monkeypatch.setattr(service, "_verify_email_password", fake_verify)

    with pytest.raises(HTTPException) as exc:
        await auth_routes.login(
            auth_routes.LoginRequest(email="ada@example.com", password="wrong123"),
            service=service,
        )

    assert exc.value.status_code == status.HTTP_401_UNAUTHORIZED
    assert exc.value.detail == "Incorrect email or password."


@pytest.mark.asyncio
async def test_google_no_account_returns_404_register_first(service_env, monkeypatch):
    service, _ = service_env

    class FakeUserNotFoundError(Exception):
        pass

    async def fake_tokeninfo(token):
        return {"email": "ada@example.com"}

    def raise_not_found(email):
        raise FakeUserNotFoundError()

    monkeypatch.setattr(auth_service.auth, "UserNotFoundError", FakeUserNotFoundError)
    monkeypatch.setattr(service, "_fetch_google_tokeninfo", fake_tokeninfo)
    monkeypatch.setattr(auth_service.auth, "get_user_by_email", raise_not_found)

    with pytest.raises(HTTPException) as exc:
        await auth_routes.google_sign_in(
            auth_routes.GoogleSignInRequest(idToken="google-id-token"),
            service=service,
        )

    assert exc.value.status_code == status.HTTP_404_NOT_FOUND
    assert "register first" in exc.value.detail.lower()


@pytest.mark.asyncio
async def test_google_existing_user_returns_custom_token(service_env, monkeypatch):
    service, fake_db = service_env
    fake_db.docs["user-1"] = FakeDocRef({"uid": "user-1"}, exists=True)

    async def fake_tokeninfo(token):
        return {"email": "ada@example.com"}

    monkeypatch.setattr(service, "_fetch_google_tokeninfo", fake_tokeninfo)
    monkeypatch.setattr(
        auth_service.auth,
        "get_user_by_email",
        lambda email: SimpleNamespace(uid="user-1"),
    )
    monkeypatch.setattr(
        auth_service.auth,
        "create_custom_token",
        lambda uid: b"google-custom-token",
    )

    result = await auth_routes.google_sign_in(
        auth_routes.GoogleSignInRequest(idToken="google-id-token"),
        service=service,
    )

    assert result == {"uid": "user-1", "customToken": "google-custom-token"}


@pytest.mark.asyncio
async def test_password_reset_returns_ok(service_env, monkeypatch):
    service, _ = service_env

    class FakeResponse:
        status_code = status.HTTP_200_OK

        def json(self):
            return {"email": "ada@example.com"}

    async def fake_request(url, payload):
        return FakeResponse()

    monkeypatch.setattr(service, "_identity_toolkit_request", fake_request)

    result = await auth_routes.send_password_reset(
        auth_routes.PasswordResetRequest(email="ada@example.com"),
        service=service,
    )

    assert result == {"status": "ok"}
