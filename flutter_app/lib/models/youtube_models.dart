class YoutubeVideoItem {
  final String id;
  final String title;
  final String channel;
  final String duration;
  final String views;
  final String uploadDate;
  final String thumbnail;
  final String url;
  final String description;

  const YoutubeVideoItem({
    required this.id,
    required this.title,
    this.channel = '',
    this.duration = '',
    this.views = '',
    this.uploadDate = '',
    this.thumbnail = '',
    required this.url,
    this.description = '',
  });

  factory YoutubeVideoItem.fromJson(Map<String, dynamic> json) {
    final rawId = (json['videoId'] ?? json['id'] ?? '').toString().trim();
    final rawUrl = (json['url'] ?? '').toString().trim();
    final resolvedUrl = rawUrl.isNotEmpty
        ? rawUrl
        : (rawId.isNotEmpty ? 'https://www.youtube.com/watch?v=$rawId' : '');
    final rawThumb = (json['thumbnail'] ??
            json['thumb'] ??
            json['image'] ??
            (rawId.isNotEmpty
                ? 'https://i.ytimg.com/vi/$rawId/hqdefault.jpg'
                : ''))
        .toString()
        .trim();

    return YoutubeVideoItem(
      id: rawId.isNotEmpty ? rawId : resolvedUrl,
      title: (json['title'] ?? 'Video YouTube').toString().trim(),
      channel: (json['channel'] ??
              json['author'] ??
              json['uploader'] ??
              'YouTube')
          .toString()
          .trim(),
      duration: (json['duration'] ?? json['timestamp'] ?? '').toString().trim(),
      views: (json['views'] ?? '').toString().trim(),
      uploadDate:
          (json['upload_date'] ?? json['ago'] ?? json['published'] ?? '')
              .toString()
              .trim(),
      thumbnail: rawThumb,
      url: resolvedUrl,
      description: (json['description'] ?? '').toString().trim(),
    );
  }
}

class YoutubeFormatOption {
  final String format; // 'mp3' atau 'mp4'
  final String quality;
  final String downloadUrl;
  final String sizeLabel;

  const YoutubeFormatOption({
    required this.format,
    required this.quality,
    required this.downloadUrl,
    this.sizeLabel = '',
  });

  bool get isAudio => format.toLowerCase() == 'mp3';
  bool get isVideo => format.toLowerCase() == 'mp4';

  String get displayLabel {
    final prefix = isAudio ? 'MP3 Audio' : 'MP4 Video';
    if (sizeLabel.isNotEmpty) {
      return '$prefix • $quality ($sizeLabel)';
    }
    return '$prefix • $quality';
  }
}

class YoutubeExtractionResult {
  final YoutubeVideoItem video;
  final String? audioUrl;
  final String? videoUrl;
  final List<YoutubeFormatOption> formats;

  const YoutubeExtractionResult({
    required this.video,
    this.audioUrl,
    this.videoUrl,
    this.formats = const [],
  });

  List<YoutubeFormatOption> get audioFormats =>
      formats.where((f) => f.isAudio).toList();

  List<YoutubeFormatOption> get videoFormats =>
      formats.where((f) => f.isVideo).toList();
}

class YoutubeQueryResponse {
  final bool isDirectUrl;
  final List<YoutubeVideoItem> results;
  final YoutubeExtractionResult? extraction;

  const YoutubeQueryResponse({
    required this.isDirectUrl,
    this.results = const [],
    this.extraction,
  });
}

class YoutubeDownloadRecord {
  final String id;
  final String title;
  final String channel;
  final String thumbnail;
  final String format;
  final String quality;
  final String filePath;
  final String sourceUrl;
  final String downloadUrl;
  final int fileSizeBytes;
  final DateTime createdAt;

  const YoutubeDownloadRecord({
    required this.id,
    required this.title,
    required this.channel,
    required this.thumbnail,
    required this.format,
    required this.quality,
    required this.filePath,
    required this.sourceUrl,
    required this.downloadUrl,
    required this.fileSizeBytes,
    required this.createdAt,
  });

  bool get isAudio => format.toLowerCase() == 'mp3';

  String get readableSize {
    if (fileSizeBytes <= 0) return 'Tersimpan';
    final mb = fileSizeBytes / (1024 * 1024);
    if (mb >= 1) return '${mb.toStringAsFixed(1)} MB';
    final kb = fileSizeBytes / 1024;
    return '${kb.toStringAsFixed(0)} KB';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'channel': channel,
        'thumbnail': thumbnail,
        'format': format,
        'quality': quality,
        'file_path': filePath,
        'source_url': sourceUrl,
        'download_url': downloadUrl,
        'file_size_bytes': fileSizeBytes,
        'created_at': createdAt.toIso8601String(),
      };

  factory YoutubeDownloadRecord.fromJson(Map<String, dynamic> json) {
    return YoutubeDownloadRecord(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? 'Media').toString(),
      channel: (json['channel'] ?? 'YouTube').toString(),
      thumbnail: (json['thumbnail'] ?? '').toString(),
      format: (json['format'] ?? 'mp3').toString(),
      quality: (json['quality'] ?? '128kbps').toString(),
      filePath: (json['file_path'] ?? '').toString(),
      sourceUrl: (json['source_url'] ?? '').toString(),
      downloadUrl: (json['download_url'] ?? '').toString(),
      fileSizeBytes: (json['file_size_bytes'] as num?)?.toInt() ?? 0,
      createdAt:
          DateTime.tryParse((json['created_at'] ?? '').toString()) ??
              DateTime.now(),
    );
  }
}
