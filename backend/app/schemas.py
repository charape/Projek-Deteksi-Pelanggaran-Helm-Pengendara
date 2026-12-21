"""Skema Pydantic untuk request dan response API."""

from typing import List, Optional

from pydantic import BaseModel, Field, model_validator


class BoundingBox(BaseModel):
    x1: float = Field(..., description="Koordinat kiri atas X (piksel)")
    y1: float = Field(..., description="Koordinat kiri atas Y (piksel)")
    x2: float = Field(..., description="Koordinat kanan bawah X (piksel)")
    y2: float = Field(..., description="Koordinat kanan bawah X (piksel)")


class DetectionItem(BaseModel):
    label: str = Field(..., description="Nama kelas objek terdeteksi")
    confidence: float = Field(..., ge=0.0, le=1.0, description="Skor keyakinan model")
    bbox: BoundingBox
    plate_text: Optional[str] = Field(
        default=None, description="Teks plat nomor hasil OCR (khusus label number_plate)"
    )


class RiderPlateInfo(BaseModel):
    bbox: BoundingBox
    text: str = ""
    ocr_confidence: float = 0.0
    valid: bool = False
    region: str = "Wilayah Tidak Diketahui"


class RiderSummary(BaseModel):
    rider_box: BoundingBox
    helmet_status: str
    helmet_confidence: float = 0.0
    plate: Optional[RiderPlateInfo] = None
    plate_association: str = "matched"  # matched | none | uncertain


class DetectResponse(BaseModel):
    status: str = "success"
    id: Optional[str] = None
    image_url: str = ""
    image_width: int
    image_height: int
    detections: List[DetectionItem]
    boxes: List[DetectionItem] = Field(default_factory=list)
    riders: List[RiderSummary] = Field(default_factory=list)
    violations_count: int = 0
    plate_numbers: List[str]
    plate_number: str = ""
    plate_region: str = ""
    helmet_status: str = Field(
        ...,
        description="Ringkasan status helm: 'without_helmet', 'with_helmet', atau 'unknown'",
    )
    helmet_detected: bool = False
    rider_count: int = 0
    vehicle_count: int = 0
    is_pillion: bool = False
    pillion_count: int = 0
    helmet_count: int = 0
    without_helmet_count: int = 0
    plate_count: int = 0
    mirror_count: int = 0
    mirror_status: str = "Tidak Terdeteksi"
    helmet_confidence: float = 0.0
    plate_confidence: float = 0.0
    location: str = ""
    notes: str = ""
    created_at: Optional[str] = None
    processing_time_ms: float


class HealthResponse(BaseModel):
    status: str
    model_loaded: bool
    model_source: str
    using_fallback_model: bool = False
    ocr_loaded: bool


# --- Auth & Profile Schemas ---

class UserProfileResponse(BaseModel):
    id: str
    name: str
    email: str
    nip: str = ""
    phone: str = ""
    role: str = "Petugas Lapangan"
    location: str = ""
    avatar_url: str = ""
    auth_provider: str = "email"
    has_password: bool = False
    is_verified: bool = True
    telegram_linked: bool = False
    telegram_username: str = ""
    telegram_chat_id: str = ""
    telegram_linked_at: str = ""
    created_at: str
    total_inspections: int = 0
    compliant_count: int = 0
    violation_count: int = 0


class RegisterRequest(BaseModel):
    name: str = Field(..., min_length=2, max_length=100)
    nip: str = Field(default="", max_length=50)
    phone: str = Field(default="", max_length=30)
    email: str = Field(..., min_length=5, max_length=150)
    location: str = Field(default="", max_length=150)
    password: str = Field(..., min_length=8, max_length=128)


class LoginRequest(BaseModel):
    email: str = Field(..., min_length=3, max_length=150)
    password: str = Field(..., min_length=1, max_length=128)


class GoogleAuthRequest(BaseModel):
    id_token: Optional[str] = None
    access_token: Optional[str] = None

    @model_validator(mode="after")
    def _validate_any_token(self) -> "GoogleAuthRequest":
        id_tok = (self.id_token or "").strip()
        acc_tok = (self.access_token or "").strip()
        if len(id_tok) < 10 and len(acc_tok) < 10:
            raise ValueError("id_token atau access_token Google wajib diisi.")
        return self


class AppleAuthRequest(BaseModel):
    identity_token: str = Field(..., min_length=10)
    full_name: Optional[str] = None
    email: Optional[str] = None


class RefreshTokenRequest(BaseModel):
    refresh_token: str = Field(..., min_length=10)


class LogoutRequest(BaseModel):
    refresh_token: Optional[str] = None


class ForgotPasswordRequest(BaseModel):
    email: str = Field(..., min_length=5, max_length=150)


class ResetPasswordRequest(BaseModel):
    email: str = Field(..., min_length=5, max_length=150)
    code: str = Field(..., min_length=6, max_length=12)
    new_password: str = Field(..., min_length=8, max_length=128)


class SetPasswordRequest(BaseModel):
    new_password: str = Field(..., min_length=8, max_length=128)
    current_password: Optional[str] = Field(default=None, max_length=128)


class TokenResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    user: UserProfileResponse


class ProfileUpdateRequest(BaseModel):
    name: Optional[str] = Field(default=None, min_length=2, max_length=100)
    nip: Optional[str] = Field(default=None, max_length=50)
    phone: Optional[str] = Field(default=None, max_length=30)
    location: Optional[str] = Field(default=None, max_length=150)


class AvatarUploadResponse(BaseModel):
    avatar_url: str
    user: UserProfileResponse


# --- History & Stats Schemas ---

class HistoryItemResponse(BaseModel):
    id: str
    source: str = "mobile"
    image_url: str = ""
    image_width: int = 0
    image_height: int = 0
    helmet_status: str
    helmet_detected: bool
    rider_count: int = 0
    vehicle_count: int = 0
    is_pillion: bool = False
    pillion_count: int = 0
    helmet_count: int = 0
    without_helmet_count: int = 0
    plate_count: int = 0
    mirror_count: int = 0
    mirror_status: str = "Tidak Terdeteksi"
    violations_count: int = 0
    helmet_confidence: float = 0.0
    plate_number: str = ""
    plate_region: str = ""
    plate_confidence: float = 0.0
    plate_numbers: List[str] = Field(default_factory=list)
    boxes: List[DetectionItem] = Field(default_factory=list)
    riders: List[RiderSummary] = Field(default_factory=list)
    location: str = ""
    notes: str = ""
    processing_time_ms: float = 0.0
    created_at: str


class HistoryListResponse(BaseModel):
    total: int
    items: List[HistoryItemResponse]


class HistoryUpdateRequest(BaseModel):
    plate_number: Optional[str] = Field(default=None, max_length=32)
    location: Optional[str] = Field(default=None, max_length=150)
    notes: Optional[str] = Field(default=None, max_length=500)


class DashboardSummaryResponse(BaseModel):
    total_inspections: int
    compliant_count: int
    violation_count: int
    today_total: int
    today_compliant: int
    today_violation: int
    recent_items: List[HistoryItemResponse] = Field(default_factory=list)


# --- Telegram Linking Schemas ---

class TelegramLinkCodeResponse(BaseModel):
    code: str
    expires_in_seconds: int
    bot_username: str = ""
    deep_link_url: str = ""


class TelegramLinkRequest(BaseModel):
    chat_id: str = Field(..., min_length=1, max_length=64)
    code: str = Field(..., min_length=6, max_length=6)
    telegram_username: str = Field(default="", max_length=100)


class TelegramUnlinkChatRequest(BaseModel):
    chat_id: str = Field(..., min_length=1, max_length=64)


class TelegramLinkSessionResponse(BaseModel):
    status: str
    chat_id: str
    access_token: str
    user: UserProfileResponse
