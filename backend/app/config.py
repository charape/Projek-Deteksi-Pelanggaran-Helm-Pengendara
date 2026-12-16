"""Konfigurasi terpusat untuk Backend FastAPI."""

from pathlib import Path
from typing import List

from pydantic_settings import BaseSettings, SettingsConfigDict

BACKEND_DIR = Path(__file__).resolve().parent.parent


class Settings(BaseSettings):
    api_key: str = "rahasia-deteksi-helm-2026"
    model_path: str = str(BACKEND_DIR.parent / "training" / "weights" / "best.pt")
    fallback_model: str = "yolo11n.pt"
    confidence_threshold: float = 0.25
    max_file_size_mb: int = 10
    ocr_languages: str = "en"
    host: str = "0.0.0.0"
    port: int = 8000

    # Autentikasi JWT & OAuth Mobile
    jwt_secret_key: str = "ubah-rahasia-jwt-produksi-helm-2026-min-32-chars"
    jwt_algorithm: str = "HS256"
    access_token_expire_minutes: int = 1440
    refresh_token_expire_days: int = 30
    google_web_client_id: str = ""
    apple_client_id: str = ""

    # Penyimpanan lokal SQLite & file upload
    database_path: str = str(BACKEND_DIR / "data" / "app.db")
    uploads_dir: str = str(BACKEND_DIR / "uploads")

    model_config = SettingsConfigDict(
        env_file=str(BACKEND_DIR / ".env"),
        env_file_encoding="utf-8",
        extra="ignore",
    )

    @property
    def max_file_size_bytes(self) -> int:
        return self.max_file_size_mb * 1024 * 1024

    @property
    def ocr_language_list(self) -> List[str]:
        return [lang.strip() for lang in self.ocr_languages.split(",") if lang.strip()]

    @property
    def uploads_path(self) -> Path:
        return Path(self.uploads_dir)

    @property
    def detections_upload_dir(self) -> Path:
        return self.uploads_path / "detections"

    @property
    def avatars_upload_dir(self) -> Path:
        return self.uploads_path / "avatars"


settings = Settings()
