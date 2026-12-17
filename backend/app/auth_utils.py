"""Utilitas autentikasi JWT, hashing bcrypt, verifikasi Google/Apple, dan email reset sandi."""

import hashlib
import logging
import smtplib
import uuid
from datetime import datetime, timedelta, timezone
from email.message import EmailMessage
from typing import Any, Dict, Optional

import bcrypt
import jwt
from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from google.auth.transport import requests as google_requests
from google.oauth2 import id_token as google_id_token
from jwt import PyJWKClient

from .config import settings
from .database import get_user_by_id, save_refresh_token

logger = logging.getLogger(__name__)

bearer_scheme = HTTPBearer(auto_error=False)
APPLE_JWKS_URL = "https://appleid.apple.com/auth/keys"


def hash_password(plain_password: str) -> str:
    """Hash kata sandi menggunakan bcrypt."""
    salt = bcrypt.gensalt(rounds=12)
    hashed = bcrypt.hashpw(plain_password.encode("utf-8"), salt)
    return hashed.decode("utf-8")


def verify_password(plain_password: str, password_hash: Optional[str]) -> bool:
    """Verifikasi kata sandi terhadap hash bcrypt tersimpan."""
    if not password_hash:
        return False
    try:
        return bcrypt.checkpw(plain_password.encode("utf-8"), password_hash.encode("utf-8"))
    except ValueError:
        return False


def hash_reset_code(code: str) -> str:
    """Hash kode reset kata sandi dengan SHA-256 + secret backend."""
    raw = f"{settings.jwt_secret_key}:{code.strip().upper()}".encode("utf-8")
    return hashlib.sha256(raw).hexdigest()


def create_access_token(user_id: str, email: str) -> str:
    expire = datetime.now(timezone.utc) + timedelta(minutes=settings.access_token_expire_minutes)
    payload = {
        "sub": user_id,
        "email": email,
        "type": "access",
        "exp": expire,
        "iat": datetime.now(timezone.utc),
    }
    return jwt.encode(payload, settings.jwt_secret_key, algorithm=settings.jwt_algorithm)


def create_refresh_token(user_id: str, email: str) -> str:
    expire = datetime.now(timezone.utc) + timedelta(days=settings.refresh_token_expire_days)
    jti = str(uuid.uuid4())
    payload = {
        "sub": user_id,
        "email": email,
        "jti": jti,
        "type": "refresh",
        "exp": expire,
        "iat": datetime.now(timezone.utc),
    }
    save_refresh_token(jti=jti, user_id=user_id, expires_at=expire.isoformat())
    return jwt.encode(payload, settings.jwt_secret_key, algorithm=settings.jwt_algorithm)


def decode_token(token: str, expected_type: str = "access") -> Dict[str, Any]:
    try:
        payload = jwt.decode(
            token,
            settings.jwt_secret_key,
            algorithms=[settings.jwt_algorithm],
        )
    except jwt.ExpiredSignatureError as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Sesi Anda telah berakhir. Silakan masuk kembali.",
        ) from exc
    except jwt.InvalidTokenError as exc:
        logger.warning("Token JWT tidak valid: %s", exc)
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token autentikasi tidak valid.",
        ) from exc

    if payload.get("type") != expected_type:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Jenis token tidak sesuai.",
        )
    return payload


def verify_google_id_token(token_str: str) -> Dict[str, Any]:
    """Verifikasi ID Token Google asli menggunakan google.oauth2.id_token."""
    allowed_ids = [
        c.strip() for c in (settings.google_web_client_id or "").split(",") if c.strip()
    ]
    if not allowed_ids:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Login Google belum dikonfigurasi pada server.",
        )
    id_info = None
    last_exc: Optional[Exception] = None
    for client_id in allowed_ids:
        try:
            id_info = google_id_token.verify_oauth2_token(
                token_str,
                google_requests.Request(),
                client_id,
            )
            break
        except Exception as exc:
            last_exc = exc
    if id_info is None:
        logger.warning("Verifikasi Google ID Token gagal: %s", last_exc)
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Verifikasi akun Google gagal. Silakan coba masuk kembali.",
        ) from last_exc

    email_verified = id_info.get("email_verified")
    if email_verified is not True and str(email_verified).lower() != "true":
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Alamat email Google belum terverifikasi.",
        )

    if not id_info.get("email") or not id_info.get("sub"):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Data akun Google tidak lengkap.",
        )
    return dict(id_info)


def verify_google_access_token(access_token: str) -> Dict[str, Any]:
    """Verifikasi Google OAuth2 access_token (khusus Flutter Web GIS) via tokeninfo + userinfo."""
    import httpx

    allowed_ids = [
        c.strip() for c in (settings.google_web_client_id or "").split(",") if c.strip()
    ]
    if not allowed_ids:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Login Google belum dikonfigurasi pada server.",
        )
    try:
        with httpx.Client(timeout=10.0) as client:
            info_resp = client.get(
                "https://www.googleapis.com/oauth2/v3/tokeninfo",
                params={"access_token": access_token},
            )
            if info_resp.status_code != 200:
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Token akses Google tidak valid atau telah kedaluwarsa.",
                )
            token_info = info_resp.json()
            aud = str(token_info.get("aud") or token_info.get("azp") or "").strip()
            if aud not in allowed_ids:
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Client ID token Google tidak sesuai dengan server.",
                )
            ui_resp = client.get(
                "https://www.googleapis.com/oauth2/v3/userinfo",
                headers={"Authorization": f"Bearer {access_token}"},
            )
            ui_resp.raise_for_status()
            id_info = ui_resp.json()
    except HTTPException:
        raise
    except Exception as exc:
        logger.warning("Verifikasi Google access_token gagal: %s", exc)
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Verifikasi akun Google gagal. Silakan coba masuk kembali.",
        ) from exc

    email_verified = id_info.get("email_verified")
    if email_verified is not True and str(email_verified).lower() != "true":
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Alamat email Google belum terverifikasi.",
        )
    if not id_info.get("email") or not id_info.get("sub"):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Data akun Google tidak lengkap.",
        )
    return dict(id_info)


def create_oauth_state_token() -> str:
    """Buat token state bertanda tangan JWT untuk alur OAuth browser mobile."""
    expire = datetime.now(timezone.utc) + timedelta(minutes=10)
    payload = {
        "nonce": str(uuid.uuid4()),
        "type": "oauth_state",
        "exp": expire,
        "iat": datetime.now(timezone.utc),
    }
    return jwt.encode(payload, settings.jwt_secret_key, algorithm=settings.jwt_algorithm)


def verify_oauth_state_token(state: str) -> None:
    decode_token(state, expected_type="oauth_state")


def verify_apple_identity_token(identity_token: str) -> Dict[str, Any]:
    """Verifikasi Apple Identity Token (RS256) dengan aud wajib sesuai APPLE_CLIENT_ID."""
    if not settings.apple_client_id:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Login Apple belum dikonfigurasi pada server (APPLE_CLIENT_ID kosong).",
        )
    try:
        jwk_client = PyJWKClient(APPLE_JWKS_URL)
        signing_key = jwk_client.get_signing_key_from_jwt(identity_token)
        claims = jwt.decode(
            identity_token,
            signing_key.key,
            algorithms=["RS256"],
            issuer="https://appleid.apple.com",
            audience=settings.apple_client_id,
        )
        return dict(claims)
    except Exception as exc:
        logger.warning("Verifikasi Apple Identity Token gagal: %s", exc)
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Verifikasi akun Apple gagal. Silakan coba masuk kembali.",
        ) from exc


def send_reset_code_email(recipient_email: str, code: str) -> bool:
    """Kirim kode reset kata sandi lewat SMTP STARTTLS jika dikonfigurasi."""
    if not settings.smtp_host.strip():
        logger.warning(
            "SMTP_HOST belum dikonfigurasi; email kode reset kata sandi untuk %s tidak dikirim.",
            recipient_email,
        )
        return False

    msg = EmailMessage()
    msg["Subject"] = "Kode Reset Kata Sandi - CekHelm"
    msg["From"] = settings.smtp_from.strip() or settings.smtp_user.strip() or "noreply@cekhelm.local"
    msg["To"] = recipient_email
    msg.set_content(
        "Halo,\n\n"
        f"Kode pengaturan ulang kata sandi akun CekHelm Anda adalah: {code}\n"
        "Kode ini berlaku selama 30 menit dan hanya dapat digunakan satu kali.\n\n"
        "Jika Anda tidak meminta pengaturan ulang kata sandi, abaikan email ini."
    )

    try:
        with smtplib.SMTP(settings.smtp_host.strip(), settings.smtp_port, timeout=15) as server:
            server.starttls()
            if settings.smtp_user.strip():
                server.login(settings.smtp_user.strip(), settings.smtp_password)
            server.send_message(msg)
        return True
    except Exception as exc:
        logger.error("Gagal mengirim email reset kata sandi via SMTP: %s", exc)
        return False


def get_current_user(
    credentials: Optional[HTTPAuthorizationCredentials] = Depends(bearer_scheme),
) -> Dict[str, Any]:
    """Dependency FastAPI untuk mengambil pengguna aktif dari Bearer JWT."""
    if credentials is None or not credentials.credentials:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Header Authorization Bearer diperlukan.",
        )
    payload = decode_token(credentials.credentials, expected_type="access")
    user_id = payload.get("sub")
    if not user_id:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Payload token tidak memuat identitas pengguna.",
        )
    user = get_user_by_id(str(user_id))
    if not user:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Akun pengguna tidak ditemukan.",
        )
    return user
