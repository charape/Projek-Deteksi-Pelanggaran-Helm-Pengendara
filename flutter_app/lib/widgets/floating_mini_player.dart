import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../providers/youtube_provider.dart';

/// Floating Mini Music Player yang muncul di atas bottom nav bar pada tab selain YouTube.
class FloatingMiniPlayer extends StatefulWidget {
  final VoidCallback onOpenYoutubeTab;
  final VoidCallback onQuickDownload;

  const FloatingMiniPlayer({
    super.key,
    required this.onOpenYoutubeTab,
    required this.onQuickDownload,
  });

  @override
  State<FloatingMiniPlayer> createState() => _FloatingMiniPlayerState();
}

class _FloatingMiniPlayerState extends State<FloatingMiniPlayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _eqController;

  @override
  void initState() {
    super.initState();
    _eqController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _eqController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    YoutubeProvider? yt;
    try {
      yt = context.watch<YoutubeProvider>();
    } catch (_) {
      return const SizedBox.shrink();
    }

    final track = yt.currentTrack;
    if (track == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final disableAnim = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
      child: Material(
        color: isDark
            ? theme.colorScheme.surface.withValues(alpha: 0.96)
            : Colors.white.withValues(alpha: 0.97),
        elevation: 8,
        shadowColor: Colors.black.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(18),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: theme.colorScheme.primary.withValues(alpha: 0.35),
              width: 1.1,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: widget.onOpenYoutubeTab,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 42,
                      height: 42,
                      child: track.thumbnail.isNotEmpty
                          ? Image.network(
                              track.thumbnail,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => _thumbPlaceholder(theme),
                            )
                          : _thumbPlaceholder(theme),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (yt.isPlaying && !disableAnim) ...[
                              AnimatedBuilder(
                                animation: _eqController,
                                builder: (_, _) => _MiniEqualizerBars(
                                  t: _eqController.value,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                              const SizedBox(width: 6),
                            ],
                            Expanded(
                              child: Text(
                                track.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          track.channel,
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
                    visualDensity: VisualDensity.compact,
                    tooltip: yt.isPlaying ? 'Jeda' : 'Putar',
                    onPressed: yt.togglePlayPause,
                    icon: Icon(
                      yt.isPlaying ? LucideIcons.pause : LucideIcons.play,
                      size: 19,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Unduh MP3/MP4',
                    onPressed: widget.onQuickDownload,
                    icon: const Icon(LucideIcons.download, size: 18),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Tutup Pemutar',
                    onPressed: yt.stopAndClosePlayer,
                    icon: const Icon(LucideIcons.x, size: 18),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _thumbPlaceholder(ThemeData theme) => Container(
        color: theme.colorScheme.primary.withValues(alpha: 0.16),
        child: Icon(LucideIcons.music2, color: theme.colorScheme.primary, size: 20),
      );
}

class _MiniEqualizerBars extends StatelessWidget {
  final double t;
  final Color color;

  const _MiniEqualizerBars({required this.t, required this.color});

  @override
  Widget build(BuildContext context) {
    final h1 = 4.0 + 9.0 * (0.5 + 0.5 * math.sin(t * 2 * math.pi));
    final h2 = 4.0 + 9.0 * (0.5 + 0.5 * math.sin((t + 0.33) * 2 * math.pi));
    final h3 = 4.0 + 9.0 * (0.5 + 0.5 * math.sin((t + 0.66) * 2 * math.pi));
    return SizedBox(
      width: 14,
      height: 14,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(width: 3, height: h1, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
          Container(width: 3, height: h2, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
          Container(width: 3, height: h3, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
        ],
      ),
    );
  }
}
