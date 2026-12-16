"""Router manajemen profil pengguna: Lihat Profil, Ubah Profil, dan Unggah Foto Profil."""

import io
import logging
import uuid
from typing import Any, Dict

from fastapi import APIRouter, Depends, File, HTTPException, UploadFile, status
from PIL import Image

from ..auth_utils import get_current_user
from ..config import settings
from ..database import update_user_profile
from ..schemas import AvatarUploadResponse, ProfileUpdateRequest, UserProfileResponse
from ..security import validate_and_read_image
from .auth import build_user_profile_response

logger = logging.getLogger(__name__)
router = APIRouter(prefix="/api/v1/profile", tags=["Profile"])


@router.get("", response_model=UserProfileResponse)
def get_profile(current_user: Dict[str, Any] = Depends(get_current_user)) -> UserProfileResponse:
    """Ambil profil lengkap pengguna yang sedang login beserta ringkasan pemeriksaan."""
    return build_user_profile_response(current_user)


@router.put("", response_model=UserProfileResponse)
def update_profile(
    payload: ProfileUpdateRequest,
    current_user: Dict[str, Any] = Depends(get_current_user),
) -> UserProfileResponse:
    """Perbarui data diri petugas (nama, NIP, nomor HP, lokasi tugas); jabatan tidak dapat diubah sendiri."""
    updated = update_user_profile(
        current_user["id"],
        name=payload.name,
        nip=payload.nip,
        phone=payload.phone,
        location=payload.location,
    )
    if not updated:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Profil pengguna tidak ditemukan.",
        )
    return build_user_profile_response(updated)


@router.post("/avatar", response_model=AvatarUploadResponse)
async def upload_avatar(
    file: UploadFile = File(..., description="Foto profil baru (JPG/PNG/WEBP)"),
    current_user: Dict[str, Any] = Depends(get_current_user),
) -> AvatarUploadResponse:
    """Unggah dan simpan foto profil baru, lalu kembalikan URL terbaru."""
    raw_bytes, _, _ = await validate_and_read_image(file)

    settings.avatars_upload_dir.mkdir(parents=True, exist_ok=True)
    filename = f"{current_user['id']}_{uuid.uuid4().hex[:10]}.jpg"
    dest_path = settings.avatars_upload_dir / filename

    try:
        with Image.open(io.BytesIO(raw_bytes)) as img:
            rgb_img = img.convert("RGB")
            rgb_img.thumbnail((800, 800))
            rgb_img.save(dest_path, format="JPEG", quality=88, optimize=True)
    except Exception as exc:
        logger.warning("Gagal memproses unggahan avatar user %s: %s", current_user["id"], exc)
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="File gambar foto profil tidak valid atau rusak.",
        ) from exc

    old_avatar = current_user.get("avatar_url", "")
    if old_avatar.startswith("/uploads/avatars/"):
        old_file = settings.avatars_upload_dir / old_avatar.rsplit("/", 1)[-1]
        if old_file.exists() and old_file != dest_path:
            old_file.unlink(missing_ok=True)

    avatar_url = f"/uploads/avatars/{filename}"
    updated = update_user_profile(current_user["id"], avatar_url=avatar_url)
    if not updated:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Pengguna tidak ditemukan.",
        )

    return AvatarUploadResponse(
        avatar_url=avatar_url,
        user=build_user_profile_response(updated),
    )
