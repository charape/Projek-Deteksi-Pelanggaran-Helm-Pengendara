"""Pengujian upgrade akurasi deteksi, penghitungan boncengan/spion, dan status verifikasi Telegram."""

import os
import sys
from pathlib import Path

os.environ.setdefault("API_KEY", "test-api-key-upgrade-total-2026")
os.environ.setdefault("JWT_SECRET_KEY", "test-jwt-secret-key-upgrade-total-minimal-32-chars")

BACKEND_DIR = Path(__file__).resolve().parent.parent
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from fastapi.testclient import TestClient  # noqa: E402

from app.association import associate_riders, compute_detailed_counts  # noqa: E402
from app.detector import filter_and_dedup_detections  # noqa: E402
from app.main import app  # noqa: E402
from app.schemas import BoundingBox, DetectionItem  # noqa: E402


def test_head_conflict_suppression_eliminates_foto1_false_positive():
    """Skenario Foto 1: 2 pengendara pakai helm + false positive tanpa helm 34.9% & rider duplikat 29.2%."""
    raw = [
        DetectionItem(label="rider", confidence=0.911, bbox=BoundingBox(x1=100, y1=80, x2=460, y2=450)),
        DetectionItem(label="rider", confidence=0.292, bbox=BoundingBox(x1=110, y1=90, x2=440, y2=440)),
        DetectionItem(label="with_helmet", confidence=0.859, bbox=BoundingBox(x1=220, y1=90, x2=290, y2=160)),
        DetectionItem(label="with_helmet", confidence=0.453, bbox=BoundingBox(x1=310, y1=95, x2=380, y2=165)),
        DetectionItem(label="without_helmet", confidence=0.349, bbox=BoundingBox(x1=312, y1=96, x2=378, y2=164)),
    ]
    cleaned = filter_and_dedup_detections(raw)
    labels = [d.label for d in cleaned]
    assert labels.count("rider") == 1
    assert labels.count("with_helmet") == 2
    assert labels.count("without_helmet") == 0

    riders, overall_status, _, _, violations = associate_riders(cleaned)
    counts = compute_detailed_counts(cleaned, riders)
    assert overall_status == "with_helmet"
    assert violations == 0
    assert counts["rider_count"] == 2
    assert counts["vehicle_count"] == 1
    assert counts["is_pillion"] is True
    assert counts["pillion_count"] == 1
    assert counts["helmet_count"] == 2
    assert counts["without_helmet_count"] == 0


def test_head_conflict_even_when_without_helmet_above_threshold():
    """Jika with_helmet dan without_helmet menumpuk di kepala sama, hanya 1 yang dipertahankan."""
    raw = [
        DetectionItem(label="with_helmet", confidence=0.72, bbox=BoundingBox(x1=200, y1=50, x2=270, y2=120)),
        DetectionItem(label="without_helmet", confidence=0.68, bbox=BoundingBox(x1=205, y1=52, x2=268, y2=118)),
    ]
    cleaned = filter_and_dedup_detections(raw)
    assert len(cleaned) == 1
    assert cleaned[0].label == "with_helmet"


def test_mirror_counts_and_status_formatting():
    rider_box = DetectionItem(label="rider", confidence=0.90, bbox=BoundingBox(x1=100, y1=50, x2=350, y2=420))
    helmet_box = DetectionItem(label="with_helmet", confidence=0.88, bbox=BoundingBox(x1=180, y1=60, x2=250, y2=130))
    spion_l = DetectionItem(label="spion", confidence=0.70, bbox=BoundingBox(x1=110, y1=160, x2=140, y2=185))
    spion_r = DetectionItem(label="spion", confidence=0.68, bbox=BoundingBox(x1=310, y1=160, x2=340, y2=185))

    riders, _, _, _, _ = associate_riders([rider_box, helmet_box])
    c0 = compute_detailed_counts([rider_box, helmet_box], riders)
    assert c0["mirror_count"] == 0 and c0["mirror_status"] == "Tidak Terdeteksi"

    c1 = compute_detailed_counts([rider_box, helmet_box, spion_l], riders)
    assert c1["mirror_count"] == 1 and "1 Spion" in c1["mirror_status"]

    c2 = compute_detailed_counts([rider_box, helmet_box, spion_l, spion_r], riders)
    assert c2["mirror_count"] == 2 and "Lengkap" in c2["mirror_status"]


def test_telegram_link_sets_profile_verified_fields_and_unlink(tmp_path, monkeypatch):
    from app.config import settings
    from app.database import init_db

    monkeypatch.setattr(settings, "database_path", str(tmp_path / "upgrade_test.db"))
    init_db()

    client = TestClient(app)
    reg = client.post(
        "/api/v1/auth/register",
        json={
            "name": "Petugas Verif",
            "nip": "19950505",
            "phone": "0812333444",
            "email": "verif_tg_upgrade@cekhelm.test",
            "location": "Pos Tengah",
            "password": "PasswordKuat123!",
        },
    )
    assert reg.status_code in (200, 201)
    token = reg.json()["access_token"]
    assert reg.json()["user"]["telegram_linked"] is False

    lc = client.post(
        "/api/v1/telegram/link-code",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert lc.status_code == 200
    code_data = lc.json()
    assert len(code_data["code"]) == 6
    assert "t.me/" in code_data["deep_link_url"]

    linked = client.post(
        "/api/v1/telegram/link",
        headers={"X-API-Key": settings.api_key},
        json={
            "chat_id": "9988776655",
            "code": code_data["code"],
            "telegram_username": "@petugas_verif",
        },
    )
    assert linked.status_code == 200
    assert linked.json()["user"]["telegram_linked"] is True
    assert linked.json()["user"]["telegram_username"] == "petugas_verif"

    prof = client.get("/api/v1/profile", headers={"Authorization": f"Bearer {token}"})
    assert prof.status_code == 200
    assert prof.json()["telegram_linked"] is True
    assert prof.json()["telegram_username"] == "petugas_verif"

    unlinked = client.delete(
        "/api/v1/telegram/unlink",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert unlinked.status_code == 200
    assert unlinked.json()["removed"] is True

    prof2 = client.get("/api/v1/profile", headers={"Authorization": f"Bearer {token}"})
    assert prof2.json()["telegram_linked"] is False


def test_default_administrator_login_with_username_admin(tmp_path, monkeypatch):
    """Akun Administrator bawaan dapat masuk menggunakan username 'admin' & sandi 'admin123'."""
    from fastapi.testclient import TestClient

    from app.config import settings
    from app.database import init_db
    from app.main import app

    monkeypatch.setattr(settings, "database_path", str(tmp_path / "admin_test.db"))
    init_db()

    client = TestClient(app)
    resp = client.post(
        "/api/v1/auth/login",
        json={"email": "admin", "password": "admin123"},
    )
    assert resp.status_code == 200, resp.text
    data = resp.json()
    assert data["user"]["role"] == "Administrator"
    assert data["user"]["email"] == "admin@cekhelm.id"
    assert data["access_token"]

    cfg = client.get("/api/v1/auth/config")
    assert cfg.status_code == 200
    assert "google_web_client_id" in cfg.json()
    assert "google_login_enabled" in cfg.json()
    assert "google_browser_oauth_enabled" in cfg.json()


def test_google_access_token_and_mobile_start(tmp_path, monkeypatch):
    """POST /api/v1/auth/google mendukung access_token Web dan /google/mobile-start mengarahkan ke Google."""
    from fastapi.testclient import TestClient

    from app.config import settings
    from app.database import init_db
    from app.main import app
    from app.routers import auth as auth_router

    monkeypatch.setattr(settings, "database_path", str(tmp_path / "google_test.db"))
    monkeypatch.setattr(
        settings,
        "google_web_client_id",
        "818965264025-8870l3120evngi718nutq2e0hvnegoo1.apps.googleusercontent.com",
    )
    monkeypatch.setattr(settings, "google_web_client_secret", "dummy-secret-for-test")
    init_db()

    monkeypatch.setattr(
        auth_router,
        "verify_google_access_token",
        lambda tok: {
            "sub": "google-sub-web-1",
            "email": "webuser@cekhelm.id",
            "name": "Pengguna Web",
            "email_verified": True,
        },
    )

    client = TestClient(app)
    resp = client.post("/api/v1/auth/google", json={"access_token": "ya29.dummy-web-access-token"})
    assert resp.status_code == 200, resp.text
    assert resp.json()["user"]["email"] == "webuser@cekhelm.id"
    assert resp.json()["user"]["auth_provider"] == "google"

    cfg = client.get("/api/v1/auth/config")
    assert cfg.json()["google_browser_oauth_enabled"] is True

    start = client.get(
        "/api/v1/auth/google/mobile-start",
        headers={"X-Forwarded-Host": "penilangan.ilhams.my.id", "X-Forwarded-Proto": "https"},
        follow_redirects=False,
    )
    assert start.status_code == 302
    loc = start.headers["location"]
    assert "accounts.google.com/o/oauth2/v2/auth" in loc
    assert "penilangan.ilhams.my.id%2Fapi%2Fv1%2Fauth%2Fgoogle%2Fmobile-callback" in loc


def test_forgot_password_rejects_unregistered_and_smtp_failures(tmp_path, monkeypatch):
    """Modul 1: Tolak email tak terdaftar (404), SMTP kosong (503), SMTP gagal (502), dan sukses jujur (200)."""
    from fastapi.testclient import TestClient

    from app.config import settings
    from app.database import get_latest_active_password_reset, init_db
    from app.main import app
    from app.routers import auth as auth_router

    monkeypatch.setattr(settings, "database_path", str(tmp_path / "smtp_test.db"))
    monkeypatch.setattr(auth_router, "enforce_rate_limit", lambda **kwargs: None)
    init_db()

    client = TestClient(app)

    # 1. Email belum terdaftar -> 404 (tidak mengirim kode palsu)
    missing = client.post("/api/v1/auth/forgot-password", json={"email": "belumada@gmail.com"})
    assert missing.status_code == 404
    assert get_latest_active_password_reset("belumada@gmail.com") is None

    # Daftarkan akun uji
    reg = client.post(
        "/api/v1/auth/register",
        json={"name": "Uji SMTP", "email": "ujismtp@gmail.com", "password": "Password123!"},
    )
    assert reg.status_code == 201

    # 2. SMTP belum dikonfigurasi -> 503 jujur, kode tidak tersisa menggantung
    monkeypatch.setattr(
        auth_router,
        "send_reset_code_email",
        lambda email, code: (False, "SMTP_HOST belum dikonfigurasi pada server."),
    )
    unconf = client.post("/api/v1/auth/forgot-password", json={"email": "ujismtp@gmail.com"})
    assert unconf.status_code == 503
    assert get_latest_active_password_reset("ujismtp@gmail.com") is None

    # 3. SMTP gagal/ditolak -> 502 jujur, kode ditandai used
    monkeypatch.setattr(
        auth_router,
        "send_reset_code_email",
        lambda email, code: (False, "Autentikasi SMTP ditolak (535)."),
    )
    fail = client.post("/api/v1/auth/forgot-password", json={"email": "ujismtp@gmail.com"})
    assert fail.status_code == 502
    assert "535" in fail.json()["detail"]
    assert get_latest_active_password_reset("ujismtp@gmail.com") is None

    # 4. SMTP berhasil -> 200 OK & kode aktif tersimpan
    captured = {}

    def ok_send(email, code):
        captured["email"] = email
        captured["code"] = code
        return True, ""

    monkeypatch.setattr(auth_router, "send_reset_code_email", ok_send)
    ok = client.post("/api/v1/auth/forgot-password", json={"email": "  UjiSMTP@Gmail.com "})
    assert ok.status_code == 200
    assert captured["email"] == "ujismtp@gmail.com"
    assert len(captured["code"]) == 6
    assert get_latest_active_password_reset("ujismtp@gmail.com") is not None


def test_hybrid_google_and_manual_account_linking(tmp_path, monkeypatch):
    """Modul 2: Akun Google bisa menetapkan kata sandi manual (via sesi aktif & reset email) ke 1 user_id tunggal."""
    from fastapi.testclient import TestClient

    from app.config import settings
    from app.database import init_db
    from app.main import app
    from app.routers import auth as auth_router

    monkeypatch.setattr(settings, "database_path", str(tmp_path / "hybrid_test.db"))
    monkeypatch.setattr(auth_router, "enforce_rate_limit", lambda **kwargs: None)
    init_db()

    monkeypatch.setattr(
        auth_router,
        "verify_google_id_token",
        lambda tok: {
            "sub": "g-sub-hybrid-1",
            "email": "gaeshelo160@gmail.com",
            "name": "Helo Gaes",
            "email_verified": True,
        },
    )

    client = TestClient(app)
    g1 = client.post("/api/v1/auth/google", json={"id_token": "dummy-google-token-1"})
    assert g1.status_code == 200
    user_id = g1.json()["user"]["id"]
    token = g1.json()["access_token"]
    assert g1.json()["user"]["has_password"] is False
    assert g1.json()["user"]["auth_provider"] == "google"

    # Login manual sebelum atur kata sandi -> 400 dengan panduan yang jelas
    blocked = client.post(
        "/api/v1/auth/login",
        json={"email": "gaeshelo160@gmail.com", "password": "PasswordBaru123"},
    )
    assert blocked.status_code == 400
    assert "Atur Kata Sandi" in blocked.json()["detail"]

    # Tetapkan kata sandi manual melalui sesi Google aktif
    linked = client.post(
        "/api/v1/auth/set-password",
        headers={"Authorization": f"Bearer {token}"},
        json={"new_password": "PasswordBaru123"},
    )
    assert linked.status_code == 200, linked.text
    assert linked.json()["id"] == user_id
    assert linked.json()["has_password"] is True
    assert linked.json()["auth_provider"] == "google,local"

    # Login manual sekarang BERHASIL ke user_id yang sama persis
    manual_ok = client.post(
        "/api/v1/auth/login",
        json={"email": "gaeshelo160@gmail.com", "password": "PasswordBaru123"},
    )
    assert manual_ok.status_code == 200, manual_ok.text
    assert manual_ok.json()["user"]["id"] == user_id
    assert manual_ok.json()["user"]["has_password"] is True
    assert manual_ok.json()["user"]["auth_provider"] == "google,local"

    # Login ulang via Google tetap mengarah ke user_id yang sama & mempertahankan password_hash
    g2 = client.post("/api/v1/auth/google", json={"id_token": "dummy-google-token-2"})
    assert g2.status_code == 200
    assert g2.json()["user"]["id"] == user_id
    assert g2.json()["user"]["has_password"] is True
    assert g2.json()["user"]["auth_provider"] == "google,local"

    # Mengubah kata sandi via set-password mewajibkan current_password yang benar
    bad_chg = client.post(
        "/api/v1/auth/set-password",
        headers={"Authorization": f"Bearer {token}"},
        json={"current_password": "SalahPassword", "new_password": "PasswordLain999"},
    )
    assert bad_chg.status_code == 401

    good_chg = client.post(
        "/api/v1/auth/set-password",
        headers={"Authorization": f"Bearer {token}"},
        json={"current_password": "PasswordBaru123", "new_password": "PasswordLain999"},
    )
    assert good_chg.status_code == 200

    # Juga verifikasi akun Google kedua via alur lupa kata sandi 6 karakter
    monkeypatch.setattr(
        auth_router,
        "verify_google_id_token",
        lambda tok: {
            "sub": "g-sub-hybrid-2",
            "email": "google_reset@gmail.com",
            "name": "Google Reset",
            "email_verified": True,
        },
    )
    g3 = client.post("/api/v1/auth/google", json={"id_token": "dummy-google-token-3"})
    assert g3.status_code == 200
    g3_uid = g3.json()["user"]["id"]

    sent = {}
    monkeypatch.setattr(
        auth_router,
        "send_reset_code_email",
        lambda email, code: (sent.update({"code": code}) or True, ""),
    )
    fp = client.post("/api/v1/auth/forgot-password", json={"email": "google_reset@gmail.com"})
    assert fp.status_code == 200

    rp = client.post(
        "/api/v1/auth/reset-password",
        json={
            "email": "google_reset@gmail.com",
            "code": sent["code"],
            "new_password": "SandiAktif123",
        },
    )
    assert rp.status_code == 200
    login_g3 = client.post(
        "/api/v1/auth/login",
        json={"email": "google_reset@gmail.com", "password": "SandiAktif123"},
    )
    assert login_g3.status_code == 200
    assert login_g3.json()["user"]["id"] == g3_uid
    assert login_g3.json()["user"]["auth_provider"] == "google,local"
