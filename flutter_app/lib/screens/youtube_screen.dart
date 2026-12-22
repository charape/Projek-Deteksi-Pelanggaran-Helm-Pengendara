import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/theme/app_theme.dart';
import '../models/youtube_models.dart';
import '../providers/locale_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/youtube_provider.dart';
import '../widgets/brand_logos.dart';

/// Dialog pemilihan format & kualitas MP3/MP4 memakai hasil ekstraksi API YouTube Downloader.
/// Mendukung auto-retry saat Cloudflare/server sempat sibuk serta tombol Coba Lagi langsung di sheet.
Future<void> showYoutubeDownloadDialog(
  BuildContext context,
  YoutubeVideoItem video,
) async {
  final yt = context.read<YoutubeProvider>();
  Future<YoutubeExtractionResult?> extractedFuture = yt.extractFormats(video);

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetCtx) {
      return StatefulBuilder(
        builder: (stCtx, setSheetState) {
          return FutureBuilder<YoutubeExtractionResult?>(
            future: extractedFuture,
            builder: (ctx, snap) {
              final ytLive = ctx.watch<YoutubeProvider>();
              final theme = Theme.of(ctx);
              final isDark = theme.brightness == Brightness.dark;
              final loading = snap.connectionState == ConnectionState.waiting;
              final extraction = snap.data;
              final formats =
                  extraction?.formats ?? const <YoutubeFormatOption>[];

              return Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade400,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Unduh Media (MP3 / MP4)',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      video.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.lightTextSecondary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (loading)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Column(
                          children: [
                            const CircularProgressIndicator(),
                            const SizedBox(height: 12),
                            Text(
                              ytLive.retryStatus ??
                                  'Mengekstrak link MP3 & MP4 dari server...',
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      )
                    else if (formats.isEmpty)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.violation.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color:
                                    AppColors.violation.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  LucideIcons.cloudOff,
                                  color: AppColors.violation,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    ytLive.errorMessage ??
                                        'Server sempat sibuk atau terblokir sementara. Ketuk Coba Lagi untuk mengulang ekstraksi.',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: AppColors.violation,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: () {
                              setSheetState(() {
                                extractedFuture = yt.extractFormats(
                                  video,
                                  forceRefresh: true,
                                );
                              });
                            },
                            icon: const Icon(LucideIcons.refreshCw, size: 17),
                            label: const Text('Coba Lagi'),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () async {
                                    await Clipboard.setData(
                                      ClipboardData(text: video.url),
                                    );
                                    if (!ctx.mounted) return;
                                    Navigator.of(ctx).pop();
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'URL video YouTube disalin.',
                                        ),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                  },
                                  icon: const Icon(LucideIcons.copy, size: 16),
                                  label: const Text(
                                    'Salin URL',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () async {
                                    await Share.share(
                                      '${video.title}\n${video.url}',
                                    );
                                  },
                                  icon: const Icon(
                                    LucideIcons.share2,
                                    size: 16,
                                  ),
                                  label: const Text(
                                    'Bagikan',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      )
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 340),
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: formats.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (c, idx) {
                            final opt = formats[idx];
                            return Card(
                              child: ListTile(
                                leading: Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: (opt.isAudio
                                            ? AppColors.compliant
                                            : theme.colorScheme.primary)
                                        .withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    opt.isAudio
                                        ? LucideIcons.music2
                                        : LucideIcons.film,
                                    color: opt.isAudio
                                        ? AppColors.compliant
                                        : theme.colorScheme.primary,
                                    size: 20,
                                  ),
                                ),
                                title: Text(
                                  opt.displayLabel,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                subtitle: Text(
                                  opt.isAudio
                                      ? 'Audio siap putar offline'
                                      : 'Video MP4 kualitas pilihan',
                                ),
                                trailing: FilledButton(
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(76, 38),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                  ),
                                  onPressed: () async {
                                    Navigator.of(ctx).pop();
                                    final saved = await yt.startDownload(
                                      video: video,
                                      option: opt,
                                    );
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          saved != null
                                              ? 'Berhasil mengunduh ${saved.title} (${saved.format.toUpperCase()})'
                                              : (yt.errorMessage ??
                                                  'Gagal mengunduh media.'),
                                        ),
                                        backgroundColor: saved != null
                                            ? AppColors.compliant
                                            : AppColors.violation,
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                  },
                                  child: const Text('Unduh'),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              );
            },
          );
        },
      );
    },
  );
}

class YoutubeScreen extends StatefulWidget {
  const YoutubeScreen({super.key});

  @override
  State<YoutubeScreen> createState() => _YoutubeScreenState();
}

class _YoutubeScreenState extends State<YoutubeScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _searchCtrl = TextEditingController();

  static const List<String> _quickChips = [
    'lofi hip hop',
    'musik santai',
    'berita lalu lintas indonesia',
    'akustik santai',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitSearch([String? overrideQuery]) async {
    final q = (overrideQuery ?? _searchCtrl.text).trim();
    if (q.isEmpty) return;
    if (overrideQuery != null) {
      _searchCtrl.text = overrideQuery;
    }
    FocusScope.of(context).unfocus();
    final yt = context.read<YoutubeProvider>();
    final res = await yt.searchOrPaste(q);
    if (!mounted) return;
    if (res != null && res.isDirectUrl && res.extraction != null) {
      await showYoutubeDownloadDialog(context, res.extraction!.video);
    }
  }

  @override
  Widget build(BuildContext context) {
    final yt = context.watch<YoutubeProvider>();
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    AppPresetPalette palette;
    try {
      palette = context.watch<ThemeProvider>().palette;
    } catch (_) {
      palette = AppTheme.paletteOf(AppThemePreset.emeraldPorcelain);
    }

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const YouTubeBrandLogo(size: 24),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                strings.isEn ? 'YouTube Music' : 'Musik YouTube',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(99),
              ),
              child: const Text(
                'MP3 / MP4',
                style: TextStyle(
                  color: Color(0xFFEF4444),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: theme.colorScheme.primary,
          labelColor: theme.colorScheme.primary,
          unselectedLabelColor: isDark
              ? AppColors.darkTextSecondary
              : AppColors.lightTextSecondary,
          tabs: [
            Tab(
              icon: const Icon(LucideIcons.search, size: 18),
              text: strings.ytExploreTab,
            ),
            Tab(
              icon: Badge(
                isLabelVisible: yt.downloads.isNotEmpty,
                label: Text('${yt.downloads.length}'),
                child: const Icon(LucideIcons.download, size: 18),
              ),
              text: strings.ytDownloadsTab,
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: TabBarView(
          controller: _tabController,
          children: [
            _buildExploreTab(context, yt, strings, palette),
            _buildDownloadsTab(context, yt, strings),
          ],
        ),
      ),
    );
  }

  Widget _buildExploreTab(
    BuildContext context,
    YoutubeProvider yt,
    AppStrings strings,
    AppPresetPalette palette,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return ListView(
      physics: AppTheme.platformScrollPhysics,
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 120),
      children: [
        // Input Pencarian atau URL YouTube
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _submitSearch(),
                decoration: InputDecoration(
                  hintText: strings.ytSearchHint,
                  prefixIcon: const Icon(LucideIcons.search),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() {});
                          },
                          icon: const Icon(LucideIcons.x),
                        )
                      : null,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444),
                foregroundColor: Colors.white,
                minimumSize: const Size(62, 50),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              onPressed: yt.isSearching ? null : () => _submitSearch(),
              child: yt.isSearching
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : Text(strings.isEn ? 'Search' : 'Cari'),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Chip Saran Cepat
        SizedBox(
          height: 36,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _quickChips.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, idx) {
              final chip = _quickChips[idx];
              return ActionChip(
                label: Text(chip, style: const TextStyle(fontSize: 12)),
                onPressed: yt.isSearching ? null : () => _submitSearch(chip),
              );
            },
          ),
        ),

        // Progress Bar Unduhan Nyata
        if (yt.isDownloading) ...[
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        LucideIcons.download,
                        size: 18,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Mengunduh: ${yt.downloadingLabel}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        '${(yt.downloadProgress * 100).round()}%',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: yt.downloadProgress.clamp(0.0, 1.0),
                      minHeight: 7,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],

        // Kartu Pemutar Aktif (Video / Audio Mode)
        if (yt.currentTrack != null) ...[
          const SizedBox(height: 16),
          _ActivePlayerCard(
            yt: yt,
            palette: palette,
            onDownload: () => showYoutubeDownloadDialog(context, yt.currentTrack!),
          ),
        ],

        // Pesan Error Defensif
        if (yt.errorMessage != null) ...[
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  const Icon(LucideIcons.triangleAlert, color: AppColors.violation),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      yt.errorMessage!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],

        const SizedBox(height: 16),
        if (yt.results.isEmpty && !yt.isSearching)
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
              child: Column(
                children: [
                  const YouTubeBrandLogo(size: 40),
                  const SizedBox(height: 12),
                  Text(
                    'Cari Video atau Tempel Link YouTube',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Terhubung langsung ke API YouTube Downloader untuk pencarian judul lagu maupun ekstraksi link unduhan MP3 & MP4.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          ...yt.results.map(
            (video) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _YoutubeResultTile(
                video: video,
                isActive: yt.currentTrack?.id == video.id,
                onPlay: () => yt.selectAndPlayTrack(video),
                onDownload: () => showYoutubeDownloadDialog(context, video),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildDownloadsTab(
    BuildContext context,
    YoutubeProvider yt,
    AppStrings strings,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (yt.downloads.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.folderDown,
                size: 48,
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
              ),
              const SizedBox(height: 12),
              Text(
                strings.ytNoDownloads,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'File MP3 dan MP4 yang Anda unduh dari tab Jelajah akan tampil di sini.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.lightTextSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      physics: AppTheme.platformScrollPhysics,
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 120),
      itemCount: yt.downloads.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (ctx, idx) {
        final rec = yt.downloads[idx];
        return Card(
          child: ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            leading: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: (rec.isAudio
                        ? AppColors.compliant
                        : theme.colorScheme.primary)
                    .withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                rec.isAudio ? LucideIcons.music2 : LucideIcons.film,
                color: rec.isAudio
                    ? AppColors.compliant
                    : theme.colorScheme.primary,
              ),
            ),
            title: Text(
              rec.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              '${rec.format.toUpperCase()} • ${rec.quality} • ${rec.readableSize}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Putar',
                  onPressed: () => yt.playDownloadedRecord(rec),
                  icon: Icon(LucideIcons.play, color: theme.colorScheme.primary),
                ),
                IconButton(
                  tooltip: 'Bagikan',
                  onPressed: () async {
                    if (rec.filePath.isNotEmpty) {
                      await Share.shareXFiles([XFile(rec.filePath)], text: rec.title);
                    } else if (rec.downloadUrl.isNotEmpty) {
                      await Share.share('${rec.title}\n${rec.downloadUrl}');
                    }
                  },
                  icon: const Icon(LucideIcons.share2, size: 18),
                ),
                IconButton(
                  tooltip: 'Hapus',
                  onPressed: () => yt.deleteDownload(rec.id),
                  icon: const Icon(
                    LucideIcons.trash2,
                    size: 18,
                    color: AppColors.violation,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ActivePlayerCard extends StatelessWidget {
  final YoutubeProvider yt;
  final AppPresetPalette palette;
  final VoidCallback onDownload;

  const _ActivePlayerCard({
    required this.yt,
    required this.palette,
    required this.onDownload,
  });

  @override
  Widget build(BuildContext context) {
    final track = yt.currentTrack!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isVideoMode = yt.playbackMode == YoutubePlaybackMode.video;

    return Container(
      decoration: BoxDecoration(
        gradient: isDark ? palette.heroDarkGradient : palette.heroLightGradient,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Toggle Mode Audio / Video
              SegmentedButton<YoutubePlaybackMode>(
                style: SegmentedButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.12),
                  foregroundColor: Colors.white,
                  selectedBackgroundColor: Colors.white,
                  selectedForegroundColor: Colors.black87,
                  visualDensity: VisualDensity.compact,
                ),
                segments: const [
                  ButtonSegment(
                    value: YoutubePlaybackMode.audio,
                    label: Text('Audio', style: TextStyle(fontSize: 12)),
                    icon: Icon(LucideIcons.headphones, size: 15),
                  ),
                  ButtonSegment(
                    value: YoutubePlaybackMode.video,
                    label: Text('Video', style: TextStyle(fontSize: 12)),
                    icon: Icon(LucideIcons.video, size: 15),
                  ),
                ],
                selected: {yt.playbackMode},
                onSelectionChanged: (s) => yt.setPlaybackMode(s.first),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Tutup',
                onPressed: yt.stopAndClosePlayer,
                icon: const Icon(LucideIcons.x, color: Colors.white, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (isVideoMode && track.thumbnail.isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.network(
                      track.thumbnail,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(color: Colors.black26),
                    ),
                    Center(
                      child: InkWell(
                        onTap: yt.togglePlayPause,
                        child: Container(
                          width: 54,
                          height: 54,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.65),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            yt.isPlaying ? LucideIcons.pause : LucideIcons.play,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 60,
                    height: 60,
                    child: track.thumbnail.isNotEmpty
                        ? Image.network(
                            track.thumbnail,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                Container(color: Colors.white12),
                          )
                        : Container(
                            color: Colors.white12,
                            child: const Icon(
                              LucideIcons.music2,
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        track.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        track.channel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.78),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          if (yt.retryStatus != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    yt.retryStatus!,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.92),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ] else if (yt.playerStatusMessage != null) ...[
            const SizedBox(height: 8),
            Text(
              yt.playerStatusMessage!,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.85),
                fontSize: 11.5,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black87,
                  minimumSize: const Size(106, 40),
                ),
                onPressed: yt.isExtracting ? null : yt.togglePlayPause,
                icon: Icon(
                  yt.isExtracting
                      ? LucideIcons.loader
                      : (yt.hasActiveStream
                          ? (yt.isPlaying
                              ? LucideIcons.pause
                              : LucideIcons.play)
                          : LucideIcons.refreshCw),
                  size: 16,
                ),
                label: Text(
                  yt.isExtracting
                      ? 'Memuat...'
                      : (yt.hasActiveStream
                          ? (yt.isPlaying ? 'Jeda' : 'Putar')
                          : 'Coba Lagi'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.white.withValues(alpha: 0.14),
                    side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
                    minimumSize: const Size(100, 40),
                  ),
                  onPressed: onDownload,
                  icon: const Icon(LucideIcons.download, size: 16),
                  label: const Text('Unduh MP3/MP4'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _YoutubeResultTile extends StatelessWidget {
  final YoutubeVideoItem video;
  final bool isActive;
  final VoidCallback onPlay;
  final VoidCallback onDownload;

  const _YoutubeResultTile({
    required this.video,
    required this.isActive,
    required this.onPlay,
    required this.onDownload,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isActive
              ? theme.colorScheme.primary
              : theme.colorScheme.outline,
          width: isActive ? 1.6 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onPlay,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 96,
                      height: 62,
                      child: video.thumbnail.isNotEmpty
                          ? Image.network(
                              video.thumbnail,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Container(
                                color: Colors.black12,
                                child: const Icon(LucideIcons.circlePlay),
                              ),
                            )
                          : Container(
                              color: Colors.black12,
                              child: const Icon(LucideIcons.circlePlay),
                            ),
                    ),
                  ),
                  if (video.duration.isNotEmpty)
                    Positioned(
                      right: 4,
                      bottom: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          video.duration,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      video.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        video.channel,
                        if (video.views.isNotEmpty) video.views,
                      ].join(' • '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.lightTextSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Unduh MP3/MP4',
                onPressed: onDownload,
                icon: Icon(
                  LucideIcons.download,
                  size: 19,
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
