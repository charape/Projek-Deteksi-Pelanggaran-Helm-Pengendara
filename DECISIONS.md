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

---

## 4. Ringkasan Audit, Perbaikan Menyeluruh, & Gerbang Rilis (Fase 0–9)

### 4.1 Daftar Perubahan per Fase & Commit
| Fase | Ringkasan Perubahan | Commit |
|---|---|---|
| **Fase 0** | Inisialisasi Git (`main` + tag `backup-sebelum-perbaikan`), backup `.env` (`*.env.bak-20261216`), dan cabang `chore/perbaikan-menyeluruh`. | `5c86b98` |
| **Fase 1** | Validasi secret wajib di `backend/app/config.py` & `telegram_bot/bot.py`, hapus token literal dari dokumen, pembaruan `APP_DOWNLOAD_URL`, hapus `.env.example` (menjaga `.env` lokal tetap utuh). | `165e21e` |
| **Fase 2** | Hardening Apple/Google Sign-In, reset kata sandi 2 langkah + SMTP, rotasi refresh token berbasis `jti` + `/logout`, rate limiter `429 Retry-After`, kebijakan sandi 8 karakter, kunci `role` di profil, CORS dari env, gambar riwayat privat `/api/v1/history/{id}/image`. | `dd8e434` |
| **Fase 3** | Asosiasi spasial `rider <-> helm <-> plat` (prioritas pelanggar boncengan), normalisasi & koreksi OCR TNKB, parity wilayah plat (`BZ` -> Tidak Diketahui), `run_in_threadpool` + semaphore + preload startup, `/health` `degraded` + `X-Model-Fallback`. | `7d19492` |
| **Fase 4** | Evaluasi per kelas pada split `valid`/`test` (`training/evaluate.py`, `EVALUATION.md`), skrip & template OCR (`evaluate_ocr.py`, `ocr_labels.csv`), kebijakan kandidat terbaik di `train_yolo.py`, `dataset/README.md`, `export_tflite.py`. | `e46f069` |
| **Fase 5** | Release keystore + `key.properties` + `build.gradle.kts` fail-loud signing, samakan `namespace = "id.cekhelm.mobile"` + `MainActivity.kt`, pindahkan `usesCleartextTraffic` ke debug, `dart_defines.example.json` & startup release URL guard, `flutter_launcher_icons`, retry jaringan UI, `GOOGLE_LOGIN_SETUP.md`, tes tambahan, dan `docs/APK_READINESS_REPORT.md`. | `da28236` |
| **Fase 6** | `backend/Dockerfile`, `docker-compose.yml`, `.dockerignore`, pin dependensi + `backend/requirements.lock`, `.github/workflows/ci.yml`, `SECURITY.md`, `integration_tests/benchmark_real.py`, pembaruan `README.md` & `test_report.md`, hapus `.github/modernize/`. | `cda1d29` |
| **Fase 7–9** | Evaluasi gerbang build APK, persiapan remote GitHub, serta pengecekan prasyarat deploy bot Telegram (berhenti di gerbang prasyarat sesuai aturan keras; lihat detail di bawah). | *(commit laporan)* |

### 4.2 Hasil Pengujian Terbaru
- **Backend FastAPI (`cd backend && python -m pytest tests -v`)**: **16/16 PASSED** (0 failed, 0 skipped).
- **Bot Telegram (`cd telegram_bot && python -m pytest tests -v`)**: **6/6 PASSED** + lolos verifikasi `ast.parse` `bot.py`.
- **Flutter Analyze (`cd flutter_app && flutter analyze --no-pub`)**: **0 issues found** (0 error, 0 warning, 0 info).
- **Flutter Test (`cd flutter_app && flutter test --no-pub`)**: **15/15 PASSED** (`widget_test.dart` 5 + `services_and_flow_test.dart` 10).
- **Flutter Build APK (`flutter build apk --debug`)**: **GAGAL (Blocker Lingkungan)** — `[!] No Android SDK found. Try setting the ANDROID_HOME environment variable.`
- **Benchmark Latensi Nyata (`integration_tests/benchmark_real.py`)**: belum dijalankan secara terpisah; laporan E2E `integration_tests/test_report.md` secara eksplisit memakai `_MockDetector`.

### 4.3 Ringkasan `docs/APK_READINESS_REPORT.md`
- **PASS**: Analisis statis (0 issues) & 15/15 tes Flutter, konfigurasi manifest/izin Android, release keystore (`cekhelm-release.jks`) & signing Gradle fail-loud, `namespace = id.cekhelm.mobile`, pemisahan cleartext hanya di debug, guard `API_BASE_URL` release, ikon `flutter_launcher_icons`, serta penanganan error jaringan UI.
- **FAIL (Blocker)**: Android SDK tidak terpasang pada mesin (`[X] Android toolchain`), sehingga `flutter build apk --debug` gagal dan APK release tidak dibangun pada Fase 7.
- **TIDAK DAPAT DIUJI OTOMATIS**: Uji fungsional end-to-end di emulator/HP fisik.

### 4.4 Ringkasan Metrik Model (`training/EVALUATION.md`, `imgsz=416`)
- **Valid (`24` gambar)**: Mean Precision `0.9705`, Recall `0.8733`, mAP@0.50 `0.9526`, mAP@0.50:0.95 `0.7507`.
- **Test (`14` gambar)**: Mean Precision `0.9173`, Recall `0.8770`, mAP@0.50 `0.9249`, mAP@0.50:0.95 `0.7072` (`rider`: `0.9236`, `with_helmet`: `0.7947`, `without_helmet`: `1.0000`, `number_plate`: `0.9814` pada mAP@0.50).
- **Peringatan**: Data uji hanya **14 gambar** dan berasal dari dataset luar negeri; nilai ini masih optimistis dan memerlukan foto lapangan Indonesia serta evaluasi OCR (`ocr_labels.csv`) sebelum klaim performa lapangan.

### 4.5 Status Gerbang Fase 7, Fase 8, dan Fase 9
- **Fase 7 (Build APK Release — BERHENTI DI GERBANG 7.1)**:
  - `API_BASE_URL` backend HTTPS publik belum diisi oleh pengguna, dan Android SDK belum terpasang (`[!] No Android SDK found`). Oleh karena itu APK `CekHelm-v1.0.0.apk` **tidak dibangun** di mesin ini.
  - **Sertifikat Keystore Release (Publik)**:
    - Alias: `cekhelm`
    - SHA-1: `30:6D:AC:78:B9:17:A5:2A:9C:BB:FD:6D:78:03:D6:70:61:26:B4:26`
    - SHA-256: `4B:2C:E1:1D:39:98:CD:DD:51:E9:6D:44:5F:CA:49:CF:59:EF:4C:CA:EF:0B:95:1D:8D:AE:C2:90:AB:40:5B:F6`
- **Fase 8 (GitHub & GitHub Releases)**:
  - Pindai rahasia bersih: `backend/.env`, `telegram_bot/.env`, `key.properties`, dan `cekhelm-release.jks` semuanya terabaikan oleh `.gitignore` (`git grep` pola token bot: 0 hasil). File `.env` lokal tetap utuh.
  - `gh` CLI belum terpasang dan artefak APK belum tersedia, sehingga `gh release create v1.0.0` belum dapat dibuat sampai APK selesai dibangun di mesin ber-Android SDK.
- **Fase 9 (Deploy Bot Telegram ke Panel — BERHENTI DI GERBANG 9.0)**:
  - Verifikasi lokal Fase 9.1 selesai (`ast.parse` `bot.py` & 6/6 `pytest telegram_bot` lulus; `telegram_bot/.env.example` dihapus sementara `telegram_bot/.env` lokal tetap ada).
  - Deploy ke panel (`9.2–9.4`) berhenti di gerbang 9.0 karena `secrets.local.env` berisi `PTLC_API_KEY` belum ada dan `BACKEND_BASE_URL` di `telegram_bot/.env` masih `http://127.0.0.1:8000` (server panel eksternal tidak dapat mengakses localhost PC Anda).

---

## 5. Lampiran A — Tindakan Manual untuk Pengguna

1. **Cabut token bot lama** di `@BotFather` (`/revoke`), lalu perbarui `TELEGRAM_BOT_TOKEN` di `telegram_bot/.env` (lokal & server panel).
2. **Siapkan URL backend publik HTTPS** (VPS/hosting/tunnel) dan jalankan backend (`docker compose up -d --build` atau `uvicorn`), lalu pastikan `GET https://<domain-anda>/health` merespons `status: ok`.
3. **Pasang Android SDK (Platform 35 & Build Tools)** melalui Android Studio SDK Manager (`flutter doctor` Android hijau), isi `flutter_app/dart_defines.release.json`, lalu jalankan:
   `flutter build apk --release --dart-define-from-file=dart_defines.release.json`
4. **Buat OAuth Client ID bertipe Android** di Google Cloud Console untuk package `id.cekhelm.mobile` dengan **SHA-1 keystore release** (`30:6D:AC:78:B9:17:A5:2A:9C:BB:FD:6D:78:03:D6:70:61:26:B4:26`) dan **SHA-1 debug** lokal.
5. **Konfigurasi OAuth Consent Screen**: tambahkan akun uji pada mode *Testing* atau publikasikan aplikasi ke *In production*.
6. **Cadangkan keystore & password** (`flutter_app/android/app/cekhelm-release.jks` dan `flutter_app/android/key.properties`) di tempat aman di luar repositori.
7. **Opsional Apple & SMTP**: isi `APPLE_CLIENT_ID` di `backend/.env` jika mengaktifkan Apple Sign-In iOS, dan isi konfigurasi SMTP (`SMTP_HOST`, `SMTP_USER`, `SMTP_PASSWORD`) agar email kode reset sandi terkirim otomatis.
8. **Lengkapi data uji & OCR**: isi kolom ground-truth di `training/ocr_labels.csv` (~30 sampel) lalu jalankan `python training/evaluate_ocr.py`, serta tambahkan foto lapangan Indonesia (siang, malam, hujan, boncengan) untuk pelatihan ulang yang lebih representatif.
9. **Tentukan lisensi repositori** (mis. MIT / Apache-2.0 / Proprietary) di file `LICENSE`.
10. **Deploy Bot ke Panel Pterodactyl (Fase 9)**: buat `secrets.local.env` berisi `PTLC_API_KEY=<kunci-baru>` (lalu rotasi kunci lama setelah selesai deploy), ubah `BACKEND_BASE_URL` di `telegram_bot/.env` ke URL backend publik Anda, lalu unggah `bot.py`, `annotator.py`, `keyboards.py`, `requirements.txt`, dan salinan `.env`. Jika `gh` belum login, jalankan `gh auth login` sebelum membuat GitHub Release `v1.0.0`. Pastikan arsip zip lama yang berisi `.env`, `app.db`, dan token tidak dibagikan ke pihak lain.

