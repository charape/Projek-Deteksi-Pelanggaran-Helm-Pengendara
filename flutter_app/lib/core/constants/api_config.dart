import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb, kReleaseMode;

/// Konfigurasi koneksi API untuk aplikasi mobile Android & iOS.
///
/// Nilai dapat dioverride saat build/run melalui `--dart-define`:
/// - `--dart-define=API_BASE_URL=https://api.example.com`
/// - `--dart-define=GOOGLE_WEB_CLIENT_ID=xxxx.apps.googleusercontent.com`
class ApiConfig {
  ApiConfig._();

  /// URL backend produksi default agar build APK otomatis (tanpa --dart-define)
  /// tetap langsung terhubung ke server HTTPS CekHelm.
  static const String defaultProdBaseUrl = 'https://penilangan.ilhams.my.id';

  static const String _envBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: defaultProdBaseUrl,
  );

  static const String googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue: '',
  );

  static const Duration requestTimeout = Duration(seconds: 45);

  /// Menilai apakah URL server tidak valid/kosong untuk mode release.
  static bool isBaseUrlMissingForRelease({
    bool releaseMode = kReleaseMode,
    String? overrideBaseUrl,
  }) {
    if (!releaseMode) return false;
    final val = (overrideBaseUrl ?? _envBaseUrl).trim();
    return val.isEmpty ||
        val.toUpperCase().contains('ISI_URL_BACKEND') ||
        val.contains('127.0.0.1') ||
        val.contains('localhost') ||
        val.contains('10.0.2.2');
  }

  /// True jika build release dijalankan tanpa `API_BASE_URL` publik yang valid.
  static bool get isReleaseBaseUrlMissing => isBaseUrlMissingForRelease();

  /// URL dasar server backend FastAPI.
  static String get baseUrl {
    if (_envBaseUrl.trim().isNotEmpty) {
      return _envBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    }
    if (!kIsWeb && Platform.isAndroid) {
      return 'http://10.0.2.2:8000';
    }
    return 'http://127.0.0.1:8000';
  }

  /// Ubah path relatif `/uploads/...` menjadi URL lengkap.
  static String resolveMediaUrl(String? rawUrl) {
    if (rawUrl == null || rawUrl.trim().isEmpty) return '';
    final trimmed = rawUrl.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    if (trimmed.startsWith('/')) {
      return '$baseUrl$trimmed';
    }
    return '$baseUrl/$trimmed';
  }
}
