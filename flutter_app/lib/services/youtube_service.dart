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
  static const int defaultMaxAttempts = 3;
  static const Duration defaultRetryBaseDelay = Duration(milliseconds: 900);

  /// Status HTTP sementara / Cloudflare yang layak di-retry otomatis.
  static const Set<int> retryableStatusCodes = {
    429,
    500,
    502,
    503,
    504,
    520,
    521,
    522,
    523,
    524,
  };

  final http.Client _client;
  final int maxAttempts;
  final Duration retryBaseDelay;
  final Map<String, YoutubeExtractionResult> _extractionCache = {};

  YoutubeService({
    http.Client? client,
    this.maxAttempts = defaultMaxAttempts,
    this.retryBaseDelay = defaultRetryBaseDelay,
  }) : _client = client ?? http.Client();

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
        'Cache-Control': 'no-cache',
      };

  static bool isRetryableStatus(int statusCode) =>
      retryableStatusCodes.contains(statusCode);

  String _cacheKey(String url) => url.trim().toLowerCase();

  YoutubeExtractionResult? getCachedExtraction(String url) =>
      _extractionCache[_cacheKey(url)];

  void clearExtractionCache() => _extractionCache.clear();

  Future<YoutubeQueryResponse> searchOrExtract(
    String rawInput, {
    void Function(int attempt, int maxAttempts)? onRetry,
    bool bypassCache = false,
  }) async {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      throw const YoutubeApiException('Masukkan kata kunci atau tautan YouTube.');
    }

    final isUrl = isYoutubeUrl(trimmed);
    if (isUrl && !bypassCache) {
      final cached = _extractionCache[_cacheKey(trimmed)];
      if (cached != null && cached.formats.isNotEmpty) {
        return YoutubeQueryResponse(
          isDirectUrl: true,
          results: [cached.video],
          extraction: cached,
        );
      }
    }

    final payload = buildRequestPayload(trimmed);
    final totalAttempts = maxAttempts < 1 ? 1 : maxAttempts;
    YoutubeApiException? lastError;

    for (var attempt = 1; attempt <= totalAttempts; attempt++) {
      if (attempt > 1) {
        onRetry?.call(attempt, totalAttempts);
        final delayMs = retryBaseDelay.inMilliseconds * (attempt - 1);
        if (delayMs > 0) {
          await Future<void>.delayed(Duration(milliseconds: delayMs));
        }
      }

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
        lastError = const YoutubeApiException(
          'Permintaan ke server YouTube melebihi batas waktu. Sistem sudah mencoba ulang — silakan ketuk Coba Lagi.',
        );
        continue;
      } on http.ClientException {
        lastError = const YoutubeApiException(
          'Koneksi ke layanan YouTube sempat terputus. Periksa internet Anda lalu ketuk Coba Lagi.',
        );
        continue;
      } catch (_) {
        lastError = const YoutubeApiException(
          'Terjadi gangguan jaringan saat mengakses layanan YouTube.',
        );
        continue;
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final friendly = _friendlyErrorMessage(
          response.statusCode,
          response.body,
        );
        lastError = YoutubeApiException(
          friendly,
          statusCode: response.statusCode,
        );
        if (isRetryableStatus(response.statusCode) && attempt < totalAttempts) {
          continue;
        }
        throw lastError;
      }

      Map<String, dynamic> decoded;
      try {
        final raw = jsonDecode(response.body);
        if (raw is! Map<String, dynamic>) {
          throw const FormatException('Unexpected root JSON');
        }
        decoded = raw;
      } catch (_) {
        lastError = const YoutubeApiException(
          'Respons server YouTube tidak valid sementara. Silakan ketuk Coba Lagi.',
        );
        if (attempt < totalAttempts) continue;
        throw lastError;
      }

      final status = (decoded['status'] ?? '').toString().toLowerCase();
      if (status == 'error' || status == 'failed') {
        final rawErr =
            (decoded['message'] ?? decoded['error'] ?? '').toString().trim();
        final errText = _looksLikeCloudflareOrHtml(rawErr)
            ? _friendlyErrorMessage(response.statusCode, rawErr)
            : (rawErr.isNotEmpty
                ? rawErr
                : 'Gagal memproses permintaan YouTube.');
        lastError = YoutubeApiException(
          errText,
          statusCode: response.statusCode,
        );
        if (_looksLikeCloudflareOrHtml(rawErr) && attempt < totalAttempts) {
          continue;
        }
        throw lastError;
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
      final extraction =
          parseExtraction(dataMap, fallbackUrl: isUrl ? trimmed : '');

      if (parsedResults.isEmpty && extraction != null) {
        parsedResults.add(extraction.video);
      }

      if (isUrl && extraction != null && extraction.formats.isNotEmpty) {
        _extractionCache[_cacheKey(trimmed)] = extraction;
      }

      return YoutubeQueryResponse(
        isDirectUrl: isUrl,
        results: parsedResults,
        extraction: extraction,
      );
    }

    throw lastError ??
        const YoutubeApiException(
          'Layanan YouTube sementara tidak dapat diakses. Silakan ketuk Coba Lagi.',
        );
  }

  Future<YoutubeExtractionResult> extractDownloadLinks(
    YoutubeVideoItem video, {
    void Function(int attempt, int maxAttempts)? onRetry,
    bool forceRefresh = false,
  }) async {
    final targetUrl = video.url.trim().isNotEmpty
        ? video.url.trim()
        : 'https://www.youtube.com/watch?v=${video.id}';
    final res = await searchOrExtract(
      targetUrl,
      onRetry: onRetry,
      bypassCache: forceRefresh,
    );
    if (res.extraction != null && res.extraction!.formats.isNotEmpty) {
      return res.extraction!;
    }
    throw const YoutubeApiException(
      'Link unduhan MP3/MP4 belum tersedia dari respons server saat ini. Ketuk Coba Lagi beberapa saat lagi.',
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

    http.StreamedResponse? streamed;
    YoutubeApiException? lastErr;
    final dlAttempts = maxAttempts < 2 ? maxAttempts : 2;
    for (var attempt = 1; attempt <= dlAttempts; attempt++) {
      if (attempt > 1) {
        final delayMs = retryBaseDelay.inMilliseconds;
        if (delayMs > 0) {
          await Future<void>.delayed(Duration(milliseconds: delayMs));
        }
      }
      final req = http.Request('GET', uri);
      try {
        final res =
            await _client.send(req).timeout(const Duration(seconds: 45));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          streamed = res;
          break;
        }
        lastErr = YoutubeApiException(
          _friendlyErrorMessage(res.statusCode, ''),
          statusCode: res.statusCode,
        );
        if (!isRetryableStatus(res.statusCode)) throw lastErr;
      } on TimeoutException {
        lastErr = const YoutubeApiException(
          'Unduhan melebihi batas waktu. Silakan coba lagi.',
        );
      } on YoutubeApiException {
        rethrow;
      } catch (_) {
        lastErr = const YoutubeApiException(
          'Gagal memulai unduhan media. Periksa koneksi Anda.',
        );
      }
    }

    if (streamed == null) {
      throw lastErr ??
          const YoutubeApiException(
            'Server media sedang sibuk. Silakan coba unduh kembali.',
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

  static bool _looksLikeCloudflareOrHtml(String text) {
    final lower = text.toLowerCase();
    return lower.contains('cloudflare') ||
        lower.contains('origin web server') ||
        lower.contains('bad gateway') ||
        lower.contains('error code: 5') ||
        lower.contains('invalid or incomplete response') ||
        lower.contains('misconfigured') ||
        lower.contains('<!doctype') ||
        lower.contains('<html');
  }

  static String _friendlyErrorMessage(int statusCode, String body) {
    final extracted = _extractErrorMessage(body);
    if (extracted != null && !_looksLikeCloudflareOrHtml(extracted)) {
      return extracted;
    }
    if (statusCode == 429) {
      return 'Server YouTube sedang membatasi permintaan sementara (HTTP 429). Tunggu beberapa detik lalu ketuk Coba Lagi.';
    }
    if (statusCode == 401 || statusCode == 403) {
      return 'Akses layanan YouTube sementara ditolak server (HTTP $statusCode). Silakan coba beberapa saat lagi.';
    }
    if (isRetryableStatus(statusCode) || _looksLikeCloudflareOrHtml(body)) {
      return 'Server YouTube sempat sibuk atau terblokir Cloudflare (HTTP $statusCode). Sistem sudah mencoba ulang otomatis — silakan ketuk Coba Lagi.';
    }
    return 'Layanan YouTube sementara tidak tersedia (HTTP $statusCode).';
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
