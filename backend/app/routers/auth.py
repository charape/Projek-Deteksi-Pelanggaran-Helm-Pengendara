"""Router autentikasi: Email/Password, Google/Apple OAuth, Refresh Rotation, Logout, & Reset Sandi."""

import logging
import re
import secrets
from datetime import datetime, timedelta, timezone
from typing import Any, Dict

from fastapi import APIRouter, Depends, HTTPException, Request, status

from ..auth_utils import (
    create_access_token,
    create_refresh_token,
    decode_token,
    get_current_user,
    hash_password,
    hash_reset_code,
    send_reset_code_email,
    verify_apple_identity_token,
    verify_google_id_token,
    verify_password,
)
from ..config import settings
from ..database import (
    create_password_reset,
    create_user,
    ensure_default_admin,
    get_latest_active_password_reset,
    get_refresh_token_record,
    get_telegram_link_by_user_id,
    get_user_by_email,
    get_user_by_id,
    get_user_by_provider_sub,
    get_user_stats,
    increment_password_reset_attempts,
    mark_password_reset_used,
    revoke_all_user_refresh_tokens,
    revoke_refresh_token,
    update_user_profile,
)
from ..rate_limit import client_ip_from_request, enforce_rate_limit
from ..schemas import (
    AppleAuthRequest,
    ForgotPasswordRequest,
    GoogleAuthRequest,
    LoginRequest,
    LogoutRequest,
    RefreshTokenRequest,
    RegisterRequest,
    ResetPasswordRequest,
    TokenResponse,
    UserProfileResponse,
)

logger = logging.getLogger(__name__)
router = APIRouter(prefix="/api/v1/auth", tags=["Authentication"])

EMAIL_REGEX = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")
RESET_CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"


def build_user_profile_response(user: Dict[str, Any]) -> UserProfileResponse:
    stats = get_user_stats(user["id"])
    tg_link = get_telegram_link_by_user_id(user["id"])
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
        telegram_linked=tg_link is not None,
        telegram_username=(tg_link or {}).get("telegram_username", ""),
        telegram_chat_id=(tg_link or {}).get("chat_id", ""),
        telegram_linked_at=(tg_link or {}).get("linked_at", ""),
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


@router.get("/config")
def get_auth_config() -> Dict[str, Any]:
    """Konfigurasi publik autentikasi agar APK/Web selalu sinkron dengan Client ID aktif server."""
    raw_ids = [c.strip() for c in (settings.google_web_client_id or "").split(",") if c.strip()]
    primary_client_id = raw_ids[0] if raw_ids else ""
    return {
        "google_web_client_id": primary_client_id,
        "google_login_enabled": bool(primary_client_id),
    }


@router.post("/register", response_model=TokenResponse, status_code=status.HTTP_201_CREATED)
def register(payload: RegisterRequest, request: Request) -> TokenResponse:
    """Daftar akun petugas baru dengan email dan kata sandi (minimal 8 karakter)."""
    enforce_rate_limit(
        bucket="auth_register",
        subject=client_ip_from_request(request),
        limit=5,
        window_seconds=3600,
    )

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
def login(payload: LoginRequest, request: Request) -> TokenResponse:
    """Masuk menggunakan email dan kata sandi."""
    enforce_rate_limit(
        bucket="auth_login",
        subject=client_ip_from_request(request),
        limit=5,
        window_seconds=60,
    )

    raw_identifier = payload.email.strip().lower()
    admin_username = (settings.admin_username or "admin").strip().lower()
    admin_email = (settings.admin_email or "admin@cekhelm.id").strip().lower()

    if raw_identifier == admin_username:
        email = admin_email
    else:
        email = raw_identifier

    if email == admin_email:
        ensure_default_admin()

    user = get_user_by_email(email)
    if not user:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Email/username atau kata sandi salah.",
        )

    if not user.get("password_hash"):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Akun ini terdaftar menggunakan Google/Apple. Silakan masuk dengan tombol tersebut.",
        )

    if not verify_password(payload.password, user.get("password_hash")):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Email/username atau kata sandi salah.",
        )

    return _issue_tokens(user)


@router.post("/refresh", response_model=TokenResponse)
def refresh_session(payload: RefreshTokenRequest) -> TokenResponse:
    """Rotasi refresh token: token lama dicabut dan diganti pasangan token baru."""
    claims = decode_token(payload.refresh_token, expected_type="refresh")
    jti = str(claims.get("jti") or "").strip()
    user_id = str(claims.get("sub") or "").strip()
    if not jti or not user_id:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Refresh token tidak valid.",
        )

    record = get_refresh_token_record(jti)
    if not record:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Refresh token tidak dikenal. Silakan masuk kembali.",
        )

    if record.get("revoked_at") is not None:
        # Deteksi penggunaan ulang token yang sudah dicabut -> cabut seluruh sesi user
        revoke_all_user_refresh_tokens(user_id)
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Sesi tidak valid. Silakan masuk kembali.",
        )

    expires_at = datetime.fromisoformat(record["expires_at"])
    if expires_at <= datetime.now(timezone.utc):
        revoke_refresh_token(jti)
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Sesi Anda telah kedaluwarsa. Silakan masuk kembali.",
        )

    user = get_user_by_id(user_id)
    if not user:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Akun tidak ditemukan.",
        )

    revoke_refresh_token(jti)
    return _issue_tokens(user)


@router.post("/logout")
def logout(
    payload: LogoutRequest = LogoutRequest(),
    current_user: Dict[str, Any] = Depends(get_current_user),
) -> Dict[str, str]:
    """Cabut refresh token saat keluar akun."""
    if payload.refresh_token:
        try:
            claims = decode_token(payload.refresh_token, expected_type="refresh")
            jti = str(claims.get("jti") or "").strip()
            if jti and claims.get("sub") == current_user["id"]:
                revoke_refresh_token(jti)
        except HTTPException:
            pass
    else:
        revoke_all_user_refresh_tokens(current_user["id"])

    return {"status": "ok", "message": "Berhasil keluar akun."}


@router.post("/google", response_model=TokenResponse)
def login_with_google(payload: GoogleAuthRequest) -> TokenResponse:
    """Masuk atau daftar otomatis menggunakan Google ID Token asli."""
    id_info = verify_google_id_token(payload.id_token)
    email = str(id_info["email"]).strip().lower()
    name = str(id_info.get("name") or email.split("@")[0]).strip()
    picture = str(id_info.get("picture") or "").strip()
    sub = str(id_info.get("sub") or "").strip()

    # Cari lewat provider_sub terlebih dahulu, baru fallback ke email
    user = get_user_by_provider_sub("google", sub) or get_user_by_email(email)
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
    if not sub:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Identitas akun Apple tidak valid.",
        )

    # Cari akun hanya berdasarkan provider_sub Apple (jangan pakai payload.email untuk menautkan)
    user = get_user_by_provider_sub("apple", sub)
    if not user:
        token_email = str(claims.get("email") or "").strip().lower()
        body_email = str(payload.email or "").strip().lower()
        candidate_email = token_email or body_email
        if not candidate_email or get_user_by_email(candidate_email):
            candidate_email = f"apple_{sub}@privaterelay.appleid.local"

        display_name = (payload.full_name or "").strip()
        if not display_name:
            display_name = (body_email.split("@")[0] if body_email else "") or candidate_email.split("@")[0]

        user = create_user(
            name=display_name,
            email=candidate_email,
            password_hash=None,
            auth_provider="apple",
            provider_sub=sub,
            is_verified=1,
        )

    return _issue_tokens(user)


@router.post("/forgot-password")
def forgot_password(payload: ForgotPasswordRequest, request: Request) -> Dict[str, str]:
    """Buat kode reset acak 6-8 karakter, simpan hash-nya, dan kirim via SMTP bila tersedia."""
    enforce_rate_limit(
        bucket="auth_forgot_reset",
        subject=client_ip_from_request(request),
        limit=3,
        window_seconds=3600,
    )

    email = payload.email.strip().lower()
    if not EMAIL_REGEX.match(email):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Format alamat email tidak valid.",
        )

    user = get_user_by_email(email)
    if user:
        code = "".join(secrets.choice(RESET_CODE_ALPHABET) for _ in range(6))
        expires_at = (datetime.now(timezone.utc) + timedelta(minutes=30)).isoformat()
        create_password_reset(
            email=email,
            code_hash=hash_reset_code(code),
            expires_at=expires_at,
        )
        send_reset_code_email(email, code)

    return {
        "status": "ok",
        "message": "Jika email terdaftar, kode pengaturan ulang kata sandi telah dikirim.",
    }


@router.post("/reset-password")
def reset_password(payload: ResetPasswordRequest, request: Request) -> Dict[str, str]:
    """Verifikasi kode reset (maks 5 percobaan, kedaluwarsa 30 menit) dan perbarui kata sandi."""
    enforce_rate_limit(
        bucket="auth_forgot_reset",
        subject=client_ip_from_request(request),
        limit=3,
        window_seconds=3600,
    )

    email = payload.email.strip().lower()
    if not EMAIL_REGEX.match(email):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Format alamat email tidak valid.",
        )

    reset_row = get_latest_active_password_reset(email)
    if not reset_row:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Kode reset tidak valid atau sudah kedaluwarsa.",
        )

    expires_at = datetime.fromisoformat(reset_row["expires_at"])
    if expires_at <= datetime.now(timezone.utc):
        mark_password_reset_used(reset_row["id"])
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Kode reset telah kedaluwarsa. Silakan minta kode baru.",
        )

    if int(reset_row.get("attempts", 0)) >= 5:
        mark_password_reset_used(reset_row["id"])
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Batas percobaan kode reset terlampaui. Silakan minta kode baru.",
        )

    expected_hash = reset_row.get("code_hash", "")
    provided_hash = hash_reset_code(payload.code)
    if not expected_hash or not secrets.compare_digest(expected_hash, provided_hash):
        attempts = increment_password_reset_attempts(reset_row["id"])
        remaining = max(0, 5 - attempts)
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=(
                "Kode reset salah."
                if remaining > 0
                else "Kode reset salah dan telah dikunci. Silakan minta kode baru."
            ),
        )

    user = get_user_by_email(email)
    if not user:
        mark_password_reset_used(reset_row["id"])
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Akun tidak ditemukan.",
        )

    update_user_profile(user["id"], password_hash=hash_password(payload.new_password))
    mark_password_reset_used(reset_row["id"])
    revoke_all_user_refresh_tokens(user["id"])

    return {
        "status": "ok",
        "message": "Kata sandi berhasil diperbarui. Silakan masuk dengan kata sandi baru.",
    }
