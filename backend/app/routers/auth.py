"""Router autentikasi: Email/Password, Google OAuth 2.0, Apple Sign-In, Refresh, dan Reset Sandi."""

import re
import secrets
from datetime import datetime, timedelta, timezone
from typing import Any, Dict

from fastapi import APIRouter, HTTPException, status

from ..auth_utils import (
    create_access_token,
    create_refresh_token,
    decode_token,
    hash_password,
    verify_apple_identity_token,
    verify_google_id_token,
    verify_password,
)
from ..database import (
    create_password_reset,
    create_user,
    get_user_by_email,
    get_user_by_id,
    get_user_stats,
    update_user_profile,
)
from ..schemas import (
    AppleAuthRequest,
    ForgotPasswordRequest,
    GoogleAuthRequest,
    LoginRequest,
    RefreshTokenRequest,
    RegisterRequest,
    TokenResponse,
    UserProfileResponse,
)

router = APIRouter(prefix="/api/v1/auth", tags=["Authentication"])

EMAIL_REGEX = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")


def build_user_profile_response(user: Dict[str, Any]) -> UserProfileResponse:
    stats = get_user_stats(user["id"])
    return UserProfileResponse(
        id=user["id"],
        name=user["name"],
        email=user["email"],
        nip=user.get("nip", ""),
        phone=user.get("phone", ""),
        role=user.get("role", "Petugas Lapangan"),
        location=user.get("location", ""),
        avatar_url=user.get("avatar_url", ""),
        auth_provider=user.get("auth_provider", "email"),
        is_verified=bool(user.get("is_verified", 1)),
        created_at=user["created_at"],
        total_inspections=stats["total_inspections"],
        compliant_count=stats["compliant_count"],
        violation_count=stats["violation_count"],
    )


def _issue_tokens(user: Dict[str, Any]) -> TokenResponse:
    access_token = create_access_token(user["id"], user["email"])
    refresh_token = create_refresh_token(user["id"], user["email"])
    return TokenResponse(
        access_token=access_token,
        refresh_token=refresh_token,
        token_type="bearer",
        user=build_user_profile_response(user),
    )


@router.post("/register", response_model=TokenResponse, status_code=status.HTTP_201_CREATED)
def register(payload: RegisterRequest) -> TokenResponse:
    """Daftar akun petugas baru dengan email dan kata sandi."""
    email = payload.email.strip().lower()
    if not EMAIL_REGEX.match(email):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Format alamat email tidak valid.",
        )

    if get_user_by_email(email):
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Alamat email sudah terdaftar. Silakan masuk menggunakan akun tersebut.",
        )

    user = create_user(
        name=payload.name,
        email=email,
        password_hash=hash_password(payload.password),
        nip=payload.nip,
        phone=payload.phone,
        location=payload.location,
        auth_provider="email",
        is_verified=1,
    )
    return _issue_tokens(user)


@router.post("/login", response_model=TokenResponse)
def login(payload: LoginRequest) -> TokenResponse:
    """Masuk menggunakan email dan kata sandi."""
    email = payload.email.strip().lower()
    user = get_user_by_email(email)
    if not user:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Email atau kata sandi salah.",
        )

    if not user.get("password_hash"):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Akun ini terdaftar menggunakan Google/Apple. Silakan masuk dengan tombol tersebut.",
        )

    if not verify_password(payload.password, user.get("password_hash")):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Email atau kata sandi salah.",
        )

    return _issue_tokens(user)


@router.post("/refresh", response_model=TokenResponse)
def refresh_session(payload: RefreshTokenRequest) -> TokenResponse:
    """Perbarui access token menggunakan refresh token yang valid."""
    claims = decode_token(payload.refresh_token, expected_type="refresh")
    user = get_user_by_id(str(claims.get("sub", "")))
    if not user:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Akun tidak ditemukan.",
        )
    return _issue_tokens(user)


@router.post("/google", response_model=TokenResponse)
def login_with_google(payload: GoogleAuthRequest) -> TokenResponse:
    """Masuk atau daftar otomatis menggunakan Google ID Token asli."""
    id_info = verify_google_id_token(payload.id_token)
    email = str(id_info["email"]).strip().lower()
    name = str(id_info.get("name") or email.split("@")[0]).strip()
    picture = str(id_info.get("picture") or "").strip()
    sub = str(id_info.get("sub") or "").strip()

    user = get_user_by_email(email)
    if user:
        updates: Dict[str, Any] = {"is_verified": 1}
        if picture and not user.get("avatar_url"):
            updates["avatar_url"] = picture
        if not user.get("provider_sub") and sub:
            updates["provider_sub"] = sub
        if user.get("auth_provider") == "email":
            updates["auth_provider"] = "google"
        user = update_user_profile(user["id"], **updates) or user
    else:
        user = create_user(
            name=name,
            email=email,
            password_hash=None,
            avatar_url=picture,
            auth_provider="google",
            provider_sub=sub,
            is_verified=1,
        )

    return _issue_tokens(user)


@router.post("/apple", response_model=TokenResponse)
def login_with_apple(payload: AppleAuthRequest) -> TokenResponse:
    """Masuk atau daftar otomatis menggunakan Apple Identity Token (khusus iOS)."""
    claims = verify_apple_identity_token(payload.identity_token)
    sub = str(claims.get("sub") or "").strip()
    email = str(claims.get("email") or payload.email or "").strip().lower()
    if not email:
        email = f"{sub}@privaterelay.appleid.local"

    name = (payload.full_name or "").strip() or email.split("@")[0]

    user = get_user_by_email(email)
    if user:
        updates: Dict[str, Any] = {"is_verified": 1}
        if not user.get("provider_sub") and sub:
            updates["provider_sub"] = sub
        user = update_user_profile(user["id"], **updates) or user
    else:
        user = create_user(
            name=name,
            email=email,
            password_hash=None,
            auth_provider="apple",
            provider_sub=sub,
            is_verified=1,
        )

    return _issue_tokens(user)


@router.post("/forgot-password")
def forgot_password(payload: ForgotPasswordRequest) -> Dict[str, str]:
    """Catat permintaan reset kata sandi untuk email pengguna."""
    email = payload.email.strip().lower()
    if not EMAIL_REGEX.match(email):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Format alamat email tidak valid.",
        )

    user = get_user_by_email(email)
    if user:
        reset_code = secrets.token_urlsafe(16)
        expires_at = (datetime.now(timezone.utc) + timedelta(hours=1)).isoformat()
        create_password_reset(email=email, reset_code=reset_code, expires_at=expires_at)

    return {
        "status": "ok",
        "message": "Jika email terdaftar, instruksi pengaturan ulang kata sandi telah diproses.",
    }
