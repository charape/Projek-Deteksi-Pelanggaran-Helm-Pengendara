import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../core/constants/api_config.dart';
import '../models/user_model.dart';
import 'auth_service.dart';

class ProfileService {
  final http.Client _client;

  ProfileService({http.Client? client}) : _client = client ?? http.Client();

  Map<String, String> _headers(String token) => {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      };

  String _extractError(String body, String fallback) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic> && decoded['detail'] is String) {
        return decoded['detail'] as String;
      }
    } catch (_) {}
    return fallback;
  }

  Future<UserModel> fetchProfile(String token) async {
    try {
      final resp = await _client
          .get(
            Uri.parse('${ApiConfig.baseUrl}/api/v1/profile'),
            headers: _headers(token),
          )
          .timeout(ApiConfig.requestTimeout);

      if (resp.statusCode != 200) {
        throw ApiException(
          _extractError(resp.body, 'Gagal memuat profil pengguna.'),
          statusCode: resp.statusCode,
        );
      }
      return UserModel.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
    } on SocketException {
      throw const ApiException('Tidak dapat terhubung ke server.');
    } on http.ClientException {
      throw const ApiException('Tidak dapat terhubung ke server. Periksa koneksi jaringan Anda.');
    } on TimeoutException {
      throw const ApiException('Waktu koneksi habis.');
    }
  }

  Future<UserModel> updateProfile(
    String token, {
    required String name,
    required String nip,
    required String phone,
    required String location,
  }) async {
    try {
      final resp = await _client
          .put(
            Uri.parse('${ApiConfig.baseUrl}/api/v1/profile'),
            headers: _headers(token),
            body: jsonEncode({
              'name': name.trim(),
              'nip': nip.trim(),
              'phone': phone.trim(),
              'location': location.trim(),
            }),
          )
          .timeout(ApiConfig.requestTimeout);

      if (resp.statusCode != 200) {
        throw ApiException(
          _extractError(resp.body, 'Gagal menyimpan perubahan profil.'),
          statusCode: resp.statusCode,
        );
      }
      return UserModel.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
    } on SocketException {
      throw const ApiException('Tidak dapat terhubung ke server.');
    } on http.ClientException {
      throw const ApiException('Tidak dapat terhubung ke server. Periksa koneksi jaringan Anda.');
    } on TimeoutException {
      throw const ApiException('Waktu koneksi habis.');
    }
  }

  MediaType _mediaTypeForPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.png')) return MediaType('image', 'png');
    if (lower.endsWith('.webp')) return MediaType('image', 'webp');
    return MediaType('image', 'jpeg');
  }

  Future<UserModel> uploadAvatar(
    String token,
    Uint8List imageBytes, {
    String filename = 'avatar.jpg',
  }) async {
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('${ApiConfig.baseUrl}/api/v1/profile/avatar'),
      );
      request.headers['Authorization'] = 'Bearer $token';
      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          imageBytes,
          filename: filename,
          contentType: _mediaTypeForPath(filename),
        ),
      );

      final streamed = await _client.send(request).timeout(ApiConfig.requestTimeout);
      final resp = await http.Response.fromStream(streamed);
      if (resp.statusCode != 200) {
        throw ApiException(
          _extractError(resp.body, 'Gagal mengunggah foto profil.'),
          statusCode: resp.statusCode,
        );
      }
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      return UserModel.fromJson((body['user'] as Map<String, dynamic>?) ?? const {});
    } on SocketException {
      throw const ApiException('Tidak dapat terhubung ke server.');
    } on http.ClientException {
      throw const ApiException('Tidak dapat terhubung ke server. Periksa koneksi jaringan Anda.');
    } on TimeoutException {
      throw const ApiException('Waktu unggah habis. Periksa koneksi Anda.');
    }
  }

  Future<Map<String, String>> generateTelegramLinkDetails(String token) async {
    try {
      final resp = await _client
          .post(
            Uri.parse('${ApiConfig.baseUrl}/api/v1/telegram/link-code'),
            headers: _headers(token),
          )
          .timeout(ApiConfig.requestTimeout);

      if (resp.statusCode != 200) {
        throw ApiException(
          _extractError(resp.body, 'Gagal membuat kode tautan Telegram.'),
          statusCode: resp.statusCode,
        );
      }
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      return {
        'code': (body['code'] ?? '').toString(),
        'bot_username': (body['bot_username'] ?? 'DeteksiPelanggaran_bot').toString(),
        'deep_link_url': (body['deep_link_url'] ?? '').toString(),
      };
    } on SocketException {
      throw const ApiException('Tidak dapat terhubung ke server.');
    } on http.ClientException {
      throw const ApiException('Tidak dapat terhubung ke server. Periksa koneksi jaringan Anda.');
    } on TimeoutException {
      throw const ApiException('Waktu koneksi habis.');
    }
  }

  Future<String> generateTelegramLinkCode(String token) async {
    final details = await generateTelegramLinkDetails(token);
    return details['code'] ?? '';
  }

  Future<UserModel> setPassword(
    String token, {
    required String newPassword,
    String? currentPassword,
  }) async {
    try {
      final body = <String, dynamic>{
        'new_password': newPassword,
      };
      if (currentPassword != null && currentPassword.isNotEmpty) {
        body['current_password'] = currentPassword;
      }
      final resp = await _client
          .post(
            Uri.parse('${ApiConfig.baseUrl}/api/v1/auth/set-password'),
            headers: _headers(token),
            body: jsonEncode(body),
          )
          .timeout(ApiConfig.requestTimeout);

      if (resp.statusCode != 200) {
        throw ApiException(
          _extractError(resp.body, 'Gagal menyimpan kata sandi.'),
          statusCode: resp.statusCode,
        );
      }
      return UserModel.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
    } on SocketException {
      throw const ApiException('Tidak dapat terhubung ke server.');
    } on http.ClientException {
      throw const ApiException('Tidak dapat terhubung ke server. Periksa koneksi jaringan Anda.');
    } on TimeoutException {
      throw const ApiException('Waktu koneksi habis.');
    }
  }

  Future<void> unlinkTelegram(String token) async {
    try {
      final resp = await _client
          .delete(
            Uri.parse('${ApiConfig.baseUrl}/api/v1/telegram/unlink'),
            headers: _headers(token),
          )
          .timeout(ApiConfig.requestTimeout);

      if (resp.statusCode != 200) {
        throw ApiException(
          _extractError(resp.body, 'Gagal memutuskan tautan Telegram.'),
          statusCode: resp.statusCode,
        );
      }
    } on SocketException {
      throw const ApiException('Tidak dapat terhubung ke server.');
    } on http.ClientException {
      throw const ApiException('Tidak dapat terhubung ke server. Periksa koneksi jaringan Anda.');
    } on TimeoutException {
      throw const ApiException('Waktu koneksi habis.');
    }
  }
}
