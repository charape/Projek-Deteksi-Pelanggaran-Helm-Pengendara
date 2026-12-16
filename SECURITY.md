# Kebijakan Keamanan (Security Policy) — CekHelm

## Melaporkan Kerentanan
Apabila Anda menemukan celah keamanan pada proyek **CekHelm** (`backend/`, `flutter_app/`, atau `telegram_bot/`), harap **tidak** membuka *issue* publik berisi detail eksploit atau kredensial.
Laporkan secara privat kepada pemilik repositori dengan menyertakan:
1. Deskripsi singkat kerentanan dan dampak potensial.
2. Langkah reproduksi yang aman (tanpa menyertakan data pengguna asli atau token produksi).
3. Saran mitigasi bila ada.

---

## Kontrol Keamanan yang Diterapkan

- **Validasi Rahasia Saat Startup**:
  - `backend/app/config.py` menolak `API_KEY` dan `JWT_SECRET_KEY` yang kosong, placeholder, atau terlalu pendek.
  - `telegram_bot/bot.py` memvalidasi `TELEGRAM_BOT_TOKEN` dan `BACKEND_API_KEY` secara eksplisit saat inisialisasi.
- **Autentikasi & Manajemen Sesi**:
  - Password di-hash menggunakan `bcrypt` dan minimal 8 karakter pada pendaftaran maupun reset kata sandi.
  - JWT `access_token` (durasi singkat) + `refresh_token` unik berbasis `jti` dengan rotasi sekali pakai (`refresh_tokens` di SQLite) dan pencabutan via `/api/v1/auth/logout`.
  - Verifikasi OAuth Google memeriksa klaim `email_verified` dan mencocokkan `provider_sub` sebelum email; Apple Sign-In wajib menyertakan `APPLE_CLIENT_ID` (`aud`) dan hanya mencocokkan `provider_sub`.
  - Reset kata sandi dua langkah menggunakan hash kode acak (berlaku terbatas + batas percobaan) dan pengiriman email via SMTP bila dikonfigurasi.
  - Endpoint `PUT /api/v1/profile` mengunci kolom `role` agar tidak dapat diubah sendiri oleh pengguna.
- **Pembatasan Laju & Privasi**:
  - *Sliding-window rate limiter* (`429 Too Many Requests` + `Retry-After`) diterapkan pada endpoint autentikasi dan `/detect`.
  - Foto bukti pemeriksaan disimpan terpisah dari mount `/uploads/avatars` dan hanya dapat diakses pemiliknya melalui `GET /api/v1/history/{id}/image` dengan token JWT.
- **Keamanan Aplikasi Android**:
  - `usesCleartextTraffic="true"` hanya aktif pada varian `debug` (`src/debug/AndroidManifest.xml`); build release mewajibkan `API_BASE_URL` non-kosong serta keystore signing release (`key.properties`).

---

## Peringatan Rotasi Rahasia
Jika token bot Telegram (`TELEGRAM_BOT_TOKEN`), kunci panel (`PTLC_API_KEY`), `JWT_SECRET_KEY`, `API_KEY`, atau password keystore pernah terekspos di log, pesan, atau arsip lokal:
1. Cabut dan buat ulang token bot melalui `@BotFather` (`/revoke`).
2. Buat ulang Client API Key di panel hosting Anda.
3. Ganti `API_KEY` (sinkronkan `BACKEND_API_KEY` di bot) dan `JWT_SECRET_KEY` di `.env`, lalu restart layanan.
4. Pastikan file `.env`, `key.properties`, `*.jks`, `secrets.local.env`, dan `dart_defines.release.json` tidak pernah masuk ke repositori Git.
