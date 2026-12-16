"""Entrypoint FastAPI untuk Backend Deteksi Pelanggar Helm & Plat Nomor."""

import io
import time
import uuid
from typing import Any, Dict, List, Tuple

from fastapi import Depends, FastAPI, File, Form, HTTPException, UploadFile, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from PIL import Image

from .auth_utils import get_current_user
from .config import settings, validate_security_settings
from .database import create_detection_record, init_db
from .detector import HelmetPlateDetector
from .ocr import PlateOCRService
from .plate_region import get_plate_region, normalize_plate_number
from .routers import auth as auth_router
from .routers import history as history_router
from .routers import profile as profile_router
from .routers import telegram as telegram_router
from .schemas import DetectResponse, DetectionItem, HealthResponse
from .security import validate_and_read_image, verify_api_key

# Validasi konfigurasi keamanan & inisialisasi SQLite sebelum mount StaticFiles
validate_security_settings(settings)
init_db()

app = FastAPI(
    title="API Deteksi Pelanggar Helm & Plat Nomor",
    description="Backend terpusat (YOLOv11 + OCR) untuk Aplikasi Mobile Flutter dan Bot Telegram.",
    version="2.0.0",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.mount("/uploads", StaticFiles(directory=str(settings.uploads_path)), name="uploads")

app.include_router(auth_router.router)
app.include_router(profile_router.router)
app.include_router(history_router.router)
app.include_router(telegram_router.router)

ocr_service = PlateOCRService(languages=settings.ocr_language_list)
detector_service = HelmetPlateDetector(ocr_service=ocr_service)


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
    return f"/uploads/detections/{filename}"


@app.get("/health", response_model=HealthResponse, tags=["System"])
def health_check() -> HealthResponse:
    """Cek status kesiapan server, model YOLO, dan OCR."""
    return HealthResponse(
        status="ok",
        model_loaded=detector_service.is_loaded,
        model_source=detector_service.model_source,
        ocr_loaded=ocr_service.is_loaded,
    )


@app.post(
    "/detect",
    response_model=DetectResponse,
    dependencies=[Depends(verify_api_key)],
    tags=["Detection"],
)
async def detect_helmet_and_plate(
    file: UploadFile = File(..., description="File gambar pengendara motor (JPG/PNG/WEBP)"),
) -> DetectResponse:
    """Endpoint kompatibilitas untuk Bot Telegram & API Key: jalankan YOLOv11 + OCR."""
    start = time.perf_counter()
    raw_bytes, width, height = await validate_and_read_image(file)

    try:
        detections, plate_numbers, helmet_status = detector_service.detect(raw_bytes)
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(exc),
        ) from exc
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Terjadi kesalahan saat memproses gambar: {exc}",
        ) from exc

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
    file: UploadFile = File(..., description="Foto pengendara dari kamera atau galeri HP"),
    location: str = Form(default="", description="Lokasi atau pos tugas pemeriksaan"),
    notes: str = Form(default="", description="Catatan tambahan pemeriksaan"),
    current_user: Dict[str, Any] = Depends(get_current_user),
) -> DetectResponse:
    """Endpoint utama aplikasi mobile: jalankan YOLOv11 + OCR, simpan foto, dan catat ke riwayat."""
    start = time.perf_counter()
    raw_bytes, width, height = await validate_and_read_image(file)

    try:
        detections, plate_numbers, helmet_status = detector_service.detect(raw_bytes)
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(exc),
        ) from exc
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Terjadi kesalahan saat memproses gambar: {exc}",
        ) from exc

    elapsed_ms = round((time.perf_counter() - start) * 1000.0, 2)
    summary = _summarize_detections(detections, plate_numbers, helmet_status)
    image_url = _save_detection_image(raw_bytes)

    effective_location = location.strip() or current_user.get("location", "")
    record = create_detection_record(
        user_id=current_user["id"],
        source="mobile",
        image_url=image_url,
        image_width=width,
        image_height=height,
        helmet_status=helmet_status,
        helmet_detected=summary["helmet_detected"],
        rider_count=summary["rider_count"],
        helmet_count=summary["helmet_count"],
        without_helmet_count=summary["without_helmet_count"],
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
        helmet_confidence=summary["helmet_confidence"],
        plate_confidence=summary["plate_confidence"],
        location=effective_location,
        notes=notes.strip(),
        created_at=record["created_at"],
        processing_time_ms=elapsed_ms,
    )
