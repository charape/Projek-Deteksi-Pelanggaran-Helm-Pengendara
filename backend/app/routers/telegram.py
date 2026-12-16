"""Router integrasi Bot Telegram: pembuatan kode tautan 6 digit, penautan chat_id, dan sesi akun."""

import secrets
from datetime import datetime, timedelta, timezone
from typing import Any, Dict

from fastapi import APIRouter, Depends, HTTPException, status

from ..auth_utils import create_access_token, get_current_user
from ..config import settings
from ..database import (
    consume_telegram_link_code,
    create_telegram_link_code,
    get_telegram_link_by_chat_id,
    unlink_telegram_by_chat_id,
    unlink_telegram_by_user_id,
)
from ..schemas import (
    TelegramLinkCodeResponse,
    TelegramLinkRequest,
    TelegramLinkSessionResponse,
    TelegramUnlinkChatRequest,
)
from ..security import verify_api_key
from .auth import build_user_profile_response

router = APIRouter(prefix="/api/v1/telegram", tags=["Telegram Integration"])

OTP_EXPIRE_SECONDS = 300


@router.post("/link-code", response_model=TelegramLinkCodeResponse)
def generate_telegram_link_code(
    current_user: Dict[str, Any] = Depends(get_current_user),
) -> TelegramLinkCodeResponse:
    """Buat kode OTP 6 digit (berlaku 5 menit, 1x pakai) + URL deep-link 1-klik Telegram."""
    code = f"{secrets.randbelow(1_000_000):06d}"
    expires_at = (datetime.now(timezone.utc) + timedelta(seconds=OTP_EXPIRE_SECONDS)).isoformat()
    create_telegram_link_code(current_user["id"], code, expires_at)
    bot_username = settings.telegram_bot_username.strip().lstrip("@")
    deep_link_url = f"https://t.me/{bot_username}?start={code}" if bot_username else ""
    return TelegramLinkCodeResponse(
        code=code,
        expires_in_seconds=OTP_EXPIRE_SECONDS,
        bot_username=bot_username,
        deep_link_url=deep_link_url,
    )


@router.post(
    "/link",
    response_model=TelegramLinkSessionResponse,
    dependencies=[Depends(verify_api_key)],
)
def link_telegram_chat(payload: TelegramLinkRequest) -> TelegramLinkSessionResponse:
    """Tautkan chat_id Telegram ke akun pengguna memakai kode OTP 6 digit."""
    user = consume_telegram_link_code(
        payload.code,
        payload.chat_id,
        telegram_username=payload.telegram_username,
    )
    if not user:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Kode tautan tidak valid, sudah digunakan, atau telah kedaluwarsa.",
        )

    access_token = create_access_token(user["id"], user["email"])
    return TelegramLinkSessionResponse(
        status="linked",
        chat_id=str(payload.chat_id).strip(),
        access_token=access_token,
        user=build_user_profile_response(user),
    )


@router.delete("/unlink")
def unlink_telegram_current_user(
    current_user: Dict[str, Any] = Depends(get_current_user),
) -> Dict[str, Any]:
    """Putuskan tautan Telegram dari akun CekHelm milik pengguna yang sedang login."""
    removed = unlink_telegram_by_user_id(current_user["id"])
    return {"status": "unlinked", "removed": removed}


@router.post("/unlink-chat", dependencies=[Depends(verify_api_key)])
def unlink_telegram_by_bot(payload: TelegramUnlinkChatRequest) -> Dict[str, Any]:
    """Putuskan tautan Telegram berdasarkan chat_id dari Bot Telegram."""
    removed = unlink_telegram_by_chat_id(payload.chat_id)
    return {"status": "unlinked", "removed": removed}


@router.get(
    "/me/{chat_id}",
    response_model=TelegramLinkSessionResponse,
    dependencies=[Depends(verify_api_key)],
)
def get_linked_telegram_user(chat_id: str) -> TelegramLinkSessionResponse:
    """Ambil identitas akun, statistik, dan token akses singkat untuk chat_id Telegram yang sudah tertaut."""
    row = get_telegram_link_by_chat_id(chat_id)
    if not row:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Akun Telegram belum ditautkan ke akun CekHelm.",
        )

    access_token = create_access_token(row["id"], row["email"])
    return TelegramLinkSessionResponse(
        status="linked",
        chat_id=str(chat_id).strip(),
        access_token=access_token,
        user=build_user_profile_response(row),
    )
