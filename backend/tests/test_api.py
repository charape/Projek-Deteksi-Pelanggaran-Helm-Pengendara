"""Unit & API tests untuk FastAPI backend (kompatibilitas Telegram/API Key + API v1 Mobile)."""

import io
import os
from pathlib import Path
from unittest.mock import patch

import pytest
from fastapi.testclient import TestClient
from PIL import Image

os.environ.setdefault("API_KEY", "test-api-key-untuk-ci-dan-unit-test-123456")
os.environ.setdefault("JWT_SECRET_KEY", "test-jwt-secret-key-panjang-minimal-32-karakter-aman")

from app.config import Settings, settings, validate_security_settings  # noqa: E402
from app.database import init_db  # noqa: E402
from app.main import app  # noqa: E402
from app.schemas import BoundingBox, DetectionItem  # noqa: E402

client = TestClient(app)


def _create_dummy_jpeg_bytes() -> bytes:
    img = Image.new("RGB", (640, 480), color=(120, 150, 200))
    buf = io.BytesIO()
    img.save(buf, format="JPEG")
    return buf.getvalue()


@pytest.fixture
def isolated_storage(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Path:
    db_file = tmp_path / "test_app.db"
    uploads_dir = tmp_path / "uploads"
    monkeypatch.setattr(settings, "database_path", str(db_file))
    monkeypatch.setattr(settings, "uploads_dir", str(uploads_dir))
    init_db()
    return tmp_path


def test_health_endpoint() -> None:
    resp = client.get("/health")
    assert resp.status_code == 200
    data = resp.json()
    assert data["status"] == "ok"


def test_security_settings_reject_placeholders_and_short_jwt() -> None:
    bad_api = Settings(api_key="rahasia-deteksi-helm-2026", jwt_secret_key="a" * 40, _env_file=None)
    with pytest.raises(RuntimeError, match="API_KEY"):
        validate_security_settings(bad_api)

    short_jwt = Settings(api_key="kunci-aman-unik-12345", jwt_secret_key="terlalu-pendek", _env_file=None)
    with pytest.raises(RuntimeError, match="JWT_SECRET_KEY"):
        validate_security_settings(short_jwt)

    ok_cfg = Settings(api_key="kunci-aman-unik-12345", jwt_secret_key="x" * 36, _env_file=None)
    validate_security_settings(ok_cfg)


def test_detect_requires_valid_api_key() -> None:
    img_bytes = _create_dummy_jpeg_bytes()
    resp = client.post(
        "/detect",
        files={"file": ("test.jpg", img_bytes, "image/jpeg")},
    )
    assert resp.status_code == 401


def test_detect_rejects_invalid_file_extension() -> None:
    resp = client.post(
        "/detect",
        headers={"X-API-Key": settings.api_key},
        files={"file": ("test.txt", b"bukan gambar", "text/plain")},
    )
    assert resp.status_code == 400


def test_detect_success_with_mocked_detector() -> None:
    mock_detections = [
        DetectionItem(
            label="without_helmet",
            confidence=0.92,
            bbox=BoundingBox(x1=100, y1=50, x2=220, y2=180),
            plate_text=None,
        ),
        DetectionItem(
            label="number_plate",
            confidence=0.89,
            bbox=BoundingBox(x1=250, y1=320, x2=390, y2=370),
            plate_text="B 1234 XYZ",
        ),
    ]
    img_bytes = _create_dummy_jpeg_bytes()

    with patch(
        "app.main.detector_service.detect",
        return_value=(mock_detections, ["B 1234 XYZ"], "without_helmet"),
    ):
        resp = client.post(
            "/detect",
            headers={"X-API-Key": settings.api_key},
            files={"file": ("rider.jpg", img_bytes, "image/jpeg")},
        )

    assert resp.status_code == 200
    body = resp.json()
    assert body["status"] == "success"
    assert body["image_width"] == 640
    assert body["image_height"] == 480
    assert body["helmet_status"] == "without_helmet"
    assert body["plate_numbers"] == ["B 1234 XYZ"]
    assert body["plate_number"] == "B 1234 XYZ"
    assert "DKI Jakarta" in body["plate_region"]
    assert len(body["detections"]) == 2


def test_mobile_auth_profile_detect_history_flow(isolated_storage: Path) -> None:
    # 1. Register petugas baru
    reg_resp = client.post(
        "/api/v1/auth/register",
        json={
            "name": "Budi Santoso",
            "nip": "199001012020121001",
            "phone": "081234567890",
            "email": "budi@petugas.id",
            "location": "Pos Simpang Lima",
            "password": "password123",
        },
    )
    assert reg_resp.status_code == 201
    reg_body = reg_resp.json()
    token = reg_body["access_token"]
    assert reg_body["user"]["name"] == "Budi Santoso"
    auth_headers = {"Authorization": f"Bearer {token}"}

    # 2. Login ulang dengan email & kata sandi
    login_resp = client.post(
        "/api/v1/auth/login",
        json={"email": "budi@petugas.id", "password": "password123"},
    )
    assert login_resp.status_code == 200
    assert login_resp.json()["user"]["email"] == "budi@petugas.id"

    # 3. Lihat & ubah profil + unggah avatar
    prof_resp = client.get("/api/v1/profile", headers=auth_headers)
    assert prof_resp.status_code == 200
    assert prof_resp.json()["location"] == "Pos Simpang Lima"

    upd_resp = client.put(
        "/api/v1/profile",
        headers=auth_headers,
        json={"role": "Koordinator Lapangan", "location": "Pos Gerbang Utama"},
    )
    assert upd_resp.status_code == 200
    assert upd_resp.json()["role"] == "Koordinator Lapangan"
    assert upd_resp.json()["location"] == "Pos Gerbang Utama"

    avatar_resp = client.post(
        "/api/v1/profile/avatar",
        headers=auth_headers,
        files={"file": ("avatar.jpg", _create_dummy_jpeg_bytes(), "image/jpeg")},
    )
    assert avatar_resp.status_code == 200
    assert avatar_resp.json()["avatar_url"].startswith("/uploads/avatars/")

    # 4. Deteksi mobile terautentikasi
    mock_detections = [
        DetectionItem(
            label="rider",
            confidence=0.96,
            bbox=BoundingBox(x1=50, y1=40, x2=420, y2=450),
        ),
        DetectionItem(
            label="without_helmet",
            confidence=0.93,
            bbox=BoundingBox(x1=150, y1=50, x2=240, y2=140),
        ),
        DetectionItem(
            label="number_plate",
            confidence=0.90,
            bbox=BoundingBox(x1=180, y1=320, x2=310, y2=370),
            plate_text="N 4567 ABC",
        ),
    ]
    with patch(
        "app.main.detector_service.detect",
        return_value=(mock_detections, ["N 4567 ABC"], "without_helmet"),
    ):
        det_resp = client.post(
            "/api/v1/detect",
            headers=auth_headers,
            files={"file": ("capture.jpg", _create_dummy_jpeg_bytes(), "image/jpeg")},
            data={"location": "Pos Gerbang Utama"},
        )
    assert det_resp.status_code == 200
    det_body = det_resp.json()
    record_id = det_body["id"]
    assert record_id
    assert det_body["plate_number"] == "N 4567 ABC"
    assert "Malang" in det_body["plate_region"]
    assert det_body["rider_count"] == 1
    assert det_body["without_helmet_count"] == 1

    # 5. Cek statistik & riwayat + koreksi plat + hapus
    stats_resp = client.get("/api/v1/stats/summary", headers=auth_headers)
    assert stats_resp.status_code == 200
    assert stats_resp.json()["total_inspections"] == 1
    assert stats_resp.json()["violation_count"] == 1

    hist_resp = client.get("/api/v1/history?status=pelanggaran&search=N%204567", headers=auth_headers)
    assert hist_resp.status_code == 200
    assert hist_resp.json()["total"] == 1

    patch_resp = client.patch(
        f"/api/v1/history/{record_id}",
        headers=auth_headers,
        json={"plate_number": "L 9999 ZZ"},
    )
    assert patch_resp.status_code == 200
    assert patch_resp.json()["plate_number"] == "L 9999 ZZ"
    assert patch_resp.json()["plate_region"] == "Surabaya"

    del_resp = client.delete(f"/api/v1/history/{record_id}", headers=auth_headers)
    assert del_resp.status_code == 200
    assert del_resp.json()["status"] == "deleted"


def test_google_auth_links_or_creates_user(isolated_storage: Path) -> None:
    fake_google_claims = {
        "sub": "google-sub-12345",
        "email": "petugas.google@gmail.com",
        "name": "Petugas Google",
        "picture": "https://example.com/photo.jpg",
    }
    with patch("app.routers.auth.verify_google_id_token", return_value=fake_google_claims):
        resp = client.post("/api/v1/auth/google", json={"id_token": "dummy-valid-token-string"})

    assert resp.status_code == 200
    body = resp.json()
    assert body["user"]["email"] == "petugas.google@gmail.com"
    assert body["user"]["auth_provider"] == "google"
    assert body["user"]["avatar_url"] == "https://example.com/photo.jpg"


def test_telegram_link_flow_and_one_time_otp(isolated_storage: Path) -> None:
    reg_resp = client.post(
        "/api/v1/auth/register",
        json={
            "name": "Petugas Telegram",
            "email": "tg@cekhelm.id",
            "password": "Password123!",
            "location": "Pos Simpang Lima",
        },
    )
    assert reg_resp.status_code == 201
    token = reg_resp.json()["access_token"]

    code_resp = client.post(
        "/api/v1/telegram/link-code",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert code_resp.status_code == 200
    code = code_resp.json()["code"]
    assert len(code) == 6
    assert code.isdigit()

    link_resp = client.post(
        "/api/v1/telegram/link",
        headers={"X-API-Key": settings.api_key},
        json={"chat_id": "99887766", "code": code},
    )
    assert link_resp.status_code == 200
    link_body = link_resp.json()
    assert link_body["status"] == "linked"
    assert link_body["user"]["email"] == "tg@cekhelm.id"
    assert link_body["access_token"]

    # Kode OTP tidak bisa dipakai dua kali
    reuse_resp = client.post(
        "/api/v1/telegram/link",
        headers={"X-API-Key": settings.api_key},
        json={"chat_id": "99887766", "code": code},
    )
    assert reuse_resp.status_code == 400

    me_resp = client.get(
        "/api/v1/telegram/me/99887766",
        headers={"X-API-Key": settings.api_key},
    )
    assert me_resp.status_code == 200
    assert me_resp.json()["user"]["email"] == "tg@cekhelm.id"
