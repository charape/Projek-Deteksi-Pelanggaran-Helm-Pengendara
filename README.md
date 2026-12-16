# CekHelm — Deteksi Pelanggar Helm & Plat Nomor (Aplikasi Mobile Android/iOS + Bot Telegram)

Sistem pencatatan kepatuhan helm pengendara sepeda motor dan pembacaan plat nomor TNKB Indonesia (**YOLOv11 + OCR**) dengan arsitektur **Single Backend – Multi Client**:
1. **Backend REST API (FastAPI v2)** — menjalankan model deteksi objek **YOLOv11**, OCR plat nomor, pemetaan wilayah TNKB, autentikasi (Email/Password, Google OAuth 2.0, Apple Sign-In), manajemen profil, dan riwayat SQLite.
2. **Aplikasi Mobile Flutter (khusus HP Android & iOS)** — antarmuka portrait yang bersih & ramah penggunaan luar ruangan dengan 4 tab utama (Beranda, Deteksi, Riwayat, Profil), halaman Lihat Profil & Ubah Profil, kartu plat TNKB, koreksi plat manual, ekspor CSV, dan Mode Terang/Gelap.
3. **Bot Telegram** — menerima foto dari chat Telegram, memanggil endpoint `POST /detect` pada backend yang sama, lalu membalas teks ringkasan beserta gambar beranotasi.

---

## Struktur Direktori

```
├── PRD.md                        # Dokumen Product Requirements
├── dataset/                      # Setup & persiapan dataset Kaggle
│   ├── download_dataset.py
│   ├── prepare_dataset.py
│   └── data.yaml
├── training/                     # Training YOLOv11 & uji coba model + OCR
│   ├── requirements.txt
│   ├── train_yolo.py
│   ├── test_inference.py
│   └── weights/best.pt           # Bobot model YOLOv11 terlatih
├── backend/                      # Backend REST API FastAPI v2
│   ├── requirements.txt
│   ├── .env.example
│   ├── app/
│   │   ├── main.py
│   │   ├── config.py
│   │   ├── database.py
│   │   ├── auth_utils.py
│   │   ├── detector.py
│   │   ├── ocr.py
│   │   ├── plate_region.py
│   │   ├── schemas.py
│   │   ├── security.py
│   │   └── routers/
│   │       ├── auth.py
│   │       ├── profile.py
│   │       └── history.py
│   └── tests/test_api.py
├── flutter_app/                  # Aplikasi Mobile Flutter (Android & iOS)
│   └── lib/
│       ├── main.dart
│       ├── core/
│       │   ├── constants/api_config.dart
│       │   ├── theme/app_theme.dart
│       │   └── utils/plate_region_helper.dart
│       ├── models/
│       │   ├── user_model.dart
│       │   └── detection_model.dart
│       ├── services/
│       │   ├── storage_service.dart
│       │   ├── auth_service.dart
│       │   ├── profile_service.dart
│       │   └── detection_service.dart
│       ├── providers/
│       │   ├── auth_provider.dart
│       │   ├── detection_provider.dart
│       │   └── theme_provider.dart
│       ├── widgets/
│       │   ├── bounding_box_painter.dart
│       │   ├── tnkb_plate_card.dart
│       │   └── user_avatar.dart
│       └── screens/
│           ├── splash_screen.dart
│           ├── login_screen.dart
│           ├── register_screen.dart
│           ├── main_navigation_screen.dart
│           ├── home_screen.dart
│           ├── detect_screen.dart
│           ├── history_screen.dart
│           ├── profile_screen.dart
│           ├── view_profile_screen.dart
│           └── edit_profile_screen.dart
├── telegram_bot/                 # Bot Telegram python-telegram-bot
│   ├── requirements.txt
│   ├── .env.example
│   ├── annotator.py
│   └── bot.py
└── integration_tests/            # Pengujian End-to-End & laporan
    ├── test_e2e.py
    └── test_report.md
```

---

## Panduan Instalasi & Menjalankan

### 1. Menjalankan Backend API (FastAPI)
1. Salin `backend/.env.example` menjadi `backend/.env`, lalu isi `JWT_SECRET_KEY`, `API_KEY`, dan (opsional untuk Login Google asli) `GOOGLE_WEB_CLIENT_ID`.
2. Install dependensi backend:
   ```bash
   pip install -r backend/requirements.txt
   ```
3. Jalankan server FastAPI dari folder `backend`:
   ```bash
   cd backend
   uvicorn app.main:app --host 0.0.0.0 --port 8000
   ```
   Dokumentasi interaktif Swagger tersedia di `http://127.0.0.1:8000/docs`.

---

### 2. Menjalankan Aplikasi Mobile Flutter (Android & iOS)
1. Masuk ke folder `flutter_app` dan unduh dependensi:
   ```bash
   cd flutter_app
   flutter pub get
   ```
2. Jalankan di Emulator Android / HP Fisik / iOS Simulator (gunakan `--dart-define` untuk mengatur alamat backend dan Google Web Client ID):
   ```bash
   # Emulator Android (default mengarah ke http://10.0.2.2:8000)
   flutter run

   # HP Fisik di Wi-Fi lokal + Google Sign-In asli
   flutter run \
     --dart-define=API_BASE_URL=http://<IP_PC_ANDA>:8000 \
     --dart-define=GOOGLE_WEB_CLIENT_ID=<WEB_CLIENT_ID>.apps.googleusercontent.com
   ```
3. Untuk build APK Android:
   ```bash
   flutter build apk --release \
     --dart-define=API_BASE_URL=http://<IP_PC_ANDA>:8000 \
     --dart-define=GOOGLE_WEB_CLIENT_ID=<WEB_CLIENT_ID>.apps.googleusercontent.com
   ```

---

### 3. Mengaktifkan Login Google
Panduan lengkap langkah demi langkah (dari Google Cloud Console hingga pengujian di Web/Android/iOS) tersedia di [GOOGLE_LOGIN_SETUP.md](GOOGLE_LOGIN_SETUP.md). Ringkasnya:
1. Buat **OAuth 2.0 Client ID** bertipe **Web application** di Google Cloud Console.
2. Tempel `GOOGLE_WEB_CLIENT_ID` ke `backend/.env`, lalu restart backend.
3. Jalankan Flutter dengan `--dart-define=GOOGLE_WEB_CLIENT_ID=<WEB_CLIENT_ID>.apps.googleusercontent.com`.

---

### 4. Menjalankan Bot Telegram
1. Pastikan `telegram_bot/.env` terisi (salin dari `telegram_bot/.env.example`), termasuk `TELEGRAM_BOT_TOKEN`, `BACKEND_BASE_URL`, `BACKEND_API_KEY`, dan `APP_DOWNLOAD_URL`.
2. Jalankan bot (`@DeteksiPelanggaran_bot`):
   ```bash
   pip install -r telegram_bot/requirements.txt
   python telegram_bot/bot.py
   ```
3. Bot menyediakan menu tombol grid 2 kolom (`/start` atau `/menu`) serta command list di pojok kiri bawah (`/start`, `/menu`, `/deteksi`, `/riwayat`, `/profil`, `/bantuan`).

### 4.1 Menghubungkan Akun Telegram dari Aplikasi
1. Masuk ke aplikasi **CekHelm** (`flutter_app`), lalu buka tab **Profil → Hubungkan Telegram**.
2. Aplikasi akan membuat kode OTP 6 digit (berlaku 5 menit, sekali pakai).
3. Kirim perintah `/hubungkan <KODE_6_DIGIT>` ke `@DeteksiPelanggaran_bot` di Telegram.
4. Setelah tertaut, menu **Riwayat Saya**, **Statistik Saya**, dan **Profil Saya** di bot akan menampilkan data akun Anda secara langsung dari backend.

---

### 5. Training Ulang Model YOLOv11 (Opsional)
Model `training/weights/best.pt` (YOLOv11n) sudah tersedia dan termuat otomatis oleh backend. Jika ingin melatih ulang dari awal:
```bash
pip install -r training/requirements.txt
python dataset/download_dataset.py
python dataset/prepare_dataset.py
python training/train_yolo.py --data dataset/data.yaml --model yolo11n.pt --epochs 50
python training/test_inference.py --weights training/weights/best.pt --source dataset/processed/test/images
```

---

### 6. Menjalankan Pengujian Otomatis
- **Backend Unit & API Tests** (`pytest`):
  ```bash
  cd backend
  python -m pytest -v
  ```
- **Flutter Analyze & Widget Tests**:
  ```bash
  cd flutter_app
  flutter analyze
  flutter test
  ```
- **End-to-End Integration Test (Kompatibilitas Flutter & Bot Telegram)**:
  ```bash
  python integration_tests/test_e2e.py
  ```
