import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show MethodChannel, PlatformException;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../core/constants/api_config.dart';
import '../models/user_model.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;

  const ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class AuthCancelledException extends ApiException {
  const AuthCancelledException([super.message = 'Proses masuk dibatalkan.']);
}

class GoogleConfigMismatchException extends ApiException {
  final String packageName;
  final String sha1;

  const GoogleConfigMismatchException({
    required this.packageName,
    required this.sha1,
    required String message,
  }) : super(message);
}

class AuthSessionResult {
  final String accessToken;
  final String refreshToken;
  final UserModel user;

  const AuthSessionResult({
    required this.accessToken,
    required this.refreshToken,
    required this.user,
  });

  factory AuthSessionResult.fromJson(Map<String, dynamic> json) {
    return AuthSessionResult(
      accessToken: (json['access_token'] ?? '').toString(),
      refreshToken: (json['refresh_token'] ?? '').toString(),
      user: UserModel.fromJson((json['user'] as Map<String, dynamic>?) ?? const {}),
    );
  }
}

class _RemoteAuthConfig {
  final String webClientId;
  final List<String> androidRegisteredSha1s;

  const _RemoteAuthConfig({
    required this.webClientId,
    required this.androidRegisteredSha1s,
  });
}

class AuthService {
  static const MethodChannel _oauthChannel = MethodChannel('id.cekhelm.mobile/oauth');
  static const String _androidPackageName = 'id.cekhelm.mobile';
  final http.Client _client;
  GoogleSignIn? _googleSignInInstance;
  String? _activeGoogleClientId;
  final bool _injectedGoogleSignIn;

  AuthService({http.Client? client, GoogleSignIn? googleSignIn})
      : _client = client ?? http.Client(),
        _googleSignInInstance = googleSignIn,
        _injectedGoogleSignIn = googleSignIn != null;

  Future<_RemoteAuthConfig> _fetchAuthConfig() async {
    try {
      final resp = await _client
          .get(Uri.parse('${ApiConfig.baseUrl}/api/v1/auth/config'))
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map<String, dynamic>) {
          final remoteId = (decoded['google_web_client_id'] ?? '').toString().trim();
          final rawSha1s = decoded['android_registered_sha1s'];
          final sha1List = rawSha1s is List
              ? rawSha1s.map((e) => e.toString().trim().toUpperCase()).where((e) => e.isNotEmpty).toList()
              : const <String>[];
          return _RemoteAuthConfig(
            webClientId: remoteId.isNotEmpty ? remoteId : ApiConfig.googleWebClientId.trim(),
            androidRegisteredSha1s: sha1List,
          );
        }
      }
    } catch (_) {
      // Jatuh ke nilai compile-time bila endpoint config sedang tidak terjangkau
    }
    return _RemoteAuthConfig(
      webClientId: ApiConfig.googleWebClientId.trim(),
      androidRegisteredSha1s: const <String>[],
    );
  }

  Future<String> _getAndroidSigningSha1() async {
    if (kIsWeb || !Platform.isAndroid) return '';
    try {
      final sha1 = await _oauthChannel.invokeMethod<String>('getSigningSha1');
      return (sha1 ?? '').trim();
    } catch (_) {
      return '';
    }
  }

  GoogleSignIn _getGoogleSignIn(String webClientId) {
    if (_injectedGoogleSignIn && _googleSignInInstance != null) {
      return _googleSignInInstance!;
    }
    if (_googleSignInInstance == null || _activeGoogleClientId != webClientId) {
      _activeGoogleClientId = webClientId;
      _googleSignInInstance = GoogleSignIn(
        scopes: const ['email', 'profile'],
        clientId: kIsWeb && webClientId.isNotEmpty ? webClientId : null,
        serverClientId: !kIsWeb && webClientId.isNotEmpty ? webClientId : null,
      );
    }
    return _googleSignInInstance!;
  }

  String _extractError(http.Response resp, String fallback) {
    try {
      final decoded = jsonDecode(resp.body);
      if (decoded is Map<String, dynamic>) {
        if (decoded['detail'] is String) return decoded['detail'] as String;
        if (decoded['detail'] is List && (decoded['detail'] as List).isNotEmpty) {
          final first = (decoded['detail'] as List).first;
          if (first is Map && first['msg'] != null) {
            return first['msg'].toString();
          }
        }
      }
    } catch (_) {}
    return fallback;
  }

  Future<AuthSessionResult> login({
    required String email,
    required String password,
  }) async {
    try {
      final resp = await _client
          .post(
            Uri.parse('${ApiConfig.baseUrl}/api/v1/auth/login'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'email': email.trim(),
              'password': password,
            }),
          )
          .timeout(ApiConfig.requestTimeout);

      if (resp.statusCode != 200) {
        throw ApiException(
          _extractError(resp, 'Gagal masuk. Periksa kembali email dan kata sandi Anda.'),
          statusCode: resp.statusCode,
        );
      }
      return AuthSessionResult.fromJson(
        jsonDecode(resp.body) as Map<String, dynamic>,
      );
    } on SocketException {
      throw const ApiException('Tidak dapat terhubung ke server. Periksa koneksi jaringan Anda.');
    } on http.ClientException {
      throw const ApiException('Tidak dapat terhubung ke server. Periksa koneksi jaringan Anda.');
    } on TimeoutException {
      throw const ApiException('Waktu koneksi habis. Pastikan server sedang aktif.');
    }
  }

  Future<AuthSessionResult> register({
    required String name,
    required String nip,
    required String phone,
    required String email,
    required String location,
    required String password,
  }) async {
    try {
      final resp = await _client
          .post(
            Uri.parse('${ApiConfig.baseUrl}/api/v1/auth/register'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'name': name.trim(),
              'nip': nip.trim(),
              'phone': phone.trim(),
              'email': email.trim(),
              'location': location.trim(),
              'password': password,
            }),
          )
          .timeout(ApiConfig.requestTimeout);

      if (resp.statusCode != 201 && resp.statusCode != 200) {
        throw ApiException(
          _extractError(resp, 'Pendaftaran gagal. Periksa kembali data yang diisi.'),
          statusCode: resp.statusCode,
        );
      }
      return AuthSessionResult.fromJson(
        jsonDecode(resp.body) as Map<String, dynamic>,
      );
    } on SocketException {
      throw const ApiException('Tidak dapat terhubung ke server. Periksa koneksi jaringan Anda.');
    } on http.ClientException {
      throw const ApiException('Tidak dapat terhubung ke server. Periksa koneksi jaringan Anda.');
    } on TimeoutException {
      throw const ApiException('Waktu koneksi habis. Pastikan server sedang aktif.');
    }
  }

  Future<AuthSessionResult> refreshToken(String refreshToken) async {
    try {
      final resp = await _client
          .post(
            Uri.parse('${ApiConfig.baseUrl}/api/v1/auth/refresh'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'refresh_token': refreshToken}),
          )
          .timeout(ApiConfig.requestTimeout);

      if (resp.statusCode != 200) {
        throw ApiException(
          _extractError(resp, 'Sesi berakhir. Silakan masuk kembali.'),
          statusCode: resp.statusCode,
        );
      }
      return AuthSessionResult.fromJson(
        jsonDecode(resp.body) as Map<String, dynamic>,
      );
    } on SocketException {
      throw const ApiException('Tidak dapat terhubung ke server.');
    } on http.ClientException {
      throw const ApiException('Tidak dapat terhubung ke server. Periksa koneksi jaringan Anda.');
    } on TimeoutException {
      throw const ApiException('Waktu koneksi habis.');
    }
  }

  Future<AuthSessionResult> signInWithGoogle() async {
    final cfg = await _fetchAuthConfig();
    try {
      if (cfg.webClientId.isEmpty) {
        throw const ApiException(
          'Login Google belum dikonfigurasi pada server. '
          'Silakan masuk menggunakan Email / Username & Kata Sandi.',
        );
      }
      // Selalu gunakan Native Google Sign-In SDK (tidak mengalihkan ke browser eksternal)
      final account = await _getGoogleSignIn(cfg.webClientId).signIn();
      if (account == null) {
        throw const AuthCancelledException('Masuk dengan Google dibatalkan.');
      }
      final auth = await account.authentication;
      final idToken = (auth.idToken ?? '').trim();
      final googleAccessToken = (auth.accessToken ?? '').trim();
      if (idToken.isEmpty && googleAccessToken.isEmpty) {
        throw const ApiException(
          'Token Google tidak diterima. Pastikan Web Client ID Google aktif pada server.',
        );
      }

      final resp = await _client
          .post(
            Uri.parse('${ApiConfig.baseUrl}/api/v1/auth/google'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              if (idToken.isNotEmpty) 'id_token': idToken,
              if (idToken.isEmpty && googleAccessToken.isNotEmpty)
                'access_token': googleAccessToken,
            }),
          )
          .timeout(ApiConfig.requestTimeout);

      if (resp.statusCode != 200) {
        throw ApiException(
          _extractError(resp, 'Gagal masuk dengan akun Google.'),
          statusCode: resp.statusCode,
        );
      }
      return AuthSessionResult.fromJson(
        jsonDecode(resp.body) as Map<String, dynamic>,
      );
    } on AuthCancelledException {
      rethrow;
    } on ApiException {
      rethrow;
    } on SocketException {
      throw const ApiException('Tidak dapat terhubung ke server. Periksa koneksi jaringan Anda.');
    } on http.ClientException {
      throw const ApiException('Tidak dapat terhubung ke server. Periksa koneksi jaringan Anda.');
    } on TimeoutException {
      throw const ApiException('Waktu koneksi habis. Coba lagi beberapa saat.');
    } on PlatformException catch (pe) {
      final combined = '${pe.code} ${pe.message ?? ''} ${pe.details ?? ''}';
      if (pe.code == 'sign_in_canceled' ||
          combined.contains('12501') ||
          combined.toLowerCase().contains('cancel')) {
        throw const AuthCancelledException('Masuk dengan Google dibatalkan.');
      }
      if (combined.contains('ApiException: 10') ||
          combined.contains('sign_in_failed') ||
          combined.contains('DEVELOPER_ERROR')) {
        final runtimeSha1 = await _getAndroidSigningSha1();
        final shaInfo = runtimeSha1.isNotEmpty
            ? '\n\nPackage Name: $_androidPackageName\nSHA-1 APK: $runtimeSha1'
            : '\n\nPackage Name: $_androidPackageName';
        throw GoogleConfigMismatchException(
          packageName: _androidPackageName,
          sha1: runtimeSha1,
          message:
              'Login Google Native ditolak oleh Google Play Services (ApiException: 10). '
              'Daftarkan SHA-1 APK ini ke Android OAuth Client di Google Cloud Console '
              'dan pastikan email terdaftar sebagai Test User.$shaInfo',
        );
      }
      if (combined.contains('network_error') || combined.contains('ApiException: 7')) {
        throw const ApiException(
          'Koneksi ke layanan Google terganggu. Periksa jaringan internet Anda dan coba lagi.',
        );
      }
      throw ApiException('Masuk dengan Google gagal: ${pe.message ?? pe.code}');
    } catch (e) {
      final err = e.toString();
      if (err.contains('12501') || err.toLowerCase().contains('sign_in_canceled')) {
        throw const AuthCancelledException('Masuk dengan Google dibatalkan.');
      }
      if (err.contains('ApiException: 10') || err.contains('sign_in_failed')) {
        final runtimeSha1 = await _getAndroidSigningSha1();
        final shaInfo = runtimeSha1.isNotEmpty
            ? '\n\nPackage Name: $_androidPackageName\nSHA-1 APK: $runtimeSha1'
            : '\n\nPackage Name: $_androidPackageName';
        throw GoogleConfigMismatchException(
          packageName: _androidPackageName,
          sha1: runtimeSha1,
          message:
              'Login Google Native ditolak oleh Google Play Services (ApiException: 10). '
              'Daftarkan SHA-1 APK ini ke Android OAuth Client di Google Cloud Console '
              'dan pastikan email terdaftar sebagai Test User.$shaInfo',
        );
      }
      if (err.contains('network_error')) {
        throw const ApiException(
          'Koneksi ke layanan Google terganggu. Periksa jaringan internet Anda dan coba lagi.',
        );
      }
      throw ApiException('Masuk dengan Google gagal: $e');
    }
  }

  Future<AuthSessionResult> signInWithApple() async {
    try {
      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
      );
      final identityToken = credential.identityToken;
      if (identityToken == null || identityToken.isEmpty) {
        throw const ApiException('Token autentikasi Apple tidak tersedia.');
      }

      final nameParts = [
        credential.givenName ?? '',
        credential.familyName ?? '',
      ].where((s) => s.trim().isNotEmpty).toList();
      final fullName = nameParts.isNotEmpty ? nameParts.join(' ') : null;

      final resp = await _client
          .post(
            Uri.parse('${ApiConfig.baseUrl}/api/v1/auth/apple'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'identity_token': identityToken,
              'full_name': fullName,
              'email': credential.email,
            }),
          )
          .timeout(ApiConfig.requestTimeout);

      if (resp.statusCode != 200) {
        throw ApiException(
          _extractError(resp, 'Gagal masuk dengan Apple.'),
          statusCode: resp.statusCode,
        );
      }
      return AuthSessionResult.fromJson(
        jsonDecode(resp.body) as Map<String, dynamic>,
      );
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException('Masuk dengan Apple gagal: $e');
    }
  }

  Future<String> forgotPassword(String email) async {
    try {
      final resp = await _client
          .post(
            Uri.parse('${ApiConfig.baseUrl}/api/v1/auth/forgot-password'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'email': email.trim()}),
          )
          .timeout(ApiConfig.requestTimeout);

      if (resp.statusCode != 200) {
        throw ApiException(
          _extractError(resp, 'Gagal mengirim permintaan reset kata sandi.'),
          statusCode: resp.statusCode,
        );
      }
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      return (body['message'] ?? 'Permintaan reset kata sandi telah diproses.').toString();
    } on SocketException {
      throw const ApiException('Tidak dapat terhubung ke server.');
    } on http.ClientException {
      throw const ApiException('Tidak dapat terhubung ke server. Periksa koneksi jaringan Anda.');
    } on TimeoutException {
      throw const ApiException('Waktu koneksi habis.');
    }
  }

  Future<String> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    try {
      final resp = await _client
          .post(
            Uri.parse('${ApiConfig.baseUrl}/api/v1/auth/reset-password'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'email': email.trim(),
              'code': code.trim().toUpperCase(),
              'new_password': newPassword,
            }),
          )
          .timeout(ApiConfig.requestTimeout);

      if (resp.statusCode != 200) {
        throw ApiException(
          _extractError(resp, 'Gagal mengatur ulang kata sandi.'),
          statusCode: resp.statusCode,
        );
      }
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      return (body['message'] ?? 'Kata sandi berhasil diperbarui.').toString();
    } on SocketException {
      throw const ApiException('Tidak dapat terhubung ke server.');
    } on http.ClientException {
      throw const ApiException('Tidak dapat terhubung ke server. Periksa koneksi jaringan Anda.');
    } on TimeoutException {
      throw const ApiException('Waktu koneksi habis.');
    }
  }

  Future<void> logoutServer({
    required String accessToken,
    String? refreshToken,
  }) async {
    try {
      await _client
          .post(
            Uri.parse('${ApiConfig.baseUrl}/api/v1/auth/logout'),
            headers: {
              'Authorization': 'Bearer $accessToken',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'refresh_token': refreshToken}),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {}
  }

  Future<void> signOutGoogle() async {
    try {
      if (_googleSignInInstance != null) {
        await _googleSignInInstance!.signOut();
      }
    } catch (_) {}
  }
}
