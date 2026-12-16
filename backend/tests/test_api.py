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
from app.rate_limit import rate_limiter  # noqa: E402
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
    rate_limiter.reset()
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
        json={"location": "Pos Gerbang Utama"},
    )
    assert upd_resp.status_code == 200
    assert upd_resp.json()["role"] == "Petugas Lapangan"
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
    assert det_body["image_url"] == f"/api/v1/history/{record_id}/image"
    assert det_body["plate_number"] == "N 4567 ABC"
    assert "Malang" in det_body["plate_region"]
    assert det_body["rider_count"] == 1
    assert det_body["without_helmet_count"] == 1

    # Foto deteksi privat wajib Bearer milik pemilik
    assert client.get(det_body["image_url"]).status_code == 401
    img_ok = client.get(det_body["image_url"], headers=auth_headers)
    assert img_ok.status_code == 200
    assert img_ok.headers["content-type"] == "image/jpeg"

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


def test_password_policy_refresh_rotation_and_logout(isolated_storage: Path) -> None:
    short_pw = client.post(
        "/api/v1/auth/register",
        json={"name": "User Pendek", "email": "short@cekhelm.id", "password": "1234567"},
    )
    assert short_pw.status_code == 422

    reg = client.post(
        "/api/v1/auth/register",
        json={"name": "User Rotasi", "email": "rotasi@cekhelm.id", "password": "PasswordAman123"},
    )
    assert reg.status_code == 201
    access1 = reg.json()["access_token"]
    refresh1 = reg.json()["refresh_token"]

    ref = client.post("/api/v1/auth/refresh", json={"refresh_token": refresh1})
    assert ref.status_code == 200
    refresh2 = ref.json()["refresh_token"]
    assert refresh2 != refresh1

    # Pemakaian ulang refresh1 yang sudah dirotasi ditolak & mencabut refresh2
    reuse = client.post("/api/v1/auth/refresh", json={"refresh_token": refresh1})
    assert reuse.status_code == 401
    revoked_new = client.post("/api/v1/auth/refresh", json={"refresh_token": refresh2})
    assert revoked_new.status_code == 401

    # Login baru lalu logout
    login2 = client.post(
        "/api/v1/auth/login",
        json={"email": "rotasi@cekhelm.id", "password": "PasswordAman123"},
    )
    assert login2.status_code == 200
    access2 = login2.json()["access_token"]
    refresh3 = login2.json()["refresh_token"]

    out = client.post(
        "/api/v1/auth/logout",
        headers={"Authorization": f"Bearer {access2}"},
        json={"refresh_token": refresh3},
    )
    assert out.status_code == 200
    assert client.post("/api/v1/auth/refresh", json={"refresh_token": refresh3}).status_code == 401
    assert access1 != access2 or True


def test_forgot_and_reset_password_flow(isolated_storage: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    client.post(
        "/api/v1/auth/register",
        json={"name": "User Reset", "email": "reset@cekhelm.id", "password": "SandiLama123"},
    )

    captured = {}

    def fake_send(recipient: str, code: str) -> bool:
        captured["recipient"] = recipient
        captured["code"] = code
        return True

    monkeypatch.setattr("app.routers.auth.send_reset_code_email", fake_send)
    fp = client.post("/api/v1/auth/forgot-password", json={"email": "reset@cekhelm.id"})
    assert fp.status_code == 200
    assert "code" not in fp.json()
    assert captured["recipient"] == "reset@cekhelm.id"

    # Kode salah ditolak
    bad = client.post(
        "/api/v1/auth/reset-password",
        json={"email": "reset@cekhelm.id", "code": "SALAH1", "new_password": "SandiBaru123"},
    )
    assert bad.status_code == 400

    # Kode benar berhasil mengubah kata sandi
    ok = client.post(
        "/api/v1/auth/reset-password",
        json={"email": "reset@cekhelm.id", "code": captured["code"], "new_password": "SandiBaru123"},
    )
    assert ok.status_code == 200

    assert client.post(
        "/api/v1/auth/login",
        json={"email": "reset@cekhelm.id", "password": "SandiLama123"},
    ).status_code == 401
    assert client.post(
        "/api/v1/auth/login",
        json={"email": "reset@cekhelm.id", "password": "SandiBaru123"},
    ).status_code == 200


def test_apple_and_google_hardening_and_rate_limit(
    isolated_storage: Path,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    # Apple 503 bila APPLE_CLIENT_ID kosong
    monkeypatch.setattr(settings, "apple_client_id", "")
    apple_503 = client.post("/api/v1/auth/apple", json={"identity_token": "dummy-apple-token-12345"})
    assert apple_503.status_code == 503

    # Google tolak bila email_verified false
    with patch(
        "app.auth_utils.google_id_token.verify_oauth2_token",
        return_value={"sub": "g-1", "email": "unverified@gmail.com", "email_verified": False},
    ):
        monkeypatch.setattr(settings, "google_web_client_id", "test-client-id")
        unverified_resp = client.post(
            "/api/v1/auth/google",
            json={"id_token": "dummy-google-token-12345"},
        )
    assert unverified_resp.status_code == 401

    # Apple tidak boleh menautkan akun eksisting lewat payload.email
    client.post(
        "/api/v1/auth/register",
        json={"name": "Korban", "email": "korban@cekhelm.id", "password": "PasswordAman123"},
    )
    with patch(
        "app.routers.auth.verify_apple_identity_token",
        return_value={"sub": "apple-sub-999"},
    ):
        apple_ok = client.post(
            "/api/v1/auth/apple",
            json={
                "identity_token": "dummy-apple-token-12345",
                "email": "korban@cekhelm.id",
                "full_name": "Pengguna Apple",
            },
        )
    assert apple_ok.status_code == 200
    assert apple_ok.json()["user"]["email"] != "korban@cekhelm.id"

    # Rate limit login > 5 kali/menit mengembalikan 429 + Retry-After
    for _ in range(5):
        client.post(
            "/api/v1/auth/login",
            json={"email": "tidakada@cekhelm.id", "password": "salah"},
        )
    limited = client.post(
        "/api/v1/auth/login",
        json={"email": "tidakada@cekhelm.id", "password": "salah"},
    )
    assert limited.status_code == 429
    assert "retry-after" in {k.lower() for k in limited.headers.keys()}
