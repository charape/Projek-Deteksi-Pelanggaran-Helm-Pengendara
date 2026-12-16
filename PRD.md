# Product Requirements Document (PRD)
## Sistem Deteksi Pelanggar Helm & Plat Nomor — CekHelm (Aplikasi Mobile Android & iOS + Bot Telegram)

---

## 1. Latar Belakang Masalah & Tujuan

### 1.1 Latar Belakang
Pelanggaran lalu lintas berupa pengendara sepeda motor yang tidak menggunakan helm masih sering terjadi di jalan raya maupun area terbatas seperti lingkungan kampus, kawasan industri, dan komplek perumahan. Pencatatan pelanggaran secara manual memakan waktu, rentan terhadap kesalahan manusia (*human error*), dan sulit didokumentasikan secara cepat beserta bukti visual serta nomor plat kendaraan.

Dengan memanfaatkan teknologi *Computer Vision* (deteksi objek berbasis **YOLOv11**) dan *Optical Character Recognition* (**OCR**), proses identifikasi pengendara yang memakai atau tidak memakai helm sekaligus pembacaan plat nomor kendaraan (termasuk kode wilayah TNKB Indonesia) dapat dilakukan secara otomatis dari sebuah foto.

### 1.2 Tujuan
1. Membangun sistem terpusat berbasis **REST API (Backend FastAPI)** yang menjalankan model deteksi objek (**YOLOv11**), OCR plat nomor, autentikasi petugas (JWT, Google OAuth 2.0, Apple Sign-In), manajemen profil, dan penyimpanan riwayat pemeriksaan.
2. Menyediakan **dua client** yang terhubung ke satu backend yang sama agar logika deteksi tidak terduplikasi:
   - **Aplikasi Mobile Flutter (khusus HP Android & iOS)**: aplikasi lapangan berorientasi portrait yang bersih, ramah penggunaan luar ruangan, dengan dukungan Mode Terang & Mode Gelap, Login Google/Apple/Email, manajemen profil lengkap (**Lihat Profil** & **Ubah Profil**), pemeriksaan foto, koreksi plat TNKB, riwayat, dan ekspor CSV.
   - **Bot Telegram**: memudahkan pelaporan atau pengujian cepat melalui chat Telegram tanpa perlu menginstal aplikasi tambahan.
3. Menghasilkan dokumentasi bukti pelanggaran secara cepat berupa status helm (*Patuh* / *Pelanggaran*), koordinat *bounding box*, teks plat nomor, serta pemetaan wilayah TNKB Indonesia.

---

## 2. Target Pengguna

| Segmen Pengguna | Kebutuhan Utama | Client yang Cocok |
|---|---|---|
| **Petugas Lapangan / Keamanan** (Kampus, Kawasan Tertutup, Dishub) | Memotret pelanggar secara cepat saat patroli, melihat status helm + plat TNKB, mengoreksi OCR jika perlu, dan mengekspor riwayat. | Aplikasi Mobile Flutter (Android & iOS) |
| **Admin / Operator Pemantau** | Menerima/menguji foto laporan pelanggaran dengan cepat lewat pesan instan. | Bot Telegram |
| **Pengembang / Demo Pribadi / Akademik** | Menguji akurasi model YOLOv11 & OCR end-to-end dari aplikasi HP maupun chat Telegram. | Aplikasi Mobile Flutter & Bot Telegram |

---

## 3. Arsitektur Layar & Alur Pengguna

### 3.1 Aplikasi Mobile Flutter (Android & iOS Only — Portrait)
1. **Splash Screen**: mengecek sesi token tersimpan (`flutter_secure_storage`) dan mengarahkan ke Beranda atau Halaman Masuk.
2. **Masuk (`LoginScreen`) & Daftar (`RegisterScreen`)**:
   - Masuk dengan Email & Kata Sandi (+ *Lupa kata sandi?*), **Masuk dengan Google** (`google_sign_in`), dan **Masuk dengan Apple** (`sign_in_with_apple` di iOS).
   - Pendaftaran akun petugas baru (Nama Lengkap, NIP/ID Petugas, No. HP, Email, Lokasi/Pos Tugas, Kata Sandi).
3. **Navigasi Utama (4 Tab Bottom Navigation Bar)**:
   - **Beranda**: sapaan personal + foto profil bulat (ketuk ke *Lihat Profil*), Ringkasan Hari Ini (Total Diperiksa, Memakai Helm, Tanpa Helm), Aksi Cepat (Ambil Foto / Pilih Galeri), dan 4 pemeriksaan terbaru.
   - **Deteksi**: pratinjau foto 4:3, tombol besar Ambil Foto (kamera belakang) & Pilih Galeri, overlay *bounding box* yang dapat dinyalakan/dimatikan, tampilan layar penuh (*pinch-to-zoom*), Kartu Status (PATUH HELM / TIDAK MEMAKAI HELM), dan Kartu Plat TNKB Indonesia (wilayah otomatis, Salin, dan Ubah Plat via `PATCH`).
   - **Riwayat**: pencarian plat/lokasi, filter chip (Semua, Patuh, Pelanggaran), *pull-to-refresh*, detail modal, hapus dengan konfirmasi, serta Ekspor CSV (`share_plus`).
   - **Profil**: menu terstruktur ke **Lihat Profil** (kartu identitas petugas *read-only* + ringkasan pemeriksaan), **Ubah Profil** (ganti foto profil via kamera/galeri + edit data diri), **Tampilan Aplikasi** (Mode Terang/Gelap), **Bantuan & Tentang Aplikasi**, dan **Keluar Akun**.

### 3.2 Bot Telegram
1. User mengirim foto pengendara motor di chat Telegram.
2. Bot mengunduh foto dan meneruskannya ke endpoint kompatibilitas `POST /detect` (dengan header `X-API-Key`).
3. Backend menjalankan YOLOv11 + OCR dan mengembalikan respon JSON.
4. Bot menggambar *bounding box* pada gambar lalu membalas teks ringkasan beserta foto beranotasi.

---

## 4. Lingkup Fitur

### 4.1 Fitur Utama
**Backend API (`backend/`):**
- Autentikasi: `POST /api/v1/auth/register`, `login`, `refresh`, `google` (verifikasi `google.oauth2.id_token`), `apple` (JWKS Apple), `forgot-password`.
- Profil: `GET /api/v1/profile`, `PUT /api/v1/profile`, `POST /api/v1/profile/avatar` (upload multipart ke `backend/uploads/avatars/`).
- Deteksi & Riwayat Mobile: `POST /api/v1/detect` (JWT Bearer, simpan gambar ke `backend/uploads/detections/` dan simpan riwayat ke SQLite), `GET /api/v1/history`, `PATCH /api/v1/history/{id}`, `DELETE /api/v1/history/{id}`, `GET /api/v1/stats/summary`.
- Kompatibilitas Bot Telegram: `GET /health` dan `POST /detect` (`X-API-Key`) tetap dipertahankan 100% tanpa *breaking changes*.
- Penyajian gambar unggahan melalui `StaticFiles` di `/uploads`.

**Aplikasi Mobile Flutter (`flutter_app/`):**
- Khusus HP Android (`minSdk 23`, `targetSdk/compileSdk 35`) & iOS (`Portrait`, izin kamera & galeri lengkap).
- Desain profesional ramah luar ruangan (*light* & *dark mode*), tanpa layout Web/desktop dan tanpa fitur monitor server/API key di UI.

**Bot Telegram (`telegram_bot/`):**
- Terima foto, kirim ke `POST /detect`, balas ringkasan teks + gambar beranotasi.

---

## 5. Batasan & Limitasi Sistem

1. **Kondisi Foto**: Sistem dioptimalkan untuk sepeda motor beserta pengendaranya dengan sudut pandang jelas.
2. **Kualitas Gambar & Pencahayaan**: *Motion blur*, resolusi sangat rendah, atau silau ekstrem dapat menurunkan akurasi deteksi helm dan OCR plat nomor.
3. **Ketergantungan Jaringan**: Aplikasi mobile dan Bot Telegram membutuhkan koneksi jaringan lokal/internet ke Backend FastAPI.
4. **Keterbatasan OCR Plat Nomor**: Petugas dapat menggunakan fitur **Ubah Plat** di aplikasi untuk mengoreksi hasil OCR secara manual bila plat kotor/miring.
5. **Dataset**: Model dilatih menggunakan dataset publik Kaggle (`aneesarom/rider-with-helmet-without-helmet-number-plate`).

---

## 6. Arsitektur Sistem

```
+---------------------------+          +-----------------------+
|  Aplikasi Mobile Flutter  |          |     Bot Telegram      |
|  (Android & iOS Portrait) |          | (python-telegram-bot) |
+-------------+-------------+          +-----------+-----------+
              |                                    |
              |  JWT Bearer (/api/v1/*)            |  HTTP POST /detect
              |  Auth, Profile, Detect,            |  Header: X-API-Key
              |  History, Stats                    |  Body: image file
              +-----------------+------------------+
                                |
                                v
                  +-------------+-------------+
                  |     Backend REST API      |
                  |   (Python / FastAPI v2)   |
                  +------+-------------+------+
                         |             |
           +-------------+             +-------------+
           v                                         v
+----------+----------+                   +----------+----------+
|  Model Deteksi      |                   |  SQLite & Uploads   |
|  YOLOv11 (best.pt)  | ---> EasyOCR      | (Users, History,    |
+---------------------+                   |  Avatars, Photos)   |
                                          +---------------------+
```

---

## 7. Teknologi yang Digunakan

| Komponen | Teknologi / Library | Peran |
|---|---|---|
| **Dataset** | Kaggle (`aneesarom/rider-with-helmet-without-helmet-number-plate`) | Data latih, validasi, dan uji kelas `rider`, `with_helmet`, `without_helmet`, `number_plate` |
| **Model Deteksi** | Python, Ultralytics **YOLOv11** (`yolo11n.pt` -> `best.pt`) | Deteksi pengendara, status helm, dan lokasi plat nomor |
| **OCR** | **EasyOCR** + OpenCV/Pillow | Membaca teks karakter pada area *crop* `number_plate` |
| **Backend API** | Python, **FastAPI**, Uvicorn, SQLite, `PyJWT`, `bcrypt`, `google-auth` | REST API deteksi, autentikasi JWT/Google/Apple, profil, riwayat, statistik |
| **Frontend 1 (Mobile)** | **Flutter (Android & iOS)**, `provider`, `image_picker`, `flutter_secure_storage`, `google_sign_in`, `sign_in_with_apple`, `share_plus` | Aplikasi lapangan native-feel (10 layar, Light/Dark mode, TNKB, ekspor CSV) |
| **Frontend 2 (Bot)** | Python, **`python-telegram-bot`**, `httpx`, Pillow | Menerima foto dari user Telegram, memanggil `POST /detect`, mengirim balik foto beranotasi |

---

## 8. Keamanan

1. **Autentikasi Mobile (JWT + OAuth 2.0)**:
   - Endpoint `/api/v1/*` dilindungi Bearer JWT (`access_token` + `refresh_token`), password di-hash dengan `bcrypt`, dan Google/Apple ID token diverifikasi di sisi server.
   - Seluruh kredensial rahasia (`JWT_SECRET_KEY`, `GOOGLE_WEB_CLIENT_ID`, `API_KEY`, `TELEGRAM_BOT_TOKEN`) hanya tersimpan di `.env` (masuk `.gitignore`).
2. **Autentikasi Bot Telegram (`X-API-Key`)**:
   - Endpoint `POST /detect` memverifikasi header `X-API-Key`.
3. **Validasi Input File**:
   - Hanya mengizinkan ekstensi/MIME gambar valid (`.jpg`, `.jpeg`, `.png`, `.webp`), batas ukuran `10 MB`, dan validasi integritas gambar via Pillow.

---

## 9. Metrik Keberhasilan (Success Metrics)

| Kategori | Metrik | Target Minimum (MVP) |
|---|---|---|
| **Akurasi Deteksi Helm** | `mAP@0.5` pada data validasi/uji untuk kelas `with_helmet` & `without_helmet` | >= 75% |
| **Akurasi Deteksi Plat** | `mAP@0.5` untuk kelas `number_plate` | >= 75% |
| **Keterbacaan OCR Plat** | Persentase plat nomor yang terbaca benar atau mendekati benar pada foto jelas | >= 60% pada gambar dengan plat jelas |
| **Kecepatan Respon End-to-End** | Waktu total dari client mengirim foto hingga menerima respon JSON dari backend (jaringan lokal) | <= 3–5 detik per gambar (CPU) / <= 1–2 detik (GPU) |
| **Reliabilitas Multi-Client** | Konsistensi hasil deteksi antara Flutter dan Bot Telegram untuk foto yang sama | 100% konsisten (karena memanggil backend & model yang sama) |
