from typing import Any, Literal

import httpx
from fastapi import APIRouter, Header, HTTPException, status
from firebase_admin import auth, firestore
from pydantic import BaseModel, Field

from app.services.firebase_client import ensure_firebase_app, get_db
from app.utils.config import settings


router = APIRouter(prefix="/profile", tags=["Profile"])

_FIREBASE_SIGN_IN_URL = (
    "https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword"
)
_AVATAR_PRESETS = {
    "boy1",
    "boy2",
    "boy3",
    "boy4",
    "boy5",
    "girl1",
    "girl2",
    "girl3",
    "girl4",
    "girl5",
}


class ProfileUpdateRequest(BaseModel):
    full_name: str = Field(alias="fullName", min_length=1)
    age: int | None = Field(default=None, ge=1, le=120)

    class Config:
        populate_by_name = True


class AvatarUpdateRequest(BaseModel):
    avatar_type: Literal["preset", "custom"] = Field(alias="avatarType")
    avatar_value: str = Field(alias="avatarValue", min_length=1)

    class Config:
        populate_by_name = True


class PasswordChangeRequest(BaseModel):
    current_password: str = Field(alias="currentPassword", min_length=6)
    new_password: str = Field(alias="newPassword", min_length=6)

    class Config:
        populate_by_name = True


def _require_user(user_id: str, authorization: str | None) -> dict[str, Any]:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Missing authorization token.",
        )

    ensure_firebase_app()
    token = authorization.removeprefix("Bearer ").strip()
    if not token:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Missing authorization token.",
        )

    try:
        decoded = auth.verify_id_token(token)
    except Exception:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid authorization token.",
        )

    if decoded.get("uid") != user_id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Token does not match requested user.",
        )

    return decoded


def _profile_response(
    user_id: str,
    user_record: auth.UserRecord,
    data: dict[str, Any],
) -> dict[str, Any]:
    return {
        "userId": user_id,
        "email": user_record.email,
        "fullName": data.get("fullName"),
        "name": data.get("name"),
        "surname": data.get("surname"),
        "age": data.get("age"),
        "avatarType": data.get("avatarType"),
        "avatarValue": data.get("avatarValue"),
    }


async def _backfill_owned_preset_avatar(user_id: str, data: dict[str, Any]) -> None:
    if data.get("avatarType") != "preset":
        return

    avatar_value = str(data.get("avatarValue") or "").strip()
    if not avatar_value or avatar_value not in _AVATAR_PRESETS:
        return

    player_ref = get_db().collection("player_states").document(user_id)
    player_doc = player_ref.get()
    player_data = player_doc.to_dict() if player_doc.exists else {}
    owned = list(
        player_data.get("owned_avatar_preset_ids")
        or ["boy1", "boy2", "girl1", "girl2"]
    )
    if avatar_value in owned:
        return

    owned.append(avatar_value)
    player_ref.set(
        {
            "owned_avatar_preset_ids": owned,
            "updatedAt": firestore.SERVER_TIMESTAMP,
        },
        merge=True,
    )


async def _verify_current_password(email: str, password: str) -> None:
    api_key = settings.FIREBASE_WEB_API_KEY.strip()
    if not api_key:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Password verification is not configured.",
        )

    payload = {
        "email": email,
        "password": password,
        "returnSecureToken": True,
    }
    try:
        async with httpx.AsyncClient(timeout=12.0) as client:
            response = await client.post(
                f"{_FIREBASE_SIGN_IN_URL}?key={api_key}",
                json=payload,
            )
    except httpx.RequestError:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Network error. Check your connection.",
        )

    if response.status_code == 200:
        return

    try:
        error_message = response.json()["error"]["message"]
    except Exception:
        error_message = ""

    if error_message in {
        "INVALID_PASSWORD",
        "INVALID_LOGIN_CREDENTIALS",
        "EMAIL_NOT_FOUND",
    }:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Incorrect current password.",
        )
    if error_message == "TOO_MANY_ATTEMPTS_TRY_LATER":
        raise HTTPException(
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            detail="Too many attempts. Please wait and try again.",
        )
    if error_message == "USER_DISABLED":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="This account has been disabled.",
        )

    raise HTTPException(
        status_code=status.HTTP_400_BAD_REQUEST,
        detail="Something went wrong. Please try again.",
    )


@router.get("/{user_id}", status_code=status.HTTP_200_OK)
async def get_profile(
    user_id: str,
    authorization: str | None = Header(default=None),
) -> dict[str, Any]:
    _require_user(user_id, authorization)
    ensure_firebase_app()
    user_record = auth.get_user(user_id)
    doc = get_db().collection("users").document(user_id).get()
    data = doc.to_dict() if doc.exists else {}
    await _backfill_owned_preset_avatar(user_id, data or {})
    return _profile_response(user_id, user_record, data or {})


@router.patch("/{user_id}", status_code=status.HTTP_200_OK)
async def update_profile(
    user_id: str,
    request: ProfileUpdateRequest,
    authorization: str | None = Header(default=None),
) -> dict[str, Any]:
    _require_user(user_id, authorization)
    full_name = request.full_name.strip()
    if not full_name:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Full name is required.",
        )

    get_db().collection("users").document(user_id).set(
        {
            "fullName": full_name,
            "name": full_name,
            "age": request.age,
            "updatedAt": firestore.SERVER_TIMESTAMP,
        },
        merge=True,
    )
    return {"status": "ok"}


@router.patch("/{user_id}/avatar", status_code=status.HTTP_200_OK)
async def update_avatar(
    user_id: str,
    request: AvatarUpdateRequest,
    authorization: str | None = Header(default=None),
) -> dict[str, Any]:
    _require_user(user_id, authorization)
    avatar_value = request.avatar_value.strip()
    if request.avatar_type == "preset" and avatar_value not in _AVATAR_PRESETS:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Invalid avatar preset.",
        )
    if request.avatar_type == "preset":
        player_doc = get_db().collection("player_states").document(user_id).get()
        player_data = player_doc.to_dict() if player_doc.exists else {}
        owned = set(
            player_data.get("owned_avatar_preset_ids")
            or ["boy1", "boy2", "girl1", "girl2"]
        )
        if avatar_value not in owned:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Avatar preset is locked. Purchase it in the store first.",
            )
    if request.avatar_type == "custom" and not (
        avatar_value.startswith("data:image") or avatar_value.startswith("http")
    ):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Invalid custom avatar.",
        )

    get_db().collection("users").document(user_id).set(
        {
            "avatarType": request.avatar_type,
            "avatarValue": avatar_value,
            "updatedAt": firestore.SERVER_TIMESTAMP,
        },
        merge=True,
    )
    return {"status": "ok"}


@router.post("/{user_id}/password", status_code=status.HTTP_200_OK)
async def change_password(
    user_id: str,
    request: PasswordChangeRequest,
    authorization: str | None = Header(default=None),
) -> dict[str, Any]:
    _require_user(user_id, authorization)
    current_password = request.current_password.strip()
    new_password = request.new_password.strip()

    if current_password == new_password:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="New password must be different from the current one.",
        )

    ensure_firebase_app()
    user_record = auth.get_user(user_id)
    if not user_record.email:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="No email/password account is signed in.",
        )

    await _verify_current_password(user_record.email, current_password)

    try:
        auth.update_user(user_id, password=new_password)
    except ValueError:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="New password is too weak. Use at least 6 characters.",
        )
    except Exception:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Something went wrong. Please try again.",
        )

    return {"status": "ok"}
