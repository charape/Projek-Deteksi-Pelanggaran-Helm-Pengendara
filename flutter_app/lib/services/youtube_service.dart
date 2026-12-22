import 'dart:async';
import 'dart:convert';
import 'dart:io' show Directory, File;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/youtube_models.dart';

class YoutubeApiException implements Exception {
  final String message;
  final int? statusCode;

  const YoutubeApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class YoutubeService {
  static const String endpointUrl =
      'https://ilhams.my.id/api/v1/tools/youtube-downloader';
  static const String apiKey = 'ilhams';
  static const Duration timeout = Duration(seconds: 35);

  final http.Client _client;

  YoutubeService({http.Client? client}) : _client = client ?? http.Client();

  /// Deteksi otomatis apakah input berupa tautan YouTube (`youtube.com` / `youtu.be`).
  static bool isYoutubeUrl(String rawInput) {
    final trimmed = rawInput.trim().toLowerCase();
    return trimmed.contains('youtube.com/') ||
        trimmed.contains('youtu.be/') ||
        trimmed.contains('music.youtube.com/');
  }

  /// Bangun payload JSON sesuai spesifikasi: `{"url": input}` atau `{"query": input}`.
  static Map<String, dynamic> buildRequestPayload(String rawInput) {
    final trimmed = rawInput.trim();
    if (isYoutubeUrl(trimmed)) {
      return {'url': trimmed};
    }
    return {'query': trimmed};
  }

  Map<String, String> get _headers => const {
        'x-api-key': apiKey,
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      };

  Future<YoutubeQueryResponse> searchOrExtract(String rawInput) async {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      throw const YoutubeApiException('Masukkan kata kunci atau tautan YouTube.');
    }

    final isUrl = isYoutubeUrl(trimmed);
    final payload = buildRequestPayload(trimmed);

    http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse(endpointUrl),
            headers: _headers,
            body: jsonEncode(payload),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const YoutubeApiException(
        'Permintaan ke server YouTube melebihi batas waktu. Silakan coba lagi.',
      );
    } on http.ClientException {
      throw const YoutubeApiException(
        'Tidak dapat terhubung ke layanan YouTube Downloader. Periksa koneksi internet Anda.',
      );
    } catch (_) {
      throw const YoutubeApiException(
        'Terjadi gangguan jaringan saat mengakses layanan YouTube.',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final serverMsg = _extractErrorMessage(response.body);
      throw YoutubeApiException(
        serverMsg ??
            'Layanan YouTube sementara tidak tersedia (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    Map<String, dynamic> decoded;
    try {
      final raw = jsonDecode(response.body);
      if (raw is! Map<String, dynamic>) {
        throw const FormatException('Unexpected root JSON');
      }
      decoded = raw;
    } catch (_) {
      throw const YoutubeApiException(
        'Format respons dari layanan YouTube tidak dikenali.',
      );
    }

    final status = (decoded['status'] ?? '').toString().toLowerCase();
    if (status == 'error' || status == 'failed') {
      final err = (decoded['message'] ?? decoded['error'] ?? '').toString().trim();
      throw YoutubeApiException(
        err.isNotEmpty ? err : 'Gagal memproses permintaan YouTube.',
        statusCode: response.statusCode,
      );
    }

    final data = decoded['data'];
    final dataMap = data is Map<String, dynamic> ? data : decoded;

    // 1. Cek apakah ada daftar hasil pencarian `results`
    final rawResults = dataMap['results'] ?? decoded['results'];
    final parsedResults = <YoutubeVideoItem>[];
    if (rawResults is List) {
      for (final item in rawResults) {
        if (item is Map<String, dynamic>) {
          parsedResults.add(YoutubeVideoItem.fromJson(item));
        }
      }
    }

    // 2. Cek apakah ada data ekstraksi link unduh langsung (MP3/MP4)
    final extraction = parseExtraction(dataMap, fallbackUrl: isUrl ? trimmed : '');

    if (parsedResults.isEmpty && extraction != null) {
      parsedResults.add(extraction.video);
    }

    return YoutubeQueryResponse(
      isDirectUrl: isUrl,
      results: parsedResults,
      extraction: extraction,
    );
  }

  Future<YoutubeExtractionResult> extractDownloadLinks(
    YoutubeVideoItem video,
  ) async {
    final targetUrl = video.url.trim().isNotEmpty
        ? video.url.trim()
        : 'https://www.youtube.com/watch?v=${video.id}';
    final res = await searchOrExtract(targetUrl);
    if (res.extraction != null && res.extraction!.formats.isNotEmpty) {
      return res.extraction!;
    }
    throw const YoutubeApiException(
      'Link unduhan MP3/MP4 tidak ditemukan dari respons server saat ini.',
    );
  }

  /// Parsing defensif struktur JSON ekstraksi untuk berbagai kemungkinan bentuk respons API.
  static YoutubeExtractionResult? parseExtraction(
    Map<String, dynamic> dataMap, {
    String fallbackUrl = '',
  }) {
    final formats = <YoutubeFormatOption>[];
    String? firstAudio;
    String? firstVideo;

    void addFormat(String fmt, String quality, String url, [String size = '']) {
      final cleanUrl = url.trim();
      if (cleanUrl.isEmpty ||
          (!cleanUrl.startsWith('http://') && !cleanUrl.startsWith('https://'))) {
        return;
      }
      final normFmt = fmt.toLowerCase().contains('mp3') ||
              fmt.toLowerCase().contains('audio') ||
              fmt.toLowerCase().contains('m4a')
          ? 'mp3'
          : 'mp4';
      if (formats.any((f) => f.downloadUrl == cleanUrl)) return;
      formats.add(
        YoutubeFormatOption(
          format: normFmt,
          quality: quality.isNotEmpty ? quality : (normFmt == 'mp3' ? '128kbps' : '720p'),
          downloadUrl: cleanUrl,
          sizeLabel: size,
        ),
      );
      if (normFmt == 'mp3' && firstAudio == null) firstAudio = cleanUrl;
      if (normFmt == 'mp4' && firstVideo == null) firstVideo = cleanUrl;
    }

    void inspectNode(dynamic node, {String hintFmt = ''}) {
      if (node == null) return;
      if (node is String) {
        if (hintFmt.isNotEmpty && node.startsWith('http')) {
          addFormat(hintFmt, hintFmt == 'mp3' ? '128kbps' : '720p', node);
        }
        return;
      }
      if (node is List) {
        for (final entry in node) {
          inspectNode(entry, hintFmt: hintFmt);
        }
        return;
      }
      if (node is Map<String, dynamic>) {
        // Format langsung dengan kunci url / link / download_url
        final directUrl =
            (node['download_url'] ?? node['url'] ?? node['link'] ?? '').toString();
        if (directUrl.startsWith('http') &&
            !directUrl.contains('youtube.com/watch') &&
            !directUrl.contains('youtu.be/')) {
          final ext = (node['format'] ??
                  node['ext'] ??
                  node['type'] ??
                  node['mimeType'] ??
                  hintFmt)
              .toString();
          final quality = (node['quality'] ??
                  node['qualityLabel'] ??
                  node['bitrate'] ??
                  node['resolution'] ??
                  '')
              .toString();
          final size = (node['size'] ?? node['filesize'] ?? '').toString();
          if (ext.isNotEmpty || hintFmt.isNotEmpty) {
            addFormat(ext.isNotEmpty ? ext : hintFmt, quality, directUrl, size);
          }
        }

        // Kunci bersarang umum
        for (final key in const ['mp3', 'audio', 'audio_url', 'audioUrl', 'audios']) {
          if (node.containsKey(key)) {
            inspectNode(node[key], hintFmt: 'mp3');
          }
        }
        for (final key in const ['mp4', 'video', 'video_url', 'videoUrl', 'videos']) {
          if (node.containsKey(key)) {
            inspectNode(node[key], hintFmt: 'mp4');
          }
        }
        for (final key in const ['downloads', 'download', 'formats', 'links', 'medias', 'result']) {
          if (node.containsKey(key)) {
            inspectNode(node[key], hintFmt: hintFmt);
          }
        }
      }
    }

    inspectNode(dataMap);

    final hasVideoMeta = dataMap.containsKey('title') ||
        dataMap.containsKey('videoId') ||
        formats.isNotEmpty;
    if (!hasVideoMeta) return null;

    final video = YoutubeVideoItem.fromJson({
      ...dataMap,
      if ((dataMap['url'] ?? '').toString().isEmpty && fallbackUrl.isNotEmpty)
        'url': fallbackUrl,
    });

    return YoutubeExtractionResult(
      video: video,
      audioUrl: firstAudio,
      videoUrl: firstVideo,
      formats: formats,
    );
  }

  /// Unduh file MP3/MP4 nyata dengan pelaporan progress streaming (`0.0..1.0`).
  Future<YoutubeDownloadRecord> downloadMedia({
    required YoutubeVideoItem video,
    required YoutubeFormatOption option,
    required void Function(double progress) onProgress,
  }) async {
    final uri = Uri.tryParse(option.downloadUrl);
    if (uri == null || !uri.hasScheme) {
      throw const YoutubeApiException('Tautan unduhan tidak valid.');
    }

    if (kIsWeb) {
      // Pada Flutter Web, kita tidak dapat menulis langsung ke direktori filesystem lokal.
      onProgress(1.0);
      return YoutubeDownloadRecord(
        id: '${DateTime.now().millisecondsSinceEpoch}',
        title: video.title,
        channel: video.channel,
        thumbnail: video.thumbnail,
        format: option.format,
        quality: option.quality,
        filePath: '',
        sourceUrl: video.url,
        downloadUrl: option.downloadUrl,
        fileSizeBytes: 0,
        createdAt: DateTime.now(),
      );
    }

    final req = http.Request('GET', uri);
    http.StreamedResponse streamed;
    try {
      streamed = await _client.send(req).timeout(const Duration(seconds: 45));
    } on TimeoutException {
      throw const YoutubeApiException('Unduhan melebihi batas waktu.');
    } catch (_) {
      throw const YoutubeApiException('Gagal memulai unduhan media.');
    }

    if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
      throw YoutubeApiException(
        'Server media menolak unduhan (HTTP ${streamed.statusCode}).',
        statusCode: streamed.statusCode,
      );
    }

    final baseDir = await getApplicationDocumentsDirectory();
    final dlDir = Directory('${baseDir.path}/motocheck_downloads');
    if (!await dlDir.exists()) {
      await dlDir.create(recursive: true);
    }

    final safeName = video.title
        .replaceAll(RegExp(r'[^A-Za-z0-9_\- ]+'), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), '_');
    final prefix = safeName.isEmpty
        ? 'media'
        : (safeName.length > 40 ? safeName.substring(0, 40) : safeName);
    final ext = option.isAudio ? 'mp3' : 'mp4';
    final file = File(
      '${dlDir.path}/${prefix}_${DateTime.now().millisecondsSinceEpoch}.$ext',
    );

    final sink = file.openWrite();
    final total = streamed.contentLength ?? 0;
    var received = 0;

    try {
      await for (final chunk in streamed.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          onProgress((received / total).clamp(0.0, 1.0));
        } else {
          onProgress(0.5);
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }

    onProgress(1.0);
    return YoutubeDownloadRecord(
      id: '${DateTime.now().millisecondsSinceEpoch}',
      title: video.title,
      channel: video.channel,
      thumbnail: video.thumbnail,
      format: option.format,
      quality: option.quality,
      filePath: file.path,
      sourceUrl: video.url,
      downloadUrl: option.downloadUrl,
      fileSizeBytes: received,
      createdAt: DateTime.now(),
    );
  }

  static String? _extractErrorMessage(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final msg = (decoded['message'] ??
                decoded['detail'] ??
                decoded['error'] ??
                '')
            .toString()
            .trim();
        if (msg.isNotEmpty) return msg;
      }
    } catch (_) {}
    return null;
  }
}
