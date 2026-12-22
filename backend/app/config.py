"""Konfigurasi terpusat untuk Backend FastAPI."""

from pathlib import Path
from typing import List

from pydantic_settings import BaseSettings, SettingsConfigDict

BACKEND_DIR = Path(__file__).resolve().parent.parent

KNOWN_INSECURE_API_KEYS = {
    "",
    "rahasia-deteksi-helm-2026",
    "ganti-dengan-api-key",
    "changeme",
}

KNOWN_INSECURE_JWT_PREFIXES = (
    "ubah-rahasia-jwt",
    "ganti-dengan-secret-key",
    "changeme",
    "secret",
)


class Settings(BaseSettings):
    api_key: str = ""
    model_path: str = str(BACKEND_DIR.parent / "training" / "weights" / "best.pt")
    fallback_model: str = "yolo11n.pt"
    confidence_threshold: float = 0.25
    rider_min_conf: float = 0.40
    helmet_min_conf: float = 0.40
    without_helmet_min_conf: float = 0.40
    plate_min_conf: float = 0.30
    head_conflict_iou: float = 0.30
    rider_dedup_iou: float = 0.50
    enable_open_face_helmet_override: bool = False
    enable_pedestrian_geometry_filter: bool = True
    rider_max_aspect_ratio: float = 3.05
    max_file_size_mb: int = 10
    ocr_languages: str = "en"
    telegram_bot_username: str = "DeteksiPelanggaran_bot"
    host: str = "0.0.0.0"
    port: int = 8000

    # Autentikasi JWT & OAuth Mobile
    jwt_secret_key: str = ""
    jwt_algorithm: str = "HS256"
    access_token_expire_minutes: int = 60
    refresh_token_expire_days: int = 30
    google_web_client_id: str = ""
    google_web_client_secret: str = ""
    android_registered_sha1s: str = "30:6D:AC:78:B9:17:A5:2A:9C:BB:FD:6D:78:03:D6:70:61:26:B4:26,82:6A:6A:23:57:49:73:21:B1:1F:B8:2E:11:BC:26:D6:83:FD:59:59"
    apple_client_id: str = ""

    # Akun Administrator bawaan (dapat diubah via .env)
    admin_username: str = "admin"
    admin_email: str = "admin@cekhelm.id"
    admin_password: str = "admin123"

    # Keamanan & Operasional
    cors_allow_origins: str = ""
    detection_retention_days: int = 0
    max_concurrent_inferences: int = 2
    inference_imgsz: int = 640

    # SMTP untuk reset kata sandi
    reset_code_expire_minutes: int = 15
    smtp_host: str = ""
    smtp_port: int = 587
    smtp_user: str = ""
    smtp_password: str = ""
    smtp_from: str = ""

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
    def cors_origin_list(self) -> List[str]:
        return [
            origin.strip().rstrip("/")
            for origin in self.cors_allow_origins.split(",")
            if origin.strip() and origin.strip() != "*"
        ]

    @property
    def uploads_path(self) -> Path:
        return Path(self.uploads_dir)

    @property
    def detections_upload_dir(self) -> Path:
        return self.uploads_path / "detections"

    @property
    def avatars_upload_dir(self) -> Path:
        return self.uploads_path / "avatars"


def validate_security_settings(cfg: Settings) -> None:
    """Tolak startup bila API_KEY atau JWT_SECRET_KEY kosong, pendek, atau masih placeholder."""
    api_key = cfg.api_key.strip()
    if not api_key or api_key in KNOWN_INSECURE_API_KEYS:
        raise RuntimeError(
            "Konfigurasi tidak aman: API_KEY pada backend/.env wajib diisi nilai acak yang aman "
            "(bukan kosong atau placeholder default)."
        )

    jwt_secret = cfg.jwt_secret_key.strip()
    if (
        not jwt_secret
        or len(jwt_secret) < 32
        or any(jwt_secret.lower().startswith(p) for p in KNOWN_INSECURE_JWT_PREFIXES)
    ):
        raise RuntimeError(
            "Konfigurasi tidak aman: JWT_SECRET_KEY pada backend/.env wajib diisi minimal 32 "
            "karakter acak (bukan kosong atau placeholder default)."
        )


settings = Settings()
