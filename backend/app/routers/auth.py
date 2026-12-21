"""Router autentikasi: Email/Password, Google/Apple OAuth, Refresh Rotation, Logout, & Reset Sandi."""

import html
import logging
import re
import secrets
from datetime import datetime, timedelta, timezone
from typing import Any, Dict
from urllib.parse import urlencode

import httpx
from fastapi import APIRouter, Depends, HTTPException, Request, status
from fastapi.responses import HTMLResponse, RedirectResponse

from ..auth_utils import (
    create_access_token,
    create_oauth_state_token,
    create_refresh_token,
    decode_token,
    get_current_user,
    hash_password,
    hash_reset_code,
    is_smtp_configured,
    merge_auth_provider,
    send_reset_code_email,
    verify_apple_identity_token,
    verify_google_access_token,
    verify_google_id_token,
    verify_oauth_state_token,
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
    SetPasswordRequest,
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
        has_password=bool((user.get("password_hash") or "").strip()),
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
    has_secret = bool((settings.google_web_client_secret or "").strip())
    sha1s = [s.strip().upper() for s in (settings.android_registered_sha1s or "").split(",") if s.strip()]
    return {
        "google_web_client_id": primary_client_id,
        "google_login_enabled": bool(primary_client_id),
        "google_browser_oauth_enabled": bool(primary_client_id and has_secret),
        "android_registered_sha1s": sha1s,
        "smtp_configured": is_smtp_configured(),
        "reset_code_expire_minutes": int(settings.reset_code_expire_minutes),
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
            detail=(
                "Akun ini terhubung dengan Google/Apple dan belum memiliki kata sandi manual. "
                "Gunakan \"Lupa kata sandi?\" untuk mengaktifkan kata sandi atau masuk via Google "
                "lalu buka Profil → Atur Kata Sandi."
            ),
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


def _upsert_google_user(id_info: Dict[str, Any]) -> Dict[str, Any]:
    email = str(id_info["email"]).strip().lower()
    name = str(id_info.get("name") or email.split("@")[0]).strip()
    picture = str(id_info.get("picture") or "").strip()
    sub = str(id_info.get("sub") or "").strip()

    user = get_user_by_provider_sub("google", sub) or get_user_by_email(email)
    if user:
        updates: Dict[str, Any] = {"is_verified": 1}
        if picture and not user.get("avatar_url"):
            updates["avatar_url"] = picture
        if not user.get("provider_sub") and sub:
            updates["provider_sub"] = sub
        existing_provider = str(user.get("auth_provider") or "").strip()
        if (user.get("password_hash") or "").strip():
            # Pertahankan login manual + Google pada user_id tunggal yang sama
            updates["auth_provider"] = merge_auth_provider(existing_provider or "local", "google")
        elif existing_provider != "google":
            updates["auth_provider"] = merge_auth_provider(existing_provider, "google")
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
    return user


def _mobile_callback_url(request: Request) -> str:
    proto = (request.headers.get("x-forwarded-proto") or request.url.scheme or "https").split(",")[0].strip()
    host = (request.headers.get("x-forwarded-host") or request.headers.get("host") or request.url.netloc).split(",")[0].strip()
    if host.endswith("ilhams.my.id"):
        proto = "https"
    return f"{proto}://{host}/api/v1/auth/google/mobile-callback"


@router.post("/google", response_model=TokenResponse)
def login_with_google(payload: GoogleAuthRequest) -> TokenResponse:
    """Masuk atau daftar otomatis menggunakan Google ID Token maupun Access Token Web."""
    if (payload.id_token or "").strip():
        id_info = verify_google_id_token(payload.id_token.strip())
    else:
        id_info = verify_google_access_token((payload.access_token or "").strip())
    user = _upsert_google_user(id_info)
    return _issue_tokens(user)


@router.get("/google/mobile-start")
def google_mobile_start(request: Request):
    """Mulai login Google OAuth2 via browser sistem sebagai fallback universal APK."""
    raw_ids = [c.strip() for c in (settings.google_web_client_id or "").split(",") if c.strip()]
    client_id = raw_ids[0] if raw_ids else ""
    client_secret = (settings.google_web_client_secret or "").strip()
    if not client_id or not client_secret:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="OAuth browser Google belum dikonfigurasi pada server.",
        )
    params = urlencode(
        {
            "client_id": client_id,
            "redirect_uri": _mobile_callback_url(request),
            "response_type": "code",
            "scope": "openid email profile",
            "state": create_oauth_state_token(),
            "prompt": "select_account",
        }
    )
    return RedirectResponse(f"https://accounts.google.com/o/oauth2/v2/auth?{params}", status_code=302)


@router.get("/google/mobile-callback", response_class=HTMLResponse)
def google_mobile_callback(
    request: Request,
    code: str = "",
    state: str = "",
    error: str = "",
) -> HTMLResponse:
    """Terima callback Google OAuth2 dan arahkan token kembali ke aplikasi CekHelm via cekhelm://auth/google."""
    def _redirect_html(deep_link: str, title: str, message: str) -> HTMLResponse:
        safe_link = html.escape(deep_link, quote=True)
        body = (
            "<!doctype html><html><head><meta charset='utf-8'/>"
            "<meta name='viewport' content='width=device-width,initial-scale=1'/>"
            f"<meta http-equiv='refresh' content='0;url={safe_link}'/>"
            "<title>CekHelm Login</title>"
            "<style>body{font-family:sans-serif;background:#070D1A;color:#F8FAFC;display:flex;"
            "align-items:center;justify-content:center;min-height:100vh;margin:0;padding:24px;text-align:center}"
            ".card{background:#10192D;border:1px solid #243456;border-radius:16px;padding:24px;max-width:360px}"
            ".btn{display:inline-block;margin-top:16px;padding:12px 20px;background:#2563EB;color:#fff;"
            "text-decoration:none;border-radius:10px;font-weight:700}</style></head><body>"
            f"<div class='card'><h3>{html.escape(title)}</h3><p>{html.escape(message)}</p>"
            f"<a class='btn' href='{safe_link}'>Kembali ke CekHelm</a></div>"
            f"<script>window.location.replace({deep_link!r});</script></body></html>"
        )
        return HTMLResponse(content=body, status_code=200)

    if error:
        return _redirect_html(
            f"cekhelm://auth/google?{urlencode({'error': error})}",
            "Login Dibatalkan",
            f"Google mengembalikan status: {error}",
        )
    if not code or not state:
        return _redirect_html(
            "cekhelm://auth/google?error=missing_code",
            "Parameter Tidak Lengkap",
            "Kode otorisasi Google tidak ditemukan.",
        )

    try:
        verify_oauth_state_token(state)
        raw_ids = [c.strip() for c in (settings.google_web_client_id or "").split(",") if c.strip()]
        client_id = raw_ids[0] if raw_ids else ""
        client_secret = (settings.google_web_client_secret or "").strip()
        with httpx.Client(timeout=15.0) as client:
            tok_resp = client.post(
                "https://oauth2.googleapis.com/token",
                data={
                    "code": code,
                    "client_id": client_id,
                    "client_secret": client_secret,
                    "redirect_uri": _mobile_callback_url(request),
                    "grant_type": "authorization_code",
                },
            )
            tok_resp.raise_for_status()
            tok_data = tok_resp.json()
        id_tok = str(tok_data.get("id_token") or "").strip()
        acc_tok = str(tok_data.get("access_token") or "").strip()
        id_info = verify_google_id_token(id_tok) if id_tok else verify_google_access_token(acc_tok)
        user = _upsert_google_user(id_info)
        tokens = _issue_tokens(user)
        deep_link = "cekhelm://auth/google?" + urlencode(
            {
                "access_token": tokens.access_token,
                "refresh_token": tokens.refresh_token,
            }
        )
        return _redirect_html(
            deep_link,
            "Login Google Berhasil ✅",
            "Mengalihkan Anda kembali ke aplikasi CekHelm...",
        )
    except Exception as exc:
        logger.warning("Mobile Google OAuth callback gagal: %s", exc)
        return _redirect_html(
            f"cekhelm://auth/google?{urlencode({'error': 'callback_failed'})}",
            "Login Google Gagal",
            "Silakan kembali ke aplikasi CekHelm dan coba lagi.",
        )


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


@router.post("/set-password", response_model=UserProfileResponse)
def set_or_change_password(
    payload: SetPasswordRequest,
    current_user: Dict[str, Any] = Depends(get_current_user),
) -> UserProfileResponse:
    """
    Izinkan akun Google/Apple yang sedang login aktif untuk membuat kata sandi manual pertama
    (account linking aman), atau mengubah kata sandi bagi akun yang sudah memiliki kata sandi.
    """
    existing_hash = (current_user.get("password_hash") or "").strip()
    if existing_hash:
        if not (payload.current_password or ""):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Kata sandi saat ini wajib diisi untuk mengubah kata sandi.",
            )
        if not verify_password(payload.current_password or "", existing_hash):
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Kata sandi saat ini tidak sesuai.",
            )

    new_provider = merge_auth_provider(current_user.get("auth_provider") or "email", "local")
    updated = update_user_profile(
        current_user["id"],
        password_hash=hash_password(payload.new_password),
        auth_provider=new_provider,
    )
    assert updated is not None
    logger.info(
        "Kata sandi manual berhasil ditetapkan/diubah untuk user_id=%s (providers=%s)",
        updated["id"],
        updated.get("auth_provider"),
    )
    return build_user_profile_response(updated)


@router.post("/forgot-password")
def forgot_password(payload: ForgotPasswordRequest, request: Request) -> Dict[str, str]:
    """Validasi email terdaftar, buat kode reset 6 karakter aman, dan kirim via SMTP secara jujur."""
    enforce_rate_limit(
        bucket="auth_forgot",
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

    user = get_user_by_email(email)
    if not user:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Alamat email belum terdaftar pada sistem CekHelm. Periksa kembali ejaan email atau daftar akun baru.",
        )

    expire_minutes = max(5, int(settings.reset_code_expire_minutes or 15))
    code = "".join(secrets.choice(RESET_CODE_ALPHABET) for _ in range(6))
    expires_at = (datetime.now(timezone.utc) + timedelta(minutes=expire_minutes)).isoformat()
    reset_id = create_password_reset(
        email=email,
        code_hash=hash_reset_code(code),
        expires_at=expires_at,
    )

    try:
        raw_res = send_reset_code_email(email, code)
    except TypeError:
        raw_res = send_reset_code_email(email, code, expire_minutes)

    if isinstance(raw_res, tuple):
        sent_ok, smtp_err = bool(raw_res[0]), str(raw_res[1] or "")
    else:
        sent_ok, smtp_err = bool(raw_res), ""

    if not sent_ok:
        mark_password_reset_used(reset_id)
        if "belum dikonfigurasi" in smtp_err.lower():
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail=(
                    "Layanan pengiriman email reset kata sandi belum dikonfigurasi di server. "
                    "Hubungi administrator untuk mengatur SMTP Gmail, atau masuk dengan Google "
                    "lalu buka Profil → Atur Kata Sandi."
                ),
            )
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail=(
                "Gagal mengirim email kode reset ke alamat email Anda. "
                f"{smtp_err or 'Periksa koneksi/kredensial SMTP server lalu coba lagi.'}"
            ),
        )

    return {
        "status": "ok",
        "message": (
            f"Kode reset 6 karakter telah dikirim ke {email}. "
            f"Periksa Kotak Masuk atau folder Spam (berlaku {expire_minutes} menit)."
        ),
    }


@router.post("/reset-password")
def reset_password(payload: ResetPasswordRequest, request: Request) -> Dict[str, str]:
    """Verifikasi kode reset (single-use, maks 5 percobaan) dan aktifkan/perbarui kata sandi."""
    enforce_rate_limit(
        bucket="auth_reset",
        subject=client_ip_from_request(request),
        limit=10,
        window_seconds=900,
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

    new_provider = merge_auth_provider(user.get("auth_provider") or "email", "local")
    update_user_profile(
        user["id"],
        password_hash=hash_password(payload.new_password),
        auth_provider=new_provider,
    )
    mark_password_reset_used(reset_row["id"])
    revoke_all_user_refresh_tokens(user["id"])

    return {
        "status": "ok",
        "message": "Kata sandi berhasil diperbarui. Anda sekarang dapat masuk menggunakan email dan kata sandi baru.",
    }
