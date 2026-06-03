from typing import Any

import httpx
from fastapi import HTTPException, status
from firebase_admin import auth, firestore

from app.services.firebase_client import ensure_firebase_app, get_db
from app.utils.config import settings

_FIREBASE_SIGN_IN_URL = (
    "https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword"
)
_FIREBASE_OOB_URL = "https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode"
_GOOGLE_TOKENINFO_URL = "https://oauth2.googleapis.com/tokeninfo"
_NETWORK_ERROR_MESSAGE = "Network error. Check your connection."
_GOOGLE_REGISTER_FIRST_MESSAGE = (
    "No account found for this Google email. Please register first."
)


class AuthService:
    async def register(
        self,
        *,
        email: str,
        password: str,
        full_name: str,
        age: int,
    ) -> dict[str, str]:
        ensure_firebase_app()

        try:
            user_record = auth.create_user(
                email=email,
                password=password,
                display_name=full_name,
            )
        except auth.EmailAlreadyExistsError:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="An account already exists with this email.",
            )
        except ValueError as exc:
            raise self._register_value_error(exc)

        get_db().collection("users").document(user_record.uid).set(
            {
                "fullName": full_name,
                "age": age,
                "email": email,
                "uid": user_record.uid,
                "provider": "email",
                "themeName": "purpleWhite",
                "fcmTokens": [],
                "createdAt": firestore.SERVER_TIMESTAMP,
                "onboarding_completed": False,
            }
        )
        return {"uid": user_record.uid}

    async def login(self, *, email: str, password: str) -> dict[str, str]:
        ensure_firebase_app()
        payload = await self._verify_email_password(email=email, password=password)
        uid = str(payload.get("localId", "")).strip()
        if not uid:
            raise HTTPException(
                status_code=status.HTTP_502_BAD_GATEWAY,
                detail="Authentication provider returned an invalid response.",
            )

        custom_token = self._decode_custom_token(auth.create_custom_token(uid))
        return {"uid": uid, "customToken": custom_token}

    async def google_sign_in(self, *, google_id_token: str) -> dict[str, str]:
        token_info = await self._fetch_google_tokeninfo(google_id_token)
        email = str(token_info.get("email", "")).strip()
        if not email:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Google sign-in failed. Please try again.",
            )

        ensure_firebase_app()
        try:
            user_record = auth.get_user_by_email(email)
        except auth.UserNotFoundError:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=_GOOGLE_REGISTER_FIRST_MESSAGE,
            )

        user_doc = get_db().collection("users").document(user_record.uid).get()
        if not user_doc.exists:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=_GOOGLE_REGISTER_FIRST_MESSAGE,
            )

        custom_token = self._decode_custom_token(auth.create_custom_token(user_record.uid))
        return {"uid": user_record.uid, "customToken": custom_token}

    async def send_password_reset(self, *, email: str) -> dict[str, str]:
        response = await self._identity_toolkit_request(
            _FIREBASE_OOB_URL,
            {
                "requestType": "PASSWORD_RESET",
                "email": email,
            },
        )
        if response.status_code == status.HTTP_200_OK:
            return {"status": "ok"}

        error_message = self._extract_error_message(response)
        if error_message == "INVALID_EMAIL":
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="That email address is not valid.",
            )
        if error_message == "EMAIL_NOT_FOUND":
            return {"status": "ok"}
        if error_message == "TOO_MANY_ATTEMPTS_TRY_LATER":
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail="Too many attempts. Please wait and try again.",
            )

        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Something went wrong. Please try again.",
        )

    async def _verify_email_password(
        self,
        *,
        email: str,
        password: str,
    ) -> dict[str, Any]:
        response = await self._identity_toolkit_request(
            _FIREBASE_SIGN_IN_URL,
            {
                "email": email,
                "password": password,
                "returnSecureToken": True,
            },
        )
        if response.status_code == status.HTTP_200_OK:
            payload = response.json()
            if isinstance(payload, dict):
                return payload
            raise HTTPException(
                status_code=status.HTTP_502_BAD_GATEWAY,
                detail="Authentication provider returned an invalid response.",
            )

        error_message = self._extract_error_message(response)
        if error_message in {
            "INVALID_PASSWORD",
            "EMAIL_NOT_FOUND",
            "INVALID_LOGIN_CREDENTIALS",
        }:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Incorrect email or password.",
            )
        if error_message == "USER_DISABLED":
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="This account has been disabled.",
            )
        if error_message == "TOO_MANY_ATTEMPTS_TRY_LATER":
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail="Too many attempts. Please wait and try again.",
            )

        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Something went wrong. Please try again.",
        )

    async def _fetch_google_tokeninfo(self, google_id_token: str) -> dict[str, Any]:
        try:
            async with httpx.AsyncClient(timeout=12.0) as client:
                response = await client.get(
                    _GOOGLE_TOKENINFO_URL,
                    params={"id_token": google_id_token},
                )
        except httpx.RequestError:
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail=_NETWORK_ERROR_MESSAGE,
            )

        if response.status_code == status.HTTP_200_OK:
            payload = response.json()
            if isinstance(payload, dict):
                return payload

        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Google sign-in failed. Please try again.",
        )

    async def _identity_toolkit_request(
        self,
        url: str,
        payload: dict[str, Any],
    ) -> httpx.Response:
        api_key = settings.FIREBASE_WEB_API_KEY.strip()
        if not api_key:
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail="Password verification is not configured.",
            )

        try:
            async with httpx.AsyncClient(timeout=12.0) as client:
                return await client.post(
                    f"{url}?key={api_key}",
                    json=payload,
                )
        except httpx.RequestError:
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail=_NETWORK_ERROR_MESSAGE,
            )

    def _extract_error_message(self, response: httpx.Response) -> str:
        try:
            payload = response.json()
        except Exception:
            return ""

        if not isinstance(payload, dict):
            return ""

        error_payload = payload.get("error")
        if not isinstance(error_payload, dict):
            return ""

        message = error_payload.get("message")
        return message if isinstance(message, str) else ""

    def _register_value_error(self, exc: ValueError) -> HTTPException:
        message = str(exc).lower()
        if "password" in message:
            return HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Password is too weak. Use at least 6 characters.",
            )
        if "email" in message:
            return HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Please enter a valid email address.",
            )
        return HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Something went wrong. Please try again.",
        )

    def _decode_custom_token(self, token: bytes | str) -> str:
        if isinstance(token, bytes):
            return token.decode("utf-8")
        return token


async def get_auth_service() -> AuthService:
    return AuthService()
