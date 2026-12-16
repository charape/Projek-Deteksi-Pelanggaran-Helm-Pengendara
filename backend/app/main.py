"""Entrypoint FastAPI untuk Backend Deteksi Pelanggar Helm & Plat Nomor."""

import io
import logging
import time
import uuid
from contextlib import asynccontextmanager
from typing import Any, Dict, List

from fastapi import Depends, FastAPI, File, Form, HTTPException, Request, Response, UploadFile, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from PIL import Image

from .auth_utils import get_current_user
from .config import settings, validate_security_settings
from .database import cleanup_expired_detections, create_detection_record, init_db
from .detector import HelmetPlateDetector
from .ocr import PlateOCRService
from .plate_region import get_plate_region, normalize_plate_number
from .rate_limit import enforce_rate_limit
from .routers import auth as auth_router
from .routers import history as history_router
from .routers import profile as profile_router
from .routers import telegram as telegram_router
from .schemas import DetectResponse, DetectionItem, HealthResponse
from .security import validate_and_read_image, verify_api_key

logger = logging.getLogger(__name__)

# Validasi konfigurasi keamanan & inisialisasi SQLite sebelum mount StaticFiles
validate_security_settings(settings)
init_db()

ocr_service = PlateOCRService(languages=settings.ocr_language_list)
detector_service = HelmetPlateDetector(ocr_service=ocr_service)


@asynccontextmanager
async def lifespan(_: FastAPI):
    cleanup_expired_detections(settings.detection_retention_days)
    yield


app = FastAPI(
    title="API Deteksi Pelanggar Helm & Plat Nomor",
    description="Backend terpusat (YOLOv11 + OCR) untuk Aplikasi Mobile Flutter dan Bot Telegram.",
    version="2.0.0",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origin_list,
    allow_credentials=bool(settings.cors_origin_list),
    allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
    allow_headers=["Authorization", "Content-Type", "X-API-Key"],
)

# Hanya avatar yang disajikan publik (nama file acak); foto deteksi dilayani via endpoint privat Bearer
app.mount(
    "/uploads/avatars",
    StaticFiles(directory=str(settings.avatars_upload_dir)),
    name="uploads-avatars",
)

app.include_router(auth_router.router)
app.include_router(profile_router.router)
app.include_router(history_router.router)
app.include_router(telegram_router.router)


def _summarize_detections(
    detections: List[DetectionItem],
    plate_numbers: List[str],
    helmet_status: str,
) -> Dict[str, Any]:
    rider_count = sum(1 for d in detections if d.label == "rider")
    helmet_boxes = [d for d in detections if d.label == "with_helmet"]
    no_helmet_boxes = [d for d in detections if d.label == "without_helmet"]
    plate_boxes = [d for d in detections if d.label == "number_plate"]

    helmet_count = len(helmet_boxes)
    without_helmet_count = len(no_helmet_boxes)
    if rider_count == 0 and (helmet_count > 0 or without_helmet_count > 0):
        rider_count = helmet_count + without_helmet_count

    helmet_detected = helmet_status == "with_helmet"
    helmet_conf_candidates = [d.confidence for d in (helmet_boxes + no_helmet_boxes)]
    helmet_confidence = round(max(helmet_conf_candidates), 4) if helmet_conf_candidates else 0.0
    plate_confidence = round(max((d.confidence for d in plate_boxes), default=0.0), 4)

    normalized_plates = [normalize_plate_number(p) for p in plate_numbers if normalize_plate_number(p)]
    primary_plate = normalized_plates[0] if normalized_plates else ""
    plate_region = get_plate_region(primary_plate) if primary_plate else ""

    return {
        "rider_count": rider_count,
        "helmet_count": helmet_count,
        "without_helmet_count": without_helmet_count,
        "violations_count": without_helmet_count if without_helmet_count > 0 else (1 if helmet_status == "without_helmet" else 0),
        "helmet_detected": helmet_detected,
        "helmet_confidence": helmet_confidence,
        "plate_confidence": plate_confidence,
        "plate_number": primary_plate,
        "plate_region": plate_region,
        "plate_numbers": normalized_plates or plate_numbers,
    }


def _save_detection_image(raw_bytes: bytes) -> str:
    settings.detections_upload_dir.mkdir(parents=True, exist_ok=True)
    filename = f"det_{uuid.uuid4().hex[:12]}.jpg"
    dest_path = settings.detections_upload_dir / filename
    with Image.open(io.BytesIO(raw_bytes)) as img:
        img.convert("RGB").save(dest_path, format="JPEG", quality=90)
    return filename


@app.get("/health", response_model=HealthResponse, tags=["System"])
def health_check() -> HealthResponse:
    """Cek status kesiapan server, model YOLO, dan OCR."""
    using_fallback = detector_service.model_source.startswith("fallback:")
    return HealthResponse(
        status="degraded" if using_fallback else "ok",
        model_loaded=detector_service.is_loaded,
        model_source=detector_service.model_source,
        using_fallback_model=using_fallback,
        ocr_loaded=ocr_service.is_loaded,
    )


@app.post(
    "/detect",
    response_model=DetectResponse,
    tags=["Detection"],
)
async def detect_helmet_and_plate(
    response: Response,
    file: UploadFile = File(..., description="File gambar pengendara motor (JPG/PNG/WEBP)"),
    api_key: str = Depends(verify_api_key),
) -> DetectResponse:
    """Endpoint kompatibilitas untuk Bot Telegram & API Key: jalankan YOLOv11 + OCR."""
    enforce_rate_limit(
        bucket="detect_api_key",
        subject=api_key,
        limit=60,
        window_seconds=60,
    )

    start = time.perf_counter()
    raw_bytes, width, height = await validate_and_read_image(file)

    try:
        detections, plate_numbers, helmet_status = detector_service.detect(raw_bytes)
    except ValueError as exc:
        logger.warning("Input gambar ditolak pada /detect: %s", exc)
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Gambar tidak dapat diproses. Pastikan file merupakan gambar valid.",
        ) from exc
    except Exception as exc:
        logger.exception("Kesalahan inferensi pada /detect: %s", exc)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Terjadi kesalahan internal saat memproses gambar.",
        ) from exc

    if detector_service.model_source.startswith("fallback:"):
        response.headers["X-Model-Fallback"] = "true"

    elapsed_ms = round((time.perf_counter() - start) * 1000.0, 2)
    summary = _summarize_detections(detections, plate_numbers, helmet_status)

    return DetectResponse(
        status="success",
        image_width=width,
        image_height=height,
        detections=detections,
        boxes=detections,
        plate_numbers=plate_numbers,
        plate_number=summary["plate_number"],
        plate_region=summary["plate_region"],
        helmet_status=helmet_status,
        helmet_detected=summary["helmet_detected"],
        rider_count=summary["rider_count"],
        helmet_count=summary["helmet_count"],
        without_helmet_count=summary["without_helmet_count"],
        violations_count=summary["violations_count"],
        helmet_confidence=summary["helmet_confidence"],
        plate_confidence=summary["plate_confidence"],
        processing_time_ms=elapsed_ms,
    )


@app.post(
    "/api/v1/detect",
    response_model=DetectResponse,
    tags=["Detection"],
)
async def detect_mobile_authenticated(
    request: Request,
    response: Response,
    file: UploadFile = File(..., description="Foto pengendara dari kamera atau galeri HP"),
    location: str = Form(default="", description="Lokasi atau pos tugas pemeriksaan"),
    notes: str = Form(default="", description="Catatan tambahan pemeriksaan"),
    current_user: Dict[str, Any] = Depends(get_current_user),
) -> DetectResponse:
    """Endpoint utama aplikasi mobile: jalankan YOLOv11 + OCR, simpan foto privat, dan catat riwayat."""
    enforce_rate_limit(
        bucket="detect_mobile",
        subject=current_user["id"],
        limit=30,
        window_seconds=60,
    )

    start = time.perf_counter()
    raw_bytes, width, height = await validate_and_read_image(file)

    try:
        detections, plate_numbers, helmet_status = detector_service.detect(raw_bytes)
    except ValueError as exc:
        logger.warning("Input gambar ditolak pada /api/v1/detect: %s", exc)
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Gambar tidak dapat diproses. Pastikan file merupakan gambar valid.",
        ) from exc
    except Exception as exc:
        logger.exception("Kesalahan inferensi pada /api/v1/detect: %s", exc)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Terjadi kesalahan internal saat memproses gambar.",
        ) from exc

    if detector_service.model_source.startswith("fallback:"):
        response.headers["X-Model-Fallback"] = "true"

    elapsed_ms = round((time.perf_counter() - start) * 1000.0, 2)
    summary = _summarize_detections(detections, plate_numbers, helmet_status)
    record_id = str(uuid.uuid4())
    image_filename = _save_detection_image(raw_bytes)
    image_url = f"/api/v1/history/{record_id}/image"

    effective_location = location.strip() or current_user.get("location", "")
    record = create_detection_record(
        record_id=record_id,
        user_id=current_user["id"],
        source="mobile",
        image_url=image_url,
        image_filename=image_filename,
        image_width=width,
        image_height=height,
        helmet_status=helmet_status,
        helmet_detected=summary["helmet_detected"],
        rider_count=summary["rider_count"],
        helmet_count=summary["helmet_count"],
        without_helmet_count=summary["without_helmet_count"],
        violations_count=summary["violations_count"],
        helmet_confidence=summary["helmet_confidence"],
        plate_number=summary["plate_number"],
        plate_region=summary["plate_region"],
        plate_confidence=summary["plate_confidence"],
        plate_numbers=summary["plate_numbers"],
        boxes=[d.model_dump() for d in detections],
        location=effective_location,
        notes=notes,
        processing_time_ms=elapsed_ms,
    )

    return DetectResponse(
        status="success",
        id=record["id"],
        image_url=image_url,
        image_width=width,
        image_height=height,
        detections=detections,
        boxes=detections,
        plate_numbers=summary["plate_numbers"],
        plate_number=summary["plate_number"],
        plate_region=summary["plate_region"],
        helmet_status=helmet_status,
        helmet_detected=summary["helmet_detected"],
        rider_count=summary["rider_count"],
        helmet_count=summary["helmet_count"],
        without_helmet_count=summary["without_helmet_count"],
        violations_count=summary["violations_count"],
        helmet_confidence=summary["helmet_confidence"],
        plate_confidence=summary["plate_confidence"],
        location=effective_location,
        notes=notes.strip(),
        created_at=record["created_at"],
        processing_time_ms=elapsed_ms,
    )
