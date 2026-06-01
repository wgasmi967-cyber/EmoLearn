from typing import Any

from fastapi import APIRouter, Depends, status
from pydantic import BaseModel, Field

from app.services.auth_service import AuthService, get_auth_service


router = APIRouter(prefix="/auth", tags=["Auth"])


class RegisterRequest(BaseModel):
    email: str = Field(min_length=1)
    password: str = Field(min_length=6)
    full_name: str = Field(alias="fullName", min_length=1)
    age: int = Field(ge=1, le=120)

    class Config:
        populate_by_name = True


class LoginRequest(BaseModel):
    email: str = Field(min_length=1)
    password: str = Field(min_length=6)

    class Config:
        populate_by_name = True


class GoogleSignInRequest(BaseModel):
    id_token: str = Field(alias="idToken", min_length=1)

    class Config:
        populate_by_name = True


class PasswordResetRequest(BaseModel):
    email: str = Field(min_length=1)

    class Config:
        populate_by_name = True


@router.post("/register", status_code=status.HTTP_200_OK)
async def register(
    request: RegisterRequest,
    service: AuthService = Depends(get_auth_service),
) -> dict[str, Any]:
    return await service.register(
        email=request.email,
        password=request.password,
        full_name=request.full_name,
        age=request.age,
    )


@router.post("/login", status_code=status.HTTP_200_OK)
async def login(
    request: LoginRequest,
    service: AuthService = Depends(get_auth_service),
) -> dict[str, Any]:
    return await service.login(email=request.email, password=request.password)


@router.post("/google", status_code=status.HTTP_200_OK)
async def google_sign_in(
    request: GoogleSignInRequest,
    service: AuthService = Depends(get_auth_service),
) -> dict[str, Any]:
    return await service.google_sign_in(google_id_token=request.id_token)


@router.post("/password-reset", status_code=status.HTTP_200_OK)
async def send_password_reset(
    request: PasswordResetRequest,
    service: AuthService = Depends(get_auth_service),
) -> dict[str, Any]:
    return await service.send_password_reset(email=request.email)
