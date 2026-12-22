import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../models/youtube_models.dart';
import '../services/storage_service.dart';
import '../services/youtube_service.dart';

enum YoutubePlaybackMode { audio, video }

class YoutubeProvider extends ChangeNotifier {
  final YoutubeService _service;
  final StorageService _storageService;
  AudioPlayer? _audioPlayer;
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;

  List<YoutubeVideoItem> _results = const [];
  List<YoutubeDownloadRecord> _downloads = const [];
  YoutubeVideoItem? _currentTrack;
  YoutubeExtractionResult? _currentExtraction;
  YoutubePlaybackMode _playbackMode = YoutubePlaybackMode.audio;

  bool _isSearching = false;
  bool _isExtracting = false;
  bool _isPlaying = false;
  bool _hasActiveStream = false;
  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  String _downloadingLabel = '';
  String? _errorMessage;
  String? _retryStatus;
  String? _playerStatusMessage;
  String _lastQuery = '';

  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  YoutubeProvider({
    YoutubeService? service,
    StorageService? storageService,
  })  : _service = service ?? YoutubeService(),
        _storageService = storageService ?? StorageService();

  List<YoutubeVideoItem> get results => _results;
  List<YoutubeDownloadRecord> get downloads => _downloads;
  YoutubeVideoItem? get currentTrack => _currentTrack;
  YoutubeExtractionResult? get currentExtraction => _currentExtraction;
  YoutubePlaybackMode get playbackMode => _playbackMode;

  bool get isSearching => _isSearching;
  bool get isExtracting => _isExtracting;
  bool get isPlaying => _isPlaying;
  bool get hasActiveStream => _hasActiveStream;
  bool get isDownloading => _isDownloading;
  double get downloadProgress => _downloadProgress;
  String get downloadingLabel => _downloadingLabel;
  String? get errorMessage => _errorMessage;
  String? get retryStatus => _retryStatus;
  String? get playerStatusMessage => _playerStatusMessage;
  String get lastQuery => _lastQuery;
  Duration get position => _position;
  Duration get duration => _duration;

  void _ensureAudioPlayer() {
    if (_audioPlayer != null) return;
    try {
      final player = AudioPlayer();
      _audioPlayer = player;
      _stateSub = player.onPlayerStateChanged.listen((state) {
        final playing = state == PlayerState.playing;
        if (playing != _isPlaying) {
          _isPlaying = playing;
          notifyListeners();
        }
      });
      _posSub = player.onPositionChanged.listen((pos) {
        _position = pos;
        notifyListeners();
      });
      _durSub = player.onDurationChanged.listen((dur) {
        _duration = dur;
        notifyListeners();
      });
    } catch (_) {
      // Aman di environment flutter test tanpa audio plugin.
    }
  }

  Future<void> loadDownloads() async {
    try {
      final raw = await _storageService.getYoutubeDownloadsJson();
      if (raw == null || raw.isEmpty) return;
      final list = jsonDecode(raw);
      if (list is List) {
        _downloads = list
            .whereType<Map<String, dynamic>>()
            .map(YoutubeDownloadRecord.fromJson)
            .toList();
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> _persistDownloads() async {
    try {
      final encoded = jsonEncode(_downloads.map((d) => d.toJson()).toList());
      await _storageService.saveYoutubeDownloadsJson(encoded);
    } catch (_) {}
  }

  void setPlaybackMode(YoutubePlaybackMode mode) {
    if (_playbackMode == mode) return;
    _playbackMode = mode;
    notifyListeners();
  }

  Future<YoutubeQueryResponse?> searchOrPaste(String input) async {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;

    _lastQuery = trimmed;
    _isSearching = true;
    _errorMessage = null;
    _retryStatus = null;
    notifyListeners();

    try {
      final res = await _service.searchOrExtract(
        trimmed,
        onRetry: (attempt, total) {
          _retryStatus = 'Server sibuk, mencoba ulang otomatis ($attempt/$total)...';
          notifyListeners();
        },
      );
      _results = res.results;
      if (res.extraction != null) {
        _currentExtraction = res.extraction;
        _currentTrack = res.extraction!.video;
      }
      _isSearching = false;
      _retryStatus = null;
      notifyListeners();
      return res;
    } on YoutubeApiException catch (e) {
      _isSearching = false;
      _retryStatus = null;
      _errorMessage = e.message;
      notifyListeners();
      return null;
    } catch (_) {
      _isSearching = false;
      _retryStatus = null;
      _errorMessage = 'Gagal mengambil hasil YouTube.';
      notifyListeners();
      return null;
    }
  }

  Future<YoutubeExtractionResult?> extractFormats(
    YoutubeVideoItem video, {
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        _currentExtraction != null &&
        _currentExtraction!.video.url == video.url &&
        _currentExtraction!.formats.isNotEmpty) {
      return _currentExtraction;
    }

    _isExtracting = true;
    _errorMessage = null;
    _retryStatus = null;
    notifyListeners();

    try {
      final extracted = await _service.extractDownloadLinks(
        video,
        forceRefresh: forceRefresh,
        onRetry: (attempt, total) {
          _retryStatus = 'Server sempat terblokir, mencoba ulang ($attempt/$total)...';
          notifyListeners();
        },
      );
      _currentExtraction = extracted;
      _isExtracting = false;
      _retryStatus = null;
      notifyListeners();
      return extracted;
    } on YoutubeApiException catch (e) {
      _isExtracting = false;
      _retryStatus = null;
      _errorMessage = e.message;
      notifyListeners();
      return null;
    } catch (_) {
      _isExtracting = false;
      _retryStatus = null;
      _errorMessage = 'Gagal mengekstrak link unduh MP3/MP4. Silakan ketuk Coba Lagi.';
      notifyListeners();
      return null;
    }
  }

  Future<void> selectAndPlayTrack(
    YoutubeVideoItem video, {
    YoutubePlaybackMode? mode,
    bool forceRefresh = false,
  }) async {
    if (mode != null) {
      _playbackMode = mode;
    }
    _currentTrack = video;
    _position = Duration.zero;
    _duration = Duration.zero;
    _isPlaying = false;
    _hasActiveStream = false;
    _playerStatusMessage = 'Menyiapkan stream audio...';
    notifyListeners();

    // Coba ekstrak link audio langsung (dengan auto-retry Cloudflare 502/520 di service).
    final extracted = await extractFormats(video, forceRefresh: forceRefresh);
    final streamUrl = extracted?.audioUrl ?? extracted?.videoUrl;

    if (streamUrl != null && streamUrl.isNotEmpty) {
      _ensureAudioPlayer();
      try {
        await _audioPlayer?.stop();
        await _audioPlayer?.play(UrlSource(streamUrl));
        _hasActiveStream = true;
        _isPlaying = true;
        _playerStatusMessage = null;
        notifyListeners();
        return;
      } catch (_) {
        _hasActiveStream = false;
        _isPlaying = false;
        _playerStatusMessage =
            'Stream belum dapat diputar langsung. Ketuk Unduh MP3/MP4 untuk menyimpan file.';
      }
    } else {
      // Jangan tampilkan status "Jeda" palsu jika stream belum siap; arahkan ke tombol Coba Lagi.
      _hasActiveStream = false;
      _isPlaying = false;
      _playerStatusMessage = _errorMessage ??
          'Server sempat sibuk saat menyiapkan stream. Ketuk Coba Lagi.';
    }
    notifyListeners();
  }

  Future<void> playDownloadedRecord(YoutubeDownloadRecord record) async {
    _currentTrack = YoutubeVideoItem(
      id: record.id,
      title: record.title,
      channel: record.channel,
      thumbnail: record.thumbnail,
      url: record.sourceUrl,
    );
    _playbackMode =
        record.isAudio ? YoutubePlaybackMode.audio : YoutubePlaybackMode.video;
    _playerStatusMessage = null;
    notifyListeners();

    _ensureAudioPlayer();
    try {
      await _audioPlayer?.stop();
      if (!kIsWeb && record.filePath.isNotEmpty && File(record.filePath).existsSync()) {
        await _audioPlayer?.play(DeviceFileSource(record.filePath));
      } else if (record.downloadUrl.isNotEmpty) {
        await _audioPlayer?.play(UrlSource(record.downloadUrl));
      }
      _hasActiveStream = true;
      _isPlaying = true;
    } catch (_) {
      _hasActiveStream = false;
      _isPlaying = false;
      _playerStatusMessage = 'Gagal memutar file. Coba ketuk ulang.';
    }
    notifyListeners();
  }

  Future<void> togglePlayPause() async {
    if (_currentTrack == null) return;
    if (!_hasActiveStream) {
      await selectAndPlayTrack(_currentTrack!, forceRefresh: true);
      return;
    }
    if (_isPlaying) {
      try {
        await _audioPlayer?.pause();
      } catch (_) {}
      _isPlaying = false;
    } else {
      try {
        await _audioPlayer?.resume();
      } catch (_) {}
      _isPlaying = true;
    }
    notifyListeners();
  }

  Future<void> seekTo(Duration target) async {
    _position = target;
    try {
      await _audioPlayer?.seek(target);
    } catch (_) {}
    notifyListeners();
  }

  Future<void> stopAndClosePlayer() async {
    try {
      await _audioPlayer?.stop();
    } catch (_) {}
    _isPlaying = false;
    _hasActiveStream = false;
    _currentTrack = null;
    _position = Duration.zero;
    _duration = Duration.zero;
    _playerStatusMessage = null;
    _retryStatus = null;
    notifyListeners();
  }

  Future<YoutubeDownloadRecord?> startDownload({
    required YoutubeVideoItem video,
    required YoutubeFormatOption option,
  }) async {
    _isDownloading = true;
    _downloadProgress = 0.0;
    _downloadingLabel = '${video.title} (${option.format.toUpperCase()} ${option.quality})';
    _errorMessage = null;
    notifyListeners();

    try {
      final record = await _service.downloadMedia(
        video: video,
        option: option,
        onProgress: (p) {
          _downloadProgress = p;
          notifyListeners();
        },
      );
      _downloads = [record, ..._downloads];
      await _persistDownloads();
      _isDownloading = false;
      _downloadProgress = 1.0;
      notifyListeners();
      return record;
    } on YoutubeApiException catch (e) {
      _isDownloading = false;
      _errorMessage = e.message;
      notifyListeners();
      return null;
    } catch (_) {
      _isDownloading = false;
      _errorMessage = 'Gagal mengunduh file media.';
      notifyListeners();
      return null;
    }
  }

  Future<void> deleteDownload(String id) async {
    final target = _downloads.where((d) => d.id == id).toList();
    if (!kIsWeb) {
      for (final d in target) {
        if (d.filePath.isNotEmpty) {
          try {
            final f = File(d.filePath);
            if (await f.exists()) {
              await f.delete();
            }
          } catch (_) {}
        }
      }
    }
    _downloads = _downloads.where((d) => d.id != id).toList();
    await _persistDownloads();
    notifyListeners();
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    try {
      _audioPlayer?.dispose();
    } catch (_) {}
    super.dispose();
  }
}
