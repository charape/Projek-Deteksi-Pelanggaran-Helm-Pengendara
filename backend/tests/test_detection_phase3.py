"""Unit & integration tests Fase 3: asosiasi rider-helm-plat, OCR TNKB, non-blocking, & /health degraded."""

import asyncio
import io
import os
import time
from unittest.mock import patch

import httpx
from fastapi.testclient import TestClient
from PIL import Image

os.environ.setdefault("API_KEY", "test-api-key-untuk-ci-dan-unit-test-123456")
os.environ.setdefault("JWT_SECRET_KEY", "test-jwt-secret-key-panjang-minimal-32-karakter-aman")

from app.association import associate_riders  # noqa: E402
from app.config import settings  # noqa: E402
from app.main import app, detector_service  # noqa: E402
from app.ocr import normalize_and_validate_tnkb, sort_ocr_results_reading_order  # noqa: E402
from app.plate_region import get_plate_region  # noqa: E402
from app.rate_limit import rate_limiter  # noqa: E402
from app.schemas import BoundingBox, DetectionItem  # noqa: E402

client = TestClient(app)


def _dummy_jpeg() -> bytes:
    img = Image.new("RGB", (640, 480), color=(90, 120, 150))
    buf = io.BytesIO()
    img.save(buf, format="JPEG")
    return buf.getvalue()


def test_tandem_riders_prioritizes_violating_rider_plate() -> None:
    """Skenario dua pengendara (satu patuh + satu melanggar): plat pelanggar harus dipilih."""
    detections = [
        # Rider 1 (kiri): pakai helm, plat B 1111 PAT
        DetectionItem(label="rider", confidence=0.95, bbox=BoundingBox(x1=40, y1=50, x2=220, y2=400)),
        DetectionItem(label="with_helmet", confidence=0.94, bbox=BoundingBox(x1=95, y1=60, x2=165, y2=140)),
        DetectionItem(
            label="number_plate",
            confidence=0.90,
            bbox=BoundingBox(x1=95, y1=350, x2=175, y2=395),
            plate_text="B 1111 PAT",
        ),
        # Rider 2 (kanan): tanpa helm (pelanggar), plat N 9999 PEL
        DetectionItem(label="rider", confidence=0.93, bbox=BoundingBox(x1=350, y1=60, x2=540, y2=410)),
        DetectionItem(label="without_helmet", confidence=0.92, bbox=BoundingBox(x1=410, y1=70, x2=480, y2=150)),
        DetectionItem(
            label="number_plate",
            confidence=0.89,
            bbox=BoundingBox(x1=410, y1=360, x2=495, y2=405),
            plate_text="N 9999 PEL",
        ),
    ]
    ocr_meta = {
        2: {"ocr_confidence": 0.91, "valid": True},
        5: {"ocr_confidence": 0.88, "valid": True},
    }

    riders, status_str, primary_plate, primary_region, violations = associate_riders(detections, ocr_meta)
    assert len(riders) == 2
    assert violations == 1
    assert status_str == "without_helmet"
    assert primary_plate == "N 9999 PEL"
    assert "Malang" in primary_region


def test_ocr_normalization_and_position_correction() -> None:
    # Koreksi karakter ambigu berbasis posisi: huruf '0'->'O', angka 'O/I/B/S'->'0/1/8/5'
    text, valid = normalize_and_validate_tnkb("B 1O85 XYZ")
    assert text == "B 1085 XYZ"
    assert valid is True

    text2, valid2 = normalize_and_validate_tnkb("0K 1234 A8")
    assert text2 == "OK 1234 AB"
    assert valid2 is True

    bad_text, bad_valid = normalize_and_validate_tnkb("TIDAK JELAS 123456")
    assert bad_valid is False
    assert bad_text == "TIDAK JELAS 123456"

    # Urutan baris (y) lalu kolom (x), buang token confidence < 0.30
    raw_easyocr = [
        ([[10, 50], [80, 50], [80, 80], [10, 80]], "08 27", 0.70),
        ([[80, 10], [160, 10], [160, 40], [80, 40]], "1234", 0.92),
        ([[10, 10], [60, 10], [60, 40], [10, 40]], "N", 0.95),
        ([[170, 10], [230, 10], [230, 40], [170, 40]], "ABC", 0.88),
        ([[240, 10], [260, 10], [260, 40], [240, 40]], "Z", 0.15),  # di bawah 0.30
    ]
    ordered = sort_ocr_results_reading_order(raw_easyocr)
    tokens = [t for t, _ in ordered]
    assert tokens == ["N", "1234", "ABC", "08 27"]


def test_tnkb_region_unknown_two_letter_does_not_fallback_to_single_letter() -> None:
    assert get_plate_region("BZ 1234 XY") == "Wilayah Tidak Diketahui"
    assert get_plate_region("B 1234 XY") == "DKI Jakarta, Depok, Bekasi, Tangerang"
    assert get_plate_region("N 4567 AB") == "Malang Raya, Pasuruan, Probolinggo, Lumajang"
    assert get_plate_region("DK 8899 AA") == "Bali"


def test_health_degraded_and_fallback_header(monkeypatch) -> None:
    monkeypatch.setattr(detector_service, "model_source", "fallback:yolo11n.pt")
    monkeypatch.setattr(detector_service, "_model", object())

    health = client.get("/health")
    assert health.status_code == 200
    body = health.json()
    assert body["status"] == "degraded"
    assert body["using_fallback_model"] is True

    rate_limiter.reset()
    with patch("app.main.detector_service.detect", return_value=([], [], "unknown")):
        det = client.post(
            "/detect",
            headers={"X-API-Key": settings.api_key},
            files={"file": ("test.jpg", _dummy_jpeg(), "image/jpeg")},
        )
    assert det.status_code == 200
    assert det.headers.get("x-model-fallback") == "true"


def test_concurrent_detect_requests_do_not_block_event_loop() -> None:
    rate_limiter.reset()

    def slow_detect(_bytes: bytes):
        time.sleep(0.15)
        return ([], [], "unknown")

    async def _run_two() -> None:
        transport = httpx.ASGITransport(app=app)
        async with httpx.AsyncClient(transport=transport, base_url="http://test") as ac:
            img = _dummy_jpeg()
            t0 = time.perf_counter()
            r1, r2 = await asyncio.gather(
                ac.post("/detect", headers={"X-API-Key": settings.api_key}, files={"file": ("a.jpg", img, "image/jpeg")}),
                ac.post("/detect", headers={"X-API-Key": settings.api_key}, files={"file": ("b.jpg", img, "image/jpeg")}),
            )
            elapsed = time.perf_counter() - t0
            assert r1.status_code == 200
            assert r2.status_code == 200
            assert elapsed < 0.8

    with patch("app.main.detector_service.detect", side_effect=slow_detect):
        asyncio.run(_run_two())
