"""Validasi API key dan validasi file gambar unggahan."""

import io
from pathlib import Path
from typing import Tuple

from fastapi import Header, HTTPException, UploadFile, status
from PIL import Image, UnidentifiedImageError

from .config import settings

ALLOWED_EXTENSIONS = {".jpg", ".jpeg", ".png", ".webp"}
ALLOWED_MIME_TYPES = {"image/jpeg", "image/png", "image/webp"}


async def verify_api_key(x_api_key: str = Header(default="", alias="X-API-Key")) -> str:
    """Pastikan header X-API-Key cocok dengan konfigurasi server."""
    if not x_api_key or x_api_key != settings.api_key:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="API key tidak valid atau tidak disertakan pada header X-API-Key.",
        )
    return x_api_key


async def validate_and_read_image(file: UploadFile) -> Tuple[bytes, int, int]:
    """Validasi ekstensi, MIME type, ukuran maksimal, dan integritas gambar."""
    filename = file.filename or ""
    ext = Path(filename).suffix.lower()
    if ext and ext not in ALLOWED_EXTENSIONS:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Format file '{ext}' tidak didukung. Gunakan: {', '.join(sorted(ALLOWED_EXTENSIONS))}",
        )

    if file.content_type and file.content_type.lower() not in ALLOWED_MIME_TYPES:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Tipe konten '{file.content_type}' tidak valid. Harus berupa gambar (JPEG/PNG/WEBP).",
        )

    raw_bytes = await file.read()
    if not raw_bytes:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="File gambar kosong.",
        )

    if len(raw_bytes) > settings.max_file_size_bytes:
        raise HTTPException(
            status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
            detail=f"Ukuran file melebihi batas maksimal {settings.max_file_size_mb} MB.",
        )

    try:
        with Image.open(io.BytesIO(raw_bytes)) as img:
            img.verify()
        with Image.open(io.BytesIO(raw_bytes)) as img:
            width, height = img.size
    except (UnidentifiedImageError, OSError) as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="File tidak dapat dibaca sebagai gambar yang valid.",
        ) from exc

    return raw_bytes, width, height
