# Laporan Audit Kelayakan APK — CekHelm (`docs/APK_READINESS_REPORT.md`)

Audit kelayakan aplikasi Flutter (`flutter_app/`) untuk membangun berkas rilis Android APK (`CekHelm-v1.0.0.apk`).

---

## Ringkasan Status per Kategori

| No | Kategori | Status | Ringkasan Bukti / Catatan |
|---|---|---|---|
| 1 | **Toolchain & Lingkungan Build** | **FAIL (Blocker Android SDK)** | Flutter `3.47.6`, Dart `3.13.5`, Chrome `158.0.8127.108`, OpenJDK `25.0.4` (JBR Android Studio) tersedia; **Android SDK (`ANDROID_HOME`) TIDAK terpasang** pada mesin ini (`[X] Android toolchain - Unable to locate Android SDK`). |
| 2 | **Analisis Statis & Pengujian** | **PASS** | `flutter pub get` berhasil (`flutter_launcher_icons 0.14.4` aktif), `flutter analyze --no-pub` **0 error, 0 warning, 0 info**, `flutter test --no-pub` **15/15 PASSED** (termasuk mock `AuthService`, `DetectionService`, `DetectionProvider`, `HistoryScreen`, `PlateRegionHelper`, 2-step reset sandi, dan `ApiConfig` release guard). |
| 3 | **Konfigurasi Android (`Gradle` & `Manifest`)** | **PASS** | `applicationId` & `namespace` seragam `id.cekhelm.mobile`, `MainActivity.kt` dipindahkan ke `id/cekhelm/mobile/`, `minSdk 23`, `targetSdk`/`compileSdk >= 35`, `versionName 1.0.0`, `versionCode 1`, izin terbatas (`INTERNET`, `CAMERA`, `READ_MEDIA_IMAGES`, `READ_EXTERNAL_STORAGE` `maxSdkVersion="32"`), label `CekHelm`, ikon & splash `#1E3A8A` terpasang. |
| 4 | **Keamanan Jaringan & Signing Release** | **PASS** | `usesCleartextTraffic="true"` dipindahkan khusus ke `src/debug/AndroidManifest.xml`; release keystore (`cekhelm-release.jks`) dan `key.properties` dibuat & di-ignore git; `build.gradle.kts` gagal eksplisit jika `key.properties` hilang pada task release; `dart_defines.example.json` tersedia dan `SplashScreen` memblokir `API_BASE_URL` kosong pada `kReleaseMode`. |
| 5 | **Build APK Uji (`--debug` & `--release`)** | **FAIL (Blocker Android SDK)** | `flutter build apk --debug` gagal dengan `[!] No Android SDK found. Try setting the ANDROID_HOME environment variable.` Build release belum dapat dijalankan di mesin ini sampai Android SDK + platform `35` terpasang dan `API_BASE_URL` HTTPS publik diisi. |
| 6 | **Uji Fungsional Perangkat / Emulator** | **TIDAK DAPAT DIUJI OTOMATIS** | Tidak tersedia Android SDK/emulator maupun perangkat Android fisik terhubung; alur splash -> login -> daftar -> deteksi gambar uji -> riwayat -> ubah/hapus/CSV -> profil -> dialog izin kamera memerlukan verifikasi manual pada perangkat setelah APK selesai dibangun. |

---

## Detail Temuan Teknis

### 1. Toolchain & Sertifikat Keystore Release (Publik)
- **Flutter SDK**: `3.47.6` (stable), **Dart**: `3.13.5`
- **JDK (Android Studio JBR)**: OpenJDK `25.0.4` (`keytool.exe` tersedia)
- **Android SDK**: Tidak terpasang (`flutter doctor -v` melaporkan `[X] Android toolchain`)
- **Keystore Release**: `flutter_app/android/app/cekhelm-release.jks` (di-ignore git via `*.jks`)
  - **Alias**: `cekhelm`
  - **Owner / Issuer**: `CN=CekHelm, O=CekHelm, C=ID`
  - **SHA-1**: `30:6D:AC:78:B9:17:A5:2A:9C:BB:FD:6D:78:03:D6:70:61:26:B4:26`
  - **SHA-256**: `4B:2C:E1:1D:39:98:CD:DD:51:E9:6D:44:5F:CA:49:CF:59:EF:4C:CA:EF:0B:95:1D:8D:AE:C2:90:AB:40:5B:F6`

> **Catatan Penting**: Gunakan nilai **SHA-1** di atas (serta SHA-1 debug lokal dari `./gradlew signingReport`) saat membuat **OAuth 2.0 Client ID tipe Android** untuk package `id.cekhelm.mobile` di Google Cloud Console.

### 2. Perbaikan yang Sudah Diterapkan pada Fase 5.2
1. **Release Signing**: `build.gradle.kts` kini membaca `flutter_app/android/key.properties` untuk `signingConfigs.release` dan melempar `GradleException` apabila task *Release* dijalankan tanpa `key.properties` atau file keystore (tidak lagi fallback ke debug key).
2. **Namespace & Paket Kotlin**: `namespace` diubah dari `com.example.helmet_plate_detector` menjadi `id.cekhelm.mobile` agar seragam dengan `applicationId`; `MainActivity.kt` dipindahkan ke `android/app/src/main/kotlin/id/cekhelm/mobile/MainActivity.kt`.
3. **Keamanan Lalu Lintas Jaringan**: `android:usesCleartextTraffic="true"` dihapus dari `src/main/AndroidManifest.xml` dan diletakkan hanya pada `src/debug/AndroidManifest.xml`.
4. **Konfigurasi Build & Startup Guard**: Ditambahkan `flutter_app/dart_defines.example.json` (`API_BASE_URL`, `GOOGLE_WEB_CLIENT_ID`). `ApiConfig.isReleaseBaseUrlMissing` dan `ReleaseConfigMissingScreen` di `splash_screen.dart` mencegah build rilis (`kReleaseMode`) fallback ke `127.0.0.1` atau placeholder `ISI_URL_BACKEND_PUBLIK`.
5. **Ikon Peluncur & Splash Native**: Ikon PNG `1024x1024` (`assets/icons/app_icon.png`) diturunkan dari `assets/icons/helmet.svg` pada latar tema `#1E3A8A`; `flutter_launcher_icons` menghasilkan seluruh `mipmap-*` dan ikon adaptif; `launch_background.xml` (`drawable` & `drawable-v21`) disesuaikan ke `#1E3A8A`.
6. **Penanganan Jaringan & Retry UI**: `AuthService`, `DetectionService`, dan `ProfileService` menangkap `SocketException`, `http.ClientException`, dan `TimeoutException` dengan pesan Bahasa Indonesia; `HomeScreen` dan `HistoryScreen` menampilkan kartu error beserta tombol `Coba lagi`.
7. **Panduan Google Sign-In**: `GOOGLE_LOGIN_SETUP.md` diperbarui agar menandai Android OAuth Client ID + SHA-1 sebagai **wajib** untuk APK Android (menghindari `ApiException: 10`), beserta catatan status consent screen *Testing*.

### 3. Perintah Build Rilis (Setelah Blocker Teratasi)
Setelah **Android SDK** terpasang (`flutter doctor` Android hijau) dan URL backend HTTPS publik siap:
```bash
cd flutter_app
cp dart_defines.example.json dart_defines.release.json
# Edit dart_defines.release.json: isi API_BASE_URL (HTTPS) dan GOOGLE_WEB_CLIENT_ID
flutter clean && flutter pub get
flutter build apk --release --dart-define-from-file=dart_defines.release.json
```
Verifikasi pasca-build:
- `apksigner verify --verbose --print-certs build/app/outputs/flutter-apk/app-release.apk` -> pastikan sertifikat SHA-256 cocok dengan keystore release (`4B:2C:E1:...`).
- `aapt dump badging build/app/outputs/flutter-apk/app-release.apk` -> pastikan package `id.cekhelm.mobile`, `versionName='1.0.0'`, `minSdkVersion:'23'`.
