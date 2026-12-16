# CekHelm — Deteksi Pelanggar Helm & Plat Nomor (Aplikasi Mobile Android/iOS + Bot Telegram)

Sistem pencatatan kepatuhan helm pengendara sepeda motor dan pembacaan plat nomor TNKB Indonesia (**YOLOv11 + OCR**) dengan arsitektur **Single Backend – Multi Client**:
1. **Backend REST API (FastAPI v2)** — menjalankan model deteksi objek **YOLOv11n** (`training/weights/best.pt`), asosiasi pengendara–helm–plat, OCR TNKB berbasis EasyOCR, pemetaan wilayah plat, autentikasi (Email/Password, Google OAuth 2.0, Apple Sign-In), rotasi refresh token, rate limit, dan riwayat SQLite.
2. **Aplikasi Mobile Flutter (`flutter_app/`, khusus Android & iOS)** — antarmuka portrait ramah penggunaan lapangan dengan 4 tab (Beranda, Deteksi, Riwayat, Profil), kartu plat TNKB, ringkasan multi-pengendara, koreksi plat manual, ekspor CSV, dan Mode Terang/Gelap.
   - Unduh rilis APK resmi: [`https://github.com/charape/Projek-Deteksi-Pelanggaran-Helm-Pengendara/releases`](https://github.com/charape/Projek-Deteksi-Pelanggaran-Helm-Pengendara/releases)
3. **Bot Telegram (`telegram_bot/`)** — menerima foto dari chat Telegram, memanggil endpoint `POST /detect` pada backend yang sama, membalas ringkasan + gambar beranotasi, serta mendukung penautan akun via OTP (`/hubungkan`).

---

## Tangkapan Layar (Placeholder)

- `[screenshot: Halaman Masuk & Reset Kata Sandi 2 Langkah CekHelm]`
- `[screenshot: Beranda & Ringkasan Kepatuhan Harian]`
- `[screenshot: Deteksi Foto, Bounding Box Pengendara, dan Kartu Plat TNKB]`
- `[screenshot: Bot Telegram @DeteksiPelanggaran_bot Membalas Gambar Beranotasi]`

---

## Metrik Evaluasi Model YOLOv11 (`training/weights/best.pt`)

Ringkasan evaluasi pada `imgsz=416` (detail lengkap di [`training/EVALUATION.md`](training/EVALUATION.md)):

| Split | Kelas | Precision | Recall | mAP@0.50 | mAP@0.50:0.95 |
|---|---|---:|---:|---:|---:|
| `valid` (24 gambar) | **Semua (Mean)** | 0.9705 | 0.8733 | 0.9526 | 0.7507 |
| `test` (14 gambar) | **Semua (Mean)** | 0.9173 | 0.8770 | 0.9249 | 0.7072 |
| `test` (14 gambar) | `rider` | 0.8745 | 0.8824 | 0.9236 | 0.8196 |
| `test` (14 gambar) | `with_helmet` | 0.8549 | 0.6560 | 0.7947 | 0.5701 |
| `test` (14 gambar) | `without_helmet` | 1.0000 | 0.9886 | 1.0000 | 0.8164 |
| `test` (14 gambar) | `number_plate` | 0.9401 | 0.9811 | 0.9814 | 0.6225 |

---

## Keterbatasan yang Diketahui
1. **Ukuran dataset kecil (`124` gambar total; `14` gambar test)**: metrik mAP yang tinggi masih bersifat optimistis dan belum mencakup keragaman cuaca hujan, malam hari, serta kemacetan di Indonesia (lihat [`dataset/README.md`](dataset/README.md)).
2. **Domain plat nomor**: data latih Kaggle didominasi plat non-Indonesia, sehingga hasil pembacaan OCR pada TNKB Indonesia di lapangan tetap disarankan melalui koreksi manual petugas bila tingkat kepercayaan rendah.
3. **Ketergantungan server backend**: inferensi model & OCR dijalankan di server FastAPI (`API_BASE_URL` HTTPS pada build release), bukan secara offline di dalam APK.

---

## Struktur Direktori Ringkas

```
├── PRD.md                        # Dokumen Product Requirements
├── SECURITY.md                   # Kebijakan & kontrol keamanan
├── DECISIONS.md                  # Catatan keputusan teknis & laporan audit
├── .dockerignore & docker-compose.yml # Orkestrasi Docker (backend + bot)
├── .github/workflows/ci.yml      # Pipeline GitHub Actions (backend + flutter)
├── dataset/                      # Skrip unduh, persiapan dataset & README statistik
├── training/                     # Training YOLOv11, evaluasi split & OCR, ekspor TFLite
├── backend/                      # Backend REST API FastAPI v2 + Dockerfile
├── flutter_app/                  # Aplikasi Mobile Flutter (Android & iOS)
├── telegram_bot/                 # Bot Telegram (python-telegram-bot)
├── docs/                         # Laporan kesiapan APK (APK_READINESS_REPORT.md)
└── integration_tests/            # Uji integrasi E2E mock & benchmark_real.py
```

---

## Panduan Instalasi & Menjalankan

### A. Menjalankan dengan Docker (Direkomendasikan untuk Server)
1. Siapkan file konfigurasi lokal (tidak di-commit ke Git):
   - `backend/.env`: isi minimal `API_KEY`, `JWT_SECRET_KEY` (>= 32 karakter), `GOOGLE_WEB_CLIENT_ID`, `CORS_ALLOW_ORIGINS`, dan opsi SMTP bila memakai reset sandi email.
   - `telegram_bot/.env`: isi `TELEGRAM_BOT_TOKEN`, `BACKEND_API_KEY` (sama dengan `API_KEY`), `BACKEND_BASE_URL`, dan `APP_DOWNLOAD_URL`.
2. Jalankan backend dan bot bersama-sama:
   ```bash
   docker compose up -d --build
   ```
3. Cek kesehatan layanan: `GET http://127.0.0.1:8000/health`.

### B. Menjalankan Backend API Secara Lokal
```bash
pip install -r backend/requirements.txt
cd backend
uvicorn app.main:app --host 0.0.0.0 --port 8000
```
Dokumentasi Swagger tersedia di `http://127.0.0.1:8000/docs`.

### C. Menjalankan & Membangun Aplikasi Flutter (`flutter_app/`)
1. Pasang dependensi:
   ```bash
   cd flutter_app
   flutter pub get
   ```
2. Mode pengembangan lokal:
   ```bash
   flutter run \
     --dart-define=API_BASE_URL=http://<IP_PC_ANDA>:8000 \
     --dart-define=GOOGLE_WEB_CLIENT_ID=<WEB_CLIENT_ID>.apps.googleusercontent.com
   ```
3. Build APK Release (wajib memakai `dart_defines.release.json` berisi `API_BASE_URL` HTTPS publik dan `key.properties` signing release; lihat [`flutter_app/dart_defines.example.json`](flutter_app/dart_defines.example.json) & [`docs/APK_READINESS_REPORT.md`](docs/APK_READINESS_REPORT.md)):
   ```bash
   cp dart_defines.example.json dart_defines.release.json
   flutter build apk --release --dart-define-from-file=dart_defines.release.json
   ```
   *(Jangan menaruh `API_KEY` backend atau token bot di `dart_defines*.json`).*

### D. Mengaktifkan Login Google
Ikuti panduan lengkap di [`GOOGLE_LOGIN_SETUP.md`](GOOGLE_LOGIN_SETUP.md) (termasuk kewajiban membuat **Android OAuth Client ID** dengan package `id.cekhelm.mobile` dan **SHA-1 keystore** agar tidak terkena `ApiException: 10`).

### E. Menjalankan Bot Telegram Secara Lokal
```bash
pip install -r telegram_bot/requirements.txt
python telegram_bot/bot.py
```

---

## Pengujian Otomatis & Benchmark
- **Backend FastAPI (`pytest`)**: `cd backend && python -m pytest tests -v`
- **Bot Telegram (`pytest`)**: `cd telegram_bot && python -m pytest tests -v`
- **Flutter Analyze & Test**: `cd flutter_app && flutter analyze && flutter test`
- **E2E Mock Test**: `python integration_tests/test_e2e.py` (lihat [`integration_tests/test_report.md`](integration_tests/test_report.md))
- **Benchmark Latensi Nyata (Manual)**: `python integration_tests/benchmark_real.py --limit 5`

---

## Keamanan & Lisensi
- Lihat [`SECURITY.md`](SECURITY.md) untuk daftar kontrol keamanan dan pelaporan kerentanan.
- **Lisensi**: Lisensi perangkat lunak belum ditetapkan oleh pemilik repositori. Hubungi pemilik repo sebelum penggunaan komersial atau distribusi ulang.
