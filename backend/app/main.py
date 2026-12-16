"""Entrypoint FastAPI untuk Backend Deteksi Pelanggar Helm & Plat Nomor."""

import io
import logging
import threading
import time
import uuid
from contextlib import asynccontextmanager
from typing import Any, Dict, List, Optional, Tuple

from fastapi import Depends, FastAPI, File, Form, HTTPException, Response, UploadFile, status
from fastapi.concurrency import run_in_threadpool
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from PIL import Image

from .association import associate_riders, compute_detailed_counts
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
from .schemas import DetectResponse, DetectionItem, HealthResponse, RiderSummary
from .security import validate_and_read_image, verify_api_key

logger = logging.getLogger(__name__)

# Validasi konfigurasi keamanan & inisialisasi SQLite sebelum mount StaticFiles
validate_security_settings(settings)
init_db()

ocr_service = PlateOCRService(languages=settings.ocr_language_list)
detector_service = HelmetPlateDetector(ocr_service=ocr_service)
_inference_semaphore = threading.Semaphore(max(1, settings.max_concurrent_inferences))


@asynccontextmanager
async def lifespan(_: FastAPI):
    cleanup_expired_detections(settings.detection_retention_days)
    # Muat model YOLO & EasyOCR saat startup agar permintaan pertama tidak lambat
    try:
        await run_in_threadpool(detector_service.load)
        await run_in_threadpool(ocr_service.load)
    except Exception as exc:
        logger.warning("Gagal memuat model saat startup (akan dimuat lazy): %s", exc)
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


def _run_detection_bounded(raw_bytes: bytes) -> Tuple[List[DetectionItem], List[str], str, Dict[int, Dict[str, object]]]:
    with _inference_semaphore:
        detections, plate_numbers, helmet_status = detector_service.detect(raw_bytes)
        ocr_meta = dict(getattr(detector_service, "last_ocr_meta", {}) or {})
        return detections, plate_numbers, helmet_status, ocr_meta


def _summarize_detections(
    detections: List[DetectionItem],
    plate_numbers: List[str],
    helmet_status: str,
    ocr_meta: Optional[Dict[int, Dict[str, object]]] = None,
) -> Dict[str, Any]:
    riders, assoc_status, assoc_plate, assoc_region, assoc_violations = associate_riders(
        detections,
        ocr_meta,
    )

    counts = compute_detailed_counts(detections, riders)
    rider_count = counts["rider_count"]
    helmet_boxes = [d for d in detections if d.label == "with_helmet"]
    no_helmet_boxes = [d for d in detections if d.label == "without_helmet"]
    plate_boxes = [d for d in detections if d.label == "number_plate"]

    helmet_count = counts["helmet_count"]
    without_helmet_count = counts["without_helmet_count"]

    effective_status = assoc_status if riders else helmet_status
    helmet_detected = effective_status == "with_helmet"
    helmet_conf_candidates = [d.confidence for d in (helmet_boxes + no_helmet_boxes)]
    helmet_confidence = round(max(helmet_conf_candidates), 4) if helmet_conf_candidates else 0.0
    plate_confidence = round(max((d.confidence for d in plate_boxes), default=0.0), 4)

    normalized_plates = [normalize_plate_number(p) for p in plate_numbers if normalize_plate_number(p)]
    primary_plate = assoc_plate or (normalized_plates[0] if normalized_plates else "")
    plate_region = assoc_region or (get_plate_region(primary_plate) if primary_plate else "")

    return {
        "riders": riders,
        "helmet_status": effective_status,
        "rider_count": rider_count,
        "vehicle_count": counts["vehicle_count"],
        "is_pillion": counts["is_pillion"],
        "pillion_count": counts["pillion_count"],
        "helmet_count": helmet_count,
        "without_helmet_count": without_helmet_count,
        "plate_count": counts["plate_count"],
        "mirror_count": counts["mirror_count"],
        "mirror_status": counts["mirror_status"],
        "violations_count": assoc_violations,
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


async def _execute_detection_pipeline(
    *,
    file: UploadFile,
    response: Response,
    endpoint_label: str,
) -> Tuple[bytes, int, int, Dict[str, Any], List[DetectionItem], float]:
    """Alur bersama validasi gambar, inferensi non-blocking, dan ringkasan asosiasi."""
    start = time.perf_counter()
    raw_bytes, width, height = await validate_and_read_image(file)

    try:
        detections, plate_numbers, helmet_status, ocr_meta = await run_in_threadpool(
            _run_detection_bounded,
            raw_bytes,
        )
    except ValueError as exc:
        logger.warning("Input gambar ditolak pada %s: %s", endpoint_label, exc)
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Gambar tidak dapat diproses. Pastikan file merupakan gambar valid.",
        ) from exc
    except Exception as exc:
        logger.exception("Kesalahan inferensi pada %s: %s", endpoint_label, exc)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Terjadi kesalahan internal saat memproses gambar.",
        ) from exc

    if detector_service.using_fallback_model:
        response.headers["X-Model-Fallback"] = "true"

    elapsed_ms = round((time.perf_counter() - start) * 1000.0, 2)
    summary = _summarize_detections(detections, plate_numbers, helmet_status, ocr_meta)
    return raw_bytes, width, height, summary, detections, elapsed_ms


@app.get("/health", response_model=HealthResponse, tags=["System"])
def health_check() -> HealthResponse:
    """Cek status kesiapan server, model YOLO, dan OCR."""
    using_fallback = detector_service.using_fallback_model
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

    _, width, height, summary, detections, elapsed_ms = await _execute_detection_pipeline(
        file=file,
        response=response,
        endpoint_label="/detect",
    )

    return DetectResponse(
        status="success",
        image_width=width,
        image_height=height,
        detections=detections,
        boxes=detections,
        riders=summary["riders"],
        violations_count=summary["violations_count"],
        plate_numbers=summary["plate_numbers"],
        plate_number=summary["plate_number"],
        plate_region=summary["plate_region"],
        helmet_status=summary["helmet_status"],
        helmet_detected=summary["helmet_detected"],
        rider_count=summary["rider_count"],
        vehicle_count=summary["vehicle_count"],
        is_pillion=summary["is_pillion"],
        pillion_count=summary["pillion_count"],
        helmet_count=summary["helmet_count"],
        without_helmet_count=summary["without_helmet_count"],
        plate_count=summary["plate_count"],
        mirror_count=summary["mirror_count"],
        mirror_status=summary["mirror_status"],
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
    response: Response,
    file: UploadFile = File(..., description="Foto pengendara dari kamera atau galeri HP"),
    location: str = Form(default="", description="Lokasi atau pos tugas pemeriksaan"),
    notes: str = Form(default="", description="Catatan tambahan pemeriksaan"),
    source: str = Form(default="mobile", description="Sumber pemeriksaan: mobile | telegram"),
    current_user: Dict[str, Any] = Depends(get_current_user),
) -> DetectResponse:
    """Endpoint utama aplikasi mobile: jalankan YOLOv11 + OCR, simpan foto privat, dan catat riwayat."""
    enforce_rate_limit(
        bucket="detect_mobile",
        subject=current_user["id"],
        limit=30,
        window_seconds=60,
    )

    raw_bytes, width, height, summary, detections, elapsed_ms = await _execute_detection_pipeline(
        file=file,
        response=response,
        endpoint_label="/api/v1/detect",
    )

    record_id = str(uuid.uuid4())
    image_filename = _save_detection_image(raw_bytes)
    image_url = f"/api/v1/history/{record_id}/image"
    riders_serialized = [
        r.model_dump() if isinstance(r, RiderSummary) else r for r in summary["riders"]
    ]

    effective_location = location.strip() or current_user.get("location", "")
    clean_source = source.strip().lower() if source.strip().lower() in ("mobile", "telegram") else "mobile"
    record = create_detection_record(
        record_id=record_id,
        user_id=current_user["id"],
        source=clean_source,
        image_url=image_url,
        image_filename=image_filename,
        image_width=width,
        image_height=height,
        helmet_status=summary["helmet_status"],
        helmet_detected=summary["helmet_detected"],
        rider_count=summary["rider_count"],
        vehicle_count=summary["vehicle_count"],
        is_pillion=summary["is_pillion"],
        pillion_count=summary["pillion_count"],
        helmet_count=summary["helmet_count"],
        without_helmet_count=summary["without_helmet_count"],
        plate_count=summary["plate_count"],
        mirror_count=summary["mirror_count"],
        mirror_status=summary["mirror_status"],
        violations_count=summary["violations_count"],
        helmet_confidence=summary["helmet_confidence"],
        plate_number=summary["plate_number"],
        plate_region=summary["plate_region"],
        plate_confidence=summary["plate_confidence"],
        plate_numbers=summary["plate_numbers"],
        boxes=[d.model_dump() for d in detections],
        riders=riders_serialized,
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
        riders=summary["riders"],
        violations_count=summary["violations_count"],
        plate_numbers=summary["plate_numbers"],
        plate_number=summary["plate_number"],
        plate_region=summary["plate_region"],
        helmet_status=summary["helmet_status"],
        helmet_detected=summary["helmet_detected"],
        rider_count=summary["rider_count"],
        vehicle_count=summary["vehicle_count"],
        is_pillion=summary["is_pillion"],
        pillion_count=summary["pillion_count"],
        helmet_count=summary["helmet_count"],
        without_helmet_count=summary["without_helmet_count"],
        plate_count=summary["plate_count"],
        mirror_count=summary["mirror_count"],
        mirror_status=summary["mirror_status"],
        helmet_confidence=summary["helmet_confidence"],
        plate_confidence=summary["plate_confidence"],
        location=effective_location,
        notes=notes.strip(),
        created_at=record["created_at"],
        processing_time_ms=elapsed_ms,
    )
