# PROMPT ANTIGRAVITY — Lanjutan: Perbaikan Kamera, Bot Telegram Berbasis Tombol, Login Google

Kamu adalah Senior Flutter & Python Engineer. Proyek ini (folder `Projek-Deteksi-Pelanggaran-Helm-Pengendara/`) SUDAH memiliki backend FastAPI lengkap (auth JWT, login Email/Google/Apple, SQLite di `backend/data/app.db`) dan aplikasi Flutter lengkap bernama **CekHelm** (splash, login, register, home, deteksi, riwayat, profil). JANGAN menulis ulang dari nol — baca dulu semua file terkait sebelum mengubah apa pun, pertahankan struktur, penamaan, dan gaya kode yang sudah ada. Setelah tiap bagian selesai: jalankan `flutter analyze`, `flutter test`, `pytest` (di `backend/`), perbaiki semua error sebelum lanjut ke bagian berikutnya. Kerjakan tanpa bertanya balik; jika ada hal ambigu, ambil keputusan terbaik dan catat di `DECISIONS.md`.

---

## BAGIAN 1 — AUDIT & PERBAIKAN TOTAL FITUR KAMERA

Fitur "Ambil Foto" dilaporkan tidak berfungsi. Lakukan audit end-to-end, jangan hanya tambal satu titik:

1. **Baca semua jalur kode kamera**: `flutter_app/lib/screens/detect_screen.dart` (`_pickAndDetect`), `flutter_app/lib/providers/detection_provider.dart`, `flutter_app/lib/services/detection_service.dart`, `pubspec.yaml` (versi `image_picker`).
2. **Android**: pastikan `AndroidManifest.xml` (main, bukan hanya debug) memiliki `android.permission.CAMERA` dan `READ_MEDIA_IMAGES`/`READ_EXTERNAL_STORAGE` sesuai `minSdkVersion` & `targetSdkVersion` di `android/app/build.gradle.kts`. Tambahkan penanganan runtime permission: jika pengguna menolak izin kamera, tampilkan dialog Bahasa Indonesia yang mengarahkan ke Pengaturan Aplikasi (gunakan `permission_handler` jika belum ada, tambahkan ke `pubspec.yaml`), bukan hanya `SnackBar` generik.
3. **iOS**: cek `ios/Runner/Info.plist` — WAJIB ada `NSCameraUsageDescription` dan `NSPhotoLibraryUsageDescription` dengan teks Bahasa Indonesia yang jelas (mis. "Aplikasi memerlukan akses kamera untuk memotret pengendara yang akan diperiksa."). Jika belum ada, tambahkan.
4. **Web (Chrome/desktop)**: `image_picker` untuk web mengandalkan atribut HTML `capture`, yang di browser desktop (tanpa kamera atau di Windows/Chrome) TIDAK membuka live-camera — hanya membuka file picker biasa, sehingga pengalaman "Ambil Foto" terasa sama dengan "Pilih Galeri" atau tampak "tidak berfungsi" jika device tidak punya webcam. Implementasikan deteksi platform di `detect_screen.dart`:
   - Jika `kIsWeb` DAN tidak ada media kamera (gunakan `package:camera` + `availableCameras()` dibungkus try/catch, atau deteksi lewat `navigator.mediaDevices` via `dart:js_interop`/`package:web`), fallback otomatis dan tampilkan info "Kamera browser tidak terdeteksi, menggunakan pengambilan file." alih-alih diam saja.
   - Tambahkan opsi live-camera sungguhan untuk web/desktop memakai paket `camera` (dengan `CameraPreview` di dialog/halaman baru) sebagai pelengkap `image_picker`, khusus ketika `kIsWeb` atau `Platform.isWindows/isMacOS/isLinux`, agar tombol "Ambil Foto" benar-benar membuka pratinjau kamera langsung, bukan hanya file picker.
5. **Penanganan error yang hilang**: bungkus `_picker.pickImage` dengan penanganan spesifik untuk: `PlatformException` kode `camera_access_denied`/`photo_access_denied` (arahkan ke pengaturan), kamera tidak tersedia, pengguna membatalkan (jangan tampilkan error, cukup diam), file corrupt, dan timeout pengambilan. Semua pesan error dalam Bahasa Indonesia, ramah pengguna.
6. **Uji otomatis**: tambahkan/augment widget test untuk `DetectScreen` yang memverifikasi kedua tombol memanggil `ImagePicker` dengan `ImageSource` yang benar, dan untuk kasus izin ditolak menampilkan UI yang sesuai (gunakan mock/fake `ImagePicker`).
7. **Verifikasi silang dengan backend**: pastikan `detection_service.dart` mengirim multipart request yang kompatibel dengan `POST /detect` backend (header `Authorization: Bearer` + field `file`), dan backend tetap menyimpan riwayat untuk setiap deteksi yang berasal dari aplikasi (role login), sesuai `backend/app/routers/history.py`.
8. **Laporkan hasil**: di akhir, tuliskan ringkasan di `DECISIONS.md` tentang platform mana yang sudah diuji dan skenario yang tidak bisa diuji otomatis (misal kamera fisik sungguhan), serta langkah manual yang perlu saya lakukan untuk verifikasi akhir.

## BAGIAN 2 — BOT TELEGRAM BERBASIS TOMBOL (MENU GRID BERWARNA)

Konfigurasi bot:
- Username: `@DeteksiPelanggaran_bot` (`t.me/DeteksiPelanggaran_bot`)
- Token: `9088650283:AAHnLWS5h-g1Ajnbwvk8QH-CPtHhQnxBqME`

Isi `telegram_bot/.env` (buat dari `.env.example`, jangan hardcode token di kode Python) dengan `TELEGRAM_BOT_TOKEN` di atas dan `BACKEND_BASE_URL`/`BACKEND_API_KEY` yang selaras dengan `backend/.env`.

**Catatan teknis penting (sampaikan juga ke saya di ringkasan akhir)**: Telegram Bot API untuk `InlineKeyboardButton`/`ReplyKeyboardButton` TIDAK mendukung warna latar kustom per tombol — warna di screenshot referensi (hijau, biru, merah) adalah tampilan bawaan tema klien Telegram tertentu atau mini-app kustom, bukan sesuatu yang bisa diatur lewat Bot API biasa. Untuk mendekati efek "berwarna" tanpa mini-app web terpisah, gunakan **emoji berwarna di depan setiap label tombol** (📸 🟢 🔵 🔴 🟡 ⚙️ dll.) sebagai pengganti warna asli, susun dalam grid 2 kolom seperti contoh, dan jelaskan keterbatasan ini ke saya dengan jelas di `DECISIONS.md`. Jika saya ingin warna asli sungguhan, itu memerlukan Telegram Mini App (Web App) terpisah — jangan bangun itu sekarang, cukup catat sebagai opsi lanjutan.

Rombak `telegram_bot/bot.py` (dan tambahkan modul baru jika perlu, mis. `telegram_bot/menu.py`, `telegram_bot/keyboards.py`) menjadi bot berbasis tombol:
1. **Menu utama** (muncul di `/start` dan `/menu`), grid 2 kolom memakai `InlineKeyboardMarkup`, meniru tata letak contoh (mengganti teks sesuai konteks proyek ini, BUKAN meniru kata-kata di foto):
   - `📷 Deteksi Foto` — minta pengguna kirim foto untuk dideteksi (tetap pakai alur `handle_photo` yang sudah ada)
   - `🕘 Riwayat Saya` — jika pengguna sudah menautkan akun (lihat poin 3), tampilkan 5 deteksi terakhir dari `GET /history` milik akun yang ditaut; jika belum tertaut, arahkan ke `🔗 Hubungkan Akun`
   - `📱 Buka Aplikasi CekHelm` — tombol URL (`InlineKeyboardButton(url=...)`) ke link unduh/beranda aplikasi (gunakan placeholder URL yang jelas bisa saya ganti nanti, tulis sebagai konstanta `APP_DOWNLOAD_URL` di `.env`)
   - `🔗 Hubungkan Akun` — alur menautkan chat Telegram ke akun email yang sudah terdaftar di backend (lihat poin 3)
   - `📊 Statistik Saya` — ringkasan total scan/pelanggar/patuh dari backend untuk akun yang ditaut
   - `ℹ️ Bantuan` — kirim ulang instruksi cara pakai
   - `👤 Profil Saya` — tampilkan nama, email, instansi dari akun yang ditaut
   - `⚙️ Pengaturan` — submenu kecil (mis. bahasa, notifikasi on/off — boleh placeholder sederhana)
   Semua callback_data ditangani lewat satu `CallbackQueryHandler`, state ringan disimpan per-chat (dictionary in-memory cukup untuk skala kecil; jangan over-engineer dengan database tambahan kecuali memang perlu menyimpan tautan akun — untuk itu BOLEH menambah tabel kecil `telegram_links` di `backend` via endpoint baru, lihat poin 3).
2. **Tombol menu pojok kiri bawah** (Telegram Bot Menu Button, bukan keyboard pesan): gunakan `bot.set_chat_menu_button` dan `bot.set_my_commands` (via `Application` saat startup, panggil sekali) untuk mendaftarkan:
   - Command list: `/start`, `/menu`, `/deteksi`, `/riwayat`, `/profil`, `/bantuan`
   - Menu button diset ke tipe `commands` (default bawaan Telegram) agar pojok kiri bawah menampilkan daftar perintah tersebut saat diketuk, selaras dengan command list di atas.
3. **Keterhubungan dengan backend & flutter_app** (poin inti permintaan "selaraskan semua"):
   - Tambahkan endpoint backend baru `POST /api/v1/telegram/link` (menerima `chat_id` Telegram + kode OTP singkat yang digenerate di aplikasi Flutter oleh pengguna yang sudah login, mis. di halaman Profil tombol "Hubungkan Telegram") dan `GET /api/v1/telegram/me/{chat_id}` untuk bot mengambil identitas & statistik akun yang ditaut. Lindungi endpoint OTP dengan masa berlaku singkat (5 menit) dan hanya bisa dipakai sekali.
   - Di `flutter_app`, tambahkan tombol "Hubungkan Telegram" di `profile_screen.dart` yang memanggil backend untuk membuat kode tautan 6 digit, tampilkan ke pengguna, dan instruksikan mengetik `/hubungkan <kode>` ke bot.
   - Bot menangani command `/hubungkan <kode>` untuk menyelesaikan tautan via endpoint `/api/v1/telegram/link`.
   - Setelah tertaut, tombol "Riwayat Saya", "Statistik Saya", "Profil Saya" di bot memanggil endpoint backend yang SAMA dengan yang dipakai `flutter_app` (`GET /history`, `GET /api/v1/users/me` atau endpoint stats yang relevan) — jangan duplikasi logika, bot hanya klien HTTP seperti halnya Flutter.
4. Tambahkan `python-telegram-bot` versi sesuai `requirements.txt` yang sudah ada (jangan downgrade/upgrade mayor tanpa alasan), dan sertakan unit test ringan untuk builder keyboard (`telegram_bot/tests/test_keyboards.py`) yang memverifikasi struktur tombol & callback_data tanpa perlu koneksi Telegram sungguhan.

**Keamanan token**: karena token bot sudah sempat dikirim secara terbuka di percakapan ini, setelah semua berfungsi, ingatkan saya di ringkasan akhir untuk **mencabut & membuat ulang token via @BotFather (`/revoke`)** lalu memasukkan token baru ke `.env`, supaya token lama yang sudah terekspos tidak bisa dipakai pihak lain.

## BAGIAN 3 — LOGIN GOOGLE SUNGGUHAN + PANDUAN LANGKAH DEMI LANGKAH

Backend (`backend/app/routers/auth.py` + `backend/app/auth_utils.py` fungsi `verify_google_id_token`) dan Flutter (`auth_service.dart` method `signInWithGoogle`, `auth_provider.dart` method `loginWithGoogle`, tombol di `login_screen.dart`) **SUDAH terpasang penuh**. Yang hilang hanyalah kredensial OAuth asli. Tugas Antigravity di bagian ini:

1. Pastikan `backend/.env` memiliki kolom `GOOGLE_WEB_CLIENT_ID` (sudah ada di `.env.example`) dan backend membaca nilai ini dengan benar di `config.py`/`auth_utils.py` untuk validasi `aud` token Google (`google.oauth2.id_token.verify_oauth2_token` atau setara) — audit kode ini, pastikan TIDAK ada bypass/skip verifikasi di mode development yang lupa dimatikan.
2. Pastikan Flutter membaca `GOOGLE_WEB_CLIENT_ID` dari `--dart-define` (sudah ada di `api_config.dart`) dan teruskan ke `GoogleSignIn(...)` dengan benar untuk Web (`clientId`) dan Android/iOS (`serverClientId`) — ini sudah diimplementasikan, cukup verifikasi tidak ada bug.
3. Untuk Android, tambahkan langkah otomatis jika memungkinkan: baca `android/app/build.gradle.kts` untuk `applicationId`, dan siapkan instruksi SHA-1 (lihat panduan di bawah) karena Google Sign-In Android TIDAK memerlukan `google-services.json` jika memakai alur `serverClientId` + verifikasi ID token di backend (seperti yang sudah diimplementasikan) — cukup pastikan `serverClientId` (Web Client ID) benar.
4. Buat file baru `GOOGLE_LOGIN_SETUP.md` di root proyek berisi panduan super lengkap Bahasa Indonesia, langkah demi langkah, dengan screenshot placeholder (`[screenshot]`) di titik yang relevan, isi minimal persis seperti berikut (boleh diperkaya, jangan dikurangi):

   **Istilah penting**: yang dibutuhkan BUKAN "API key" Google biasa, melainkan **OAuth 2.0 Client ID** (jenis "Web application"). Backend memverifikasi ID Token dari Google, bukan memanggil API dengan API key.

   **Langkah-langkah:**
   1. Buka https://console.cloud.google.com dan buat/pilih sebuah Project (mis. "CekHelm").
   2. Buka menu **APIs & Services → OAuth consent screen**. Pilih tipe **External**, isi nama aplikasi "CekHelm", email dukungan, logo (opsional), simpan.
   3. Buka **APIs & Services → Credentials → Create Credentials → OAuth client ID**.
   4. Pilih **Application type: Web application**, beri nama "CekHelm Web Client". Pada **Authorized JavaScript origins**, tambahkan `http://localhost:PORT` (sesuaikan port Flutter web, mis. `http://localhost:53093` dari contoh sebelumnya) dan domain produksi jika sudah ada. Klik **Create**.
   5. Salin **Client ID** yang dihasilkan (format `xxxxxxxx-xxxxxxxx.apps.googleusercontent.com`) — INI yang dimaksud "token Google" dalam permintaan Anda.
   6. Tempel Client ID tersebut ke `backend/.env` pada baris `GOOGLE_WEB_CLIENT_ID=...`, lalu restart backend.
   7. Jalankan Flutter dengan menyertakan Client ID yang sama:
      - Web: `flutter run -d chrome --dart-define=GOOGLE_WEB_CLIENT_ID=xxxxxxxx.apps.googleusercontent.com`
      - Android/iOS: `flutter run --dart-define=GOOGLE_WEB_CLIENT_ID=xxxxxxxx.apps.googleusercontent.com` (nilai yang sama dipakai sebagai `serverClientId` untuk verifikasi backend).
   8. (Khusus Android, jika nanti ingin memakai Client ID bertipe "Android" juga untuk pengalaman native penuh) Ambil SHA-1 debug dengan menjalankan di terminal folder `flutter_app/android`:
      ```
      ./gradlew signingReport
      ```
      Salin nilai `SHA1` dari varian `debug`, lalu buat OAuth Client ID baru bertipe **Android** di Google Cloud Console dengan `applicationId` dari `android/app/build.gradle.kts` dan SHA-1 tersebut. Ini OPSIONAL karena alur server-side verification yang sudah ada tidak mewajibkannya, tapi memperhalus pengalaman login native.
   9. Uji: buka aplikasi, tekan "Masuk dengan Google", pilih akun, pastikan berhasil masuk dan data `name`/`email`/`avatar_url` tersimpan di `backend/data/app.db` tabel users (`auth_provider = 'google'`).
   10. Jangan commit nilai Client ID ke file publik di luar `.env`/`.env.example` placeholder; `.env` sudah ada di `.gitignore`, pastikan tetap begitu.

5. Tambahkan validasi di aplikasi: jika `GOOGLE_WEB_CLIENT_ID` kosong/belum di-set, tombol "Masuk dengan Google" tetap tampil tapi saat ditekan menampilkan pesan jelas Bahasa Indonesia mengarahkan ke `GOOGLE_LOGIN_SETUP.md` alih-alih error teknis mentah (sebagian sudah ada di `auth_service.dart`, audit dan perhalus pesannya).

## BAGIAN 4 — KONSISTENSI ANTAR FOLDER

Setelah semua di atas selesai, lakukan pengecekan akhir bahwa `backend/`, `flutter_app/`, dan `telegram_bot/` benar-benar satu sistem terpadu:
- Semua tiga komponen memakai `BACKEND_BASE_URL`/`API_KEY`/JWT secret yang konsisten (via `.env` masing-masing, tidak ada nilai hardcode berbeda).
- `README.md` root diperbarui: tambahkan bagian "Menjalankan Bot Telegram" dan "Menghubungkan Akun Telegram dari Aplikasi" dan "Mengaktifkan Login Google" (ringkas, arahkan ke `GOOGLE_LOGIN_SETUP.md`).
- Jalankan ulang seluruh test suite (`pytest` backend, `flutter test`, test keyboard bot) dan pastikan semuanya hijau.
- Tutup dengan ringkasan jujur di `DECISIONS.md`: apa yang sudah diuji otomatis, apa yang masih perlu saya uji manual (kamera fisik, akun Google asli, chat bot asli), dan peringatan untuk mencabut token bot lama.
