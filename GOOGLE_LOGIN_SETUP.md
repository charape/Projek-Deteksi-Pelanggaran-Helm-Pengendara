# Panduan Lengkap Mengaktifkan Login Google (OAuth 2.0) — CekHelm

> **Istilah penting**: Yang dibutuhkan **BUKAN** "API key" Google biasa, melainkan **OAuth 2.0 Client ID** (jenis **Web application**). Backend FastAPI memverifikasi **ID Token** dari Google (`google.oauth2.id_token.verify_oauth2_token`), bukan memanggil API dengan API key.

---

## Prasyarat
- Akun Google yang aktif untuk mengakses Google Cloud Console.
- Backend FastAPI (`backend/`) dan aplikasi Flutter (`flutter_app/`) sudah terpasang.
- `applicationId` Android proyek ini adalah **`id.cekhelm.mobile`** (tercatat di `flutter_app/android/app/build.gradle.kts`).

---

## Langkah-langkah Konfigurasi

1. **Buat atau Pilih Project di Google Cloud Console**
   - Buka https://console.cloud.google.com dan buat/pilih sebuah Project (misalnya **"CekHelm"**).
   - `[screenshot: Halaman pemilihan atau pembuatan Project "CekHelm" di Google Cloud Console]`

2. **Konfigurasi OAuth Consent Screen**
   - Buka menu **APIs & Services → OAuth consent screen**.
   - Pilih tipe **External**, lalu klik **Create**.
   - Isi **App name** dengan `"CekHelm"`, **User support email**, **Developer contact information**, dan logo (opsional), lalu klik **Save and Continue**.
   - `[screenshot: Pengisian OAuth consent screen bertipe External untuk aplikasi CekHelm]`

3. **Buat Kredensial OAuth Client ID**
   - Buka menu **APIs & Services → Credentials → Create Credentials → OAuth client ID**.
   - `[screenshot: Menu Create Credentials -> OAuth client ID]`

4. **Pilih Tipe "Web application" & Atur Authorized JavaScript Origins**
   - Pilih **Application type: Web application**, beri nama `"CekHelm Web Client"`.
   - Pada bagian **Authorized JavaScript origins**, tambahkan URL asal Flutter Web lokal Anda, misalnya:
     - `http://localhost:53093` (sesuaikan dengan port yang dipakai saat `flutter run -d chrome`)
     - `http://127.0.0.1:53093`
     - Domain produksi Anda (jika sudah dideploy).
   - Klik **Create**.
   - `[screenshot: Pengisian Authorized JavaScript origins pada Web application OAuth Client]`

5. **Salin Client ID**
   - Salin **Client ID** yang dihasilkan (berformat `xxxxxxxx-xxxxxxxx.apps.googleusercontent.com`).
   - **Catatan**: Nilai Client ID inilah yang dimaksud sebagai "token Google" untuk konfigurasi login aplikasi.
   - `[screenshot: Pop-up OAuth client created yang menampilkan Client ID]`

6. **Tempel Client ID ke `backend/.env`**
   - Buka file `backend/.env` (jika belum ada, salin dari `backend/.env.example`).
   - Tempel Client ID pada baris:
     ```env
     GOOGLE_WEB_CLIENT_ID=xxxxxxxx-xxxxxxxx.apps.googleusercontent.com
     ```
   - Simpan file, lalu **restart server backend FastAPI** agar konfigurasi baru terbaca.

7. **Jalankan Flutter dengan `--dart-define=GOOGLE_WEB_CLIENT_ID=...`**
   - **Web (Chrome)**:
     ```bash
     cd flutter_app
     flutter run -d chrome --dart-define=GOOGLE_WEB_CLIENT_ID=xxxxxxxx-xxxxxxxx.apps.googleusercontent.com
     ```
     *(Tip: tambahkan `--web-port=53093` agar port selalu konsisten dengan Authorized JavaScript origins).*
   - **Android / iOS**:
     ```bash
     cd flutter_app
     flutter run --dart-define=GOOGLE_WEB_CLIENT_ID=xxxxxxxx-xxxxxxxx.apps.googleusercontent.com
     ```
     *(Nilai Web Client ID yang sama dipakai sebagai `serverClientId` untuk verifikasi ID Token di backend).*

8. **(Wajib — Khusus Android) Tambahkan Android OAuth Client ID dengan SHA-1**
   - Pada Android, plugin `google_sign_in` membutuhkan OAuth 2.0 Client ID bertipe **Android** yang cocok dengan **package name** dan **SHA-1 keystore** aplikasi, selain `GOOGLE_WEB_CLIENT_ID` yang tetap dipakai sebagai `serverClientId` untuk verifikasi ID Token di backend. Tanpa Client ID Android tersebut, login Google di APK Android akan gagal dengan error **`ApiException: 10`** (DEVELOPER_ERROR).
   - Catatan tambahan: jika **OAuth consent screen** masih berstatus **Testing**, hanya akun Google yang didaftarkan pada daftar **Test users** yang dapat masuk. Untuk publikasi luas, publikasikan status consent screen ke **In production**.
   - Ambil sidik jari **SHA-1** untuk **keystore release** (`flutter_app/android/app/cekhelm-release.jks`) menggunakan `keytool -list -v` (nilai SHA-1 & SHA-256 sertifikat rilis juga tercatat pada Lampiran A / `docs/APK_READINESS_REPORT.md`), serta **SHA-1 debug** untuk pengembangan lokal:
     ```bash
     cd flutter_app/android
     ./gradlew signingReport
     ```
     *(Di Windows PowerShell: `.\gradlew.bat signingReport`)*
   - Di Google Cloud Console → **Create Credentials → OAuth client ID → Android**, buat Client ID untuk:
     - **Package name**: `id.cekhelm.mobile`
     - **SHA-1 certificate fingerprint**: nilai SHA-1 keystore **release** (dan buat entri terpisah dengan SHA-1 **debug** untuk pengujian lokal).
   - `[screenshot: Output terminal keytool / signingReport dan form Android OAuth Client ID]`

9. **Uji Login Google End-to-End**
   - Jalankan backend (`uvicorn app.main:app --reload`) dan aplikasi Flutter.
   - Pada halaman masuk, tekan **"Masuk dengan Google"** dan pilih akun Google Anda.
   - Pastikan login berhasil masuk ke Beranda, dan data `name`, `email`, serta `avatar_url` tersimpan di `backend/data/app.db` pada tabel `users` dengan kolom `auth_provider = 'google'`.
   - `[screenshot: Halaman Login CekHelm dan hasil masuk ke Beranda dengan akun Google]`

10. **Keamanan Repositori**
    - **Jangan** commit nilai Client ID asli ke file publik di luar `.env` (biarkan `.env.example` tetap kosong/placeholder).
    - File `.env` sudah tercantum di `.gitignore` — pastikan tidak pernah menghapusnya dari `.gitignore`.
