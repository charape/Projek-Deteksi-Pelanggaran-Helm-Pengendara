import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../core/constants/api_config.dart';
import '../models/detection_model.dart';
import 'auth_service.dart';

class DetectionService {
  final http.Client _client;

  DetectionService({http.Client? client}) : _client = client ?? http.Client();

  String _extractError(String body, String fallback) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic> && decoded['detail'] is String) {
        return decoded['detail'] as String;
      }
    } catch (_) {}
    return fallback;
  }

  MediaType _mediaTypeForPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.png')) return MediaType('image', 'png');
    if (lower.endsWith('.webp')) return MediaType('image', 'webp');
    return MediaType('image', 'jpeg');
  }

  Future<DetectionRecord> detectImage(
    String token,
    Uint8List imageBytes, {
    String filename = 'capture.jpg',
    String location = '',
    String notes = '',
  }) async {
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('${ApiConfig.baseUrl}/api/v1/detect'),
      );
      request.headers['Authorization'] = 'Bearer $token';
      if (location.trim().isNotEmpty) {
        request.fields['location'] = location.trim();
      }
      if (notes.trim().isNotEmpty) {
        request.fields['notes'] = notes.trim();
      }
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
          _extractError(resp.body, 'Gagal memeriksa foto. Silakan coba lagi.'),
          statusCode: resp.statusCode,
        );
      }

      return DetectionRecord.fromJson(
        jsonDecode(resp.body) as Map<String, dynamic>,
      );
    } on SocketException {
      throw const ApiException('Tidak dapat terhubung ke server. Periksa koneksi jaringan Anda.');
    } on http.ClientException {
      throw const ApiException('Tidak dapat terhubung ke server. Periksa koneksi jaringan Anda.');
    } on TimeoutException {
      throw const ApiException('Pemeriksaan terlalu lama. Pastikan server aktif dan coba lagi.');
    }
  }

  Future<DashboardSummary> fetchSummary(String token) async {
    try {
      final resp = await _client
          .get(
            Uri.parse('${ApiConfig.baseUrl}/api/v1/stats/summary'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(ApiConfig.requestTimeout);

      if (resp.statusCode != 200) {
        throw ApiException(
          _extractError(resp.body, 'Gagal memuat ringkasan pemeriksaan.'),
          statusCode: resp.statusCode,
        );
      }
      return DashboardSummary.fromJson(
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

  Future<List<DetectionRecord>> fetchHistory(
    String token, {
    String? status,
    String? search,
  }) async {
    try {
      final queryParams = <String, String>{};
      if (status != null && status.isNotEmpty && status != 'semua') {
        queryParams['status'] = status;
      }
      if (search != null && search.trim().isNotEmpty) {
        queryParams['search'] = search.trim();
      }

      final uri = Uri.parse('${ApiConfig.baseUrl}/api/v1/history')
          .replace(queryParameters: queryParams.isEmpty ? null : queryParams);

      final resp = await _client
          .get(uri, headers: {'Authorization': 'Bearer $token'})
          .timeout(ApiConfig.requestTimeout);

      if (resp.statusCode != 200) {
        throw ApiException(
          _extractError(resp.body, 'Gagal memuat daftar riwayat.'),
          statusCode: resp.statusCode,
        );
      }

      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      final rawItems = (body['items'] as List<dynamic>?) ?? const [];
      return rawItems
          .whereType<Map<String, dynamic>>()
          .map(DetectionRecord.fromJson)
          .toList();
    } on SocketException {
      throw const ApiException('Tidak dapat terhubung ke server.');
    } on http.ClientException {
      throw const ApiException('Tidak dapat terhubung ke server. Periksa koneksi jaringan Anda.');
    } on TimeoutException {
      throw const ApiException('Waktu koneksi habis.');
    }
  }

  Future<DetectionRecord> updateHistory(
    String token,
    String recordId, {
    String? plateNumber,
    String? location,
    String? notes,
  }) async {
    try {
      final payload = <String, dynamic>{};
      if (plateNumber != null) payload['plate_number'] = plateNumber;
      if (location != null) payload['location'] = location;
      if (notes != null) payload['notes'] = notes;

      final resp = await _client
          .patch(
            Uri.parse('${ApiConfig.baseUrl}/api/v1/history/$recordId'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(payload),
          )
          .timeout(ApiConfig.requestTimeout);

      if (resp.statusCode != 200) {
        throw ApiException(
          _extractError(resp.body, 'Gagal memperbarui data pemeriksaan.'),
          statusCode: resp.statusCode,
        );
      }
      return DetectionRecord.fromJson(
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

  Future<void> deleteHistory(String token, String recordId) async {
    try {
      final resp = await _client
          .delete(
            Uri.parse('${ApiConfig.baseUrl}/api/v1/history/$recordId'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(ApiConfig.requestTimeout);

      if (resp.statusCode != 200) {
        throw ApiException(
          _extractError(resp.body, 'Gagal menghapus riwayat.'),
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
