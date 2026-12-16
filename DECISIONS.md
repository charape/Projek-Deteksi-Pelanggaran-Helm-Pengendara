# DECISIONS.md — Catatan Keputusan Teknis & Ringkasan Verifikasi

Dokumen ini mencatat keputusan arsitektur, keterbatasan platform, hasil pengujian otomatis, dan langkah verifikasi manual untuk proyek **CekHelm** (`backend/`, `flutter_app/`, dan `telegram_bot/`).

---

## 1. Keputusan Teknis

### A. Paket Ikon (`lucide-react` vs `lucide_icons_flutter` + `HelmetIcon`)
- Permintaan awal sempat menyebut `npm install lucide-react` untuk file `.dart` di `flutter_app/`.
- **`lucide-react` adalah paket npm khusus React (JavaScript/TypeScript)** sehingga tidak dapat diimpor di proyek Dart/Flutter.
- Sebagai solusi native Flutter, `flutter_app/pubspec.yaml` kini menggunakan paket **`lucide_icons_flutter`** untuk ikon UI umum dan widget kustom **`HelmetIcon`** (`flutter_app/lib/widgets/helmet_icon.dart`) berbasis SVG (`assets/icons/helmet.svg`), serta **`flutter_launcher_icons`** untuk menghasilkan ikon peluncur Android dari aset yang sama.

### B. Perbaikan Fitur Kamera (`flutter_app/`)
1. **Android & iOS**:
   - `AndroidManifest.xml` sudah memuat `CAMERA`, `READ_MEDIA_IMAGES`, dan `READ_EXTERNAL_STORAGE` (`maxSdkVersion="32"`).
   - `ios/Runner/Info.plist` sudah memuat `NSCameraUsageDescription` dan `NSPhotoLibraryUsageDescription` dalam Bahasa Indonesia.
   - Ditambahkan paket `permission_handler` di `flutter_app/pubspec.yaml` dan dialog Bahasa Indonesia di `detect_screen.dart` yang mengarahkan ke Pengaturan Aplikasi (`openAppSettings()`) jika izin kamera/galeri ditolak.
2. **Web & Desktop (Live Camera)**:
   - Ditambahkan paket `camera` di `flutter_app/pubspec.yaml` dan layar baru `flutter_app/lib/screens/live_camera_screen.dart` (`CameraPreview`).
   - Pada `kIsWeb` dan desktop (`Windows`/`macOS`/`Linux`), tombol **Ambil Foto** memanggil `availableCameras()` terlebih dahulu: jika kamera tersedia, aplikasi membuka `LiveCameraScreen`; jika tidak ada kamera atau gagal diakses, aplikasi menampilkan informasi `"Kamera browser/perangkat tidak terdeteksi, menggunakan pengambilan file."` dan fallback otomatis ke pemilih file.
3. **Penanganan Error**:
   - `_pickAndDetect` menangani `PlatformException` (`camera_access_denied`, `photo_access_denied`, `camera_unavailable`), `TimeoutException`, pembatalan oleh pengguna (diam tanpa error), dan file gambar kosong/rusak.

### C. Bot Telegram Berbasis Tombol (`telegram_bot/`)
- **Keterbatasan Warna Tombol Bot API**: Telegram Bot API standar (`InlineKeyboardButton` / `ReplyKeyboardButton`) **tidak mendukung pengaturan warna latar belakang kustom per tombol**. Warna tombol pada tampilan tertentu berasal dari tema klien Telegram atau Telegram Mini App (Web App) terpisah.
- **Solusi**: Menggunakan awalan emoji berwarna (`📷`, `🕘`, `📱`, `🔗`, `📊`, `ℹ️`, `👤`, `⚙️`, `🟢`, `🔴`) dalam grid 2 kolom di `telegram_bot/keyboards.py`. Jika di masa depan dibutuhkan tombol berwarna penuh, diperlukan **Telegram Mini App (Web App)** terpisah.
- **Integrasi Akun Terpadu**:
  - Ditambahkan tabel `telegram_links` dan `telegram_link_codes` di `backend/app/database.py`.
  - Ditambahkan endpoint `POST /api/v1/telegram/link-code` (auth JWT dari Flutter), `POST /api/v1/telegram/link` (auth `X-API-Key`, OTP 6 digit berlaku 5 menit & sekali pakai), dan `GET /api/v1/telegram/me/{chat_id}` di `backend/app/routers/telegram.py`.
  - Bot memanggil endpoint yang sama dengan Flutter (`/api/v1/history`, `/api/v1/stats/summary`, `/api/v1/profile`, `/api/v1/detect`) menggunakan `access_token` akun tertaut.

### D. Login Google & Konsistensi `.env`
- Dibuat `backend/.env` dari `backend/.env.example` agar selaras dengan `telegram_bot/.env` (`API_KEY` / `BACKEND_API_KEY` = `rahasia-deteksi-helm-2026`).
- `backend/app/auth_utils.py` (`verify_google_id_token`) sudah memverifikasi ID Token asli tanpa bypass development.
- `flutter_app/lib/services/auth_service.dart` diperbarui agar pengecekan `GOOGLE_WEB_CLIENT_ID` kosong berlaku di semua platform dan mengarahkan ke `GOOGLE_LOGIN_SETUP.md`.
- Dibuat `GOOGLE_LOGIN_SETUP.md` berisi panduan 10 langkah lengkap Bahasa Indonesia.

---

## 2. Status Pengujian Otomatis

| Komponen | Perintah | Hasil |
| :--- | :--- | :--- |
| Backend FastAPI (`backend/`) | `python -m pytest -v` | **7/7 PASSED** (termasuk `test_telegram_link_flow_and_one_time_otp` & `test_google_auth_links_or_creates_user`) |
| Bot Telegram (`telegram_bot/`) | `python -m pytest -v` | **3/3 PASSED** (`tests/test_keyboards.py`) |
| Flutter Dependencies (`flutter_app/`) | `dart pub get` | **Berhasil** (`permission_handler` & `camera` terpasang) |
| Flutter Analyze & Test (`flutter_app/`) | `flutter analyze` / `flutter test` | **Belum selesai dijalankan di sesi ini** karena proses Flutter/Dart lain di mesin menahan *startup lock* (`Waiting for another flutter command to release the startup lock...`) dan `dart analyze` melebihi batas waktu. |

---

## 3. Langkah Verifikasi Manual yang Perlu Anda Lakukan

1. **Jalankan Analyze & Test Flutter** (pastikan tidak ada proses `flutter`/`dart` lain yang sedang menggantung):
   ```bash
   cd flutter_app
   flutter analyze
   flutter test
   ```
2. **Uji Kamera Fisik & Web**:
   - Uji tombol **Ambil Foto** di HP Android/iOS (termasuk skenario menolak izin kamera untuk memverifikasi dialog "Buka Pengaturan").
   - Uji tombol **Ambil Foto** di `flutter run -d chrome`: dengan webcam aktif (harus membuka `LiveCameraScreen`) dan tanpa webcam (harus menampilkan pesan fallback pengambilan file).
3. **Uji Bot Telegram (`@DeteksiPelanggaran_bot`)**:
   - Jalankan backend (`uvicorn app.main:app --reload`) dan bot (`python telegram_bot/bot.py`).
   - Cek `/start`, `/menu`, tombol menu pojok kiri bawah, kirim foto, serta tautkan akun via **Profil → Hubungkan Telegram** di Flutter lalu `/hubungkan <kode>` di Telegram.
4. **PENTING — Keamanan Token Bot**:
   - Token bot telah dikirim secara terbuka pada percakapan ini. Setelah selesai menguji, **segera cabut & buat ulang token melalui `@BotFather` (`/revoke`)**, lalu perbarui `TELEGRAM_BOT_TOKEN` di `telegram_bot/.env`.
5. **Uji Login Google Asli**:
   - Ikuti langkah di `GOOGLE_LOGIN_SETUP.md` untuk mengisi `GOOGLE_WEB_CLIENT_ID` di `backend/.env` dan `--dart-define=GOOGLE_WEB_CLIENT_ID=...` saat menjalankan Flutter.
