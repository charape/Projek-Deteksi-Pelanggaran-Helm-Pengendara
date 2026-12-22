"""Unit tests Fase 10: ambang netral, tie-break netral, filter pejalan kaki, spion CLAHE, OCR deskew."""

import os
import sys
from pathlib import Path

import cv2
import numpy as np

os.environ.setdefault("API_KEY", "test-api-key-fase10-2026")
os.environ.setdefault("JWT_SECRET_KEY", "test-jwt-secret-key-fase10-minimal-32-chars-aman")

BACKEND_DIR = Path(__file__).resolve().parent.parent
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from app.config import Settings, settings  # noqa: E402
from app.detector import (  # noqa: E402
    detect_rearview_mirrors,
    filter_and_dedup_detections,
    verify_open_face_helmet_crop,
)
from app.ocr import PlateOCRService  # noqa: E402
from app.schemas import BoundingBox, DetectionItem  # noqa: E402


def test_thresholds_and_imgsz_are_neutral_and_high_res():
    defaults = Settings(
        api_key="kunci-aman-unik-12345",
        jwt_secret_key="x" * 36,
        _env_file=None,
    )
    assert defaults.helmet_min_conf == defaults.without_helmet_min_conf == 0.40
    assert defaults.inference_imgsz >= 640
    assert defaults.enable_open_face_helmet_override is False
    assert settings.helmet_min_conf == settings.without_helmet_min_conf == 0.40


def test_head_tie_break_is_neutral_without_helmet_bias():
    """Ketika confidence without_helmet lebih tinggi dari with_helmet, without_helmet wajib menang."""
    raw = [
        DetectionItem(
            label="with_helmet",
            confidence=0.62,
            bbox=BoundingBox(x1=200, y1=50, x2=270, y2=120),
        ),
        DetectionItem(
            label="without_helmet",
            confidence=0.66,
            bbox=BoundingBox(x1=202, y1=51, x2=269, y2=119),
        ),
    ]
    cleaned = filter_and_dedup_detections(raw)
    assert len(cleaned) == 1
    assert cleaned[0].label == "without_helmet"


def test_pedestrian_extreme_upright_geometry_rejected_without_motorcycle():
    """Geometri pejalan kaki ramping tegak (seperti Bukti 1: 42.5x158.7 px, h/w=3.73) ditolak."""
    raw = [
        DetectionItem(
            label="rider",
            confidence=0.69,
            bbox=BoundingBox(x1=0, y1=108, x2=42.5, y2=267),
        ),
        DetectionItem(
            label="rider",
            confidence=0.90,
            bbox=BoundingBox(x1=78, y1=116, x2=158, y2=294),
        ),
    ]
    cleaned = filter_and_dedup_detections(raw)
    riders = [d for d in cleaned if d.label == "rider"]
    assert len(riders) == 1
    assert riders[0].bbox.x1 == 78


def test_rider_verified_against_motorcycle_class_when_present():
    """Saat kelas motorcycle tersedia, hanya rider di atas motorcycle yang dipertahankan."""
    raw = [
        DetectionItem(
            label="motorcycle",
            confidence=0.88,
            bbox=BoundingBox(x1=120, y1=180, x2=260, y2=360),
        ),
        # Rider di atas motor -> valid
        DetectionItem(
            label="rider",
            confidence=0.85,
            bbox=BoundingBox(x1=140, y1=90, x2=240, y2=320),
        ),
        # Pejalan kaki jauh dari motor -> ditolak
        DetectionItem(
            label="rider",
            confidence=0.82,
            bbox=BoundingBox(x1=10, y1=100, x2=90, y2=320),
        ),
    ]
    cleaned = filter_and_dedup_detections(raw)
    riders = [d for d in cleaned if d.label == "rider"]
    assert len(riders) == 1
    assert riders[0].bbox.x1 == 140


def test_verify_open_face_rejects_matte_non_glossy_headwear():
    """Topi/penutup kepala matte tanpa kilau spekular tidak boleh diubah ke with_helmet."""
    img = np.zeros((160, 120, 3), dtype=np.uint8)
    # Mahkota abu-abu matte seragam (tanpa kilau spekular)
    img[10:65, 15:105] = (120, 120, 120)
    # Garis tegas batas dahi
    img[55:62, 15:105] = (20, 20, 20)
    # Wajah skin-tone BGR yang masuk rentang YCrCb
    img[65:140, 25:95] = (125, 160, 210)
    det = DetectionItem(
        label="without_helmet",
        confidence=0.60,
        bbox=BoundingBox(x1=20, y1=25, x2=100, y2=135),
    )
    assert verify_open_face_helmet_crop(img, det) is False


def test_detect_rearview_mirrors_handles_smaller_darker_rider_box():
    """Rider 60x85 px dengan latar gelap sedang (sebelumnya dilewati) kini diproses CLAHE."""
    img = np.full((120, 120, 3), 70, dtype=np.uint8)
    # Batok spion kiri gelap solid di dalam zona setang rider
    cv2.ellipse(img, (26, 48), (6, 5), 0, 0, 360, (12, 12, 12), -1)
    rider = DetectionItem(
        label="rider",
        confidence=0.90,
        bbox=BoundingBox(x1=20, y1=15, x2=80, y2=100),
    )
    mirrors = detect_rearview_mirrors(img, [rider])
    assert len(mirrors) >= 1
    assert all(m.label == "spion" for m in mirrors)


def test_ocr_preprocess_upscales_and_deskews_safely():
    small_plate = np.full((18, 60, 3), 240, dtype=np.uint8)
    cv2.putText(small_plate, "B1234", (3, 14), cv2.FONT_HERSHEY_SIMPLEX, 0.45, (10, 10, 10), 1)
    out = PlateOCRService.preprocess(small_plate)
    assert out.ndim == 2
    assert out.shape[1] >= 320
    assert out.shape[0] >= 64
