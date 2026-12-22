import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../providers/auth_provider.dart';
import '../providers/detection_provider.dart';
import '../providers/locale_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/youtube_provider.dart';
import '../services/update_checker_service.dart';
import '../widgets/curved_sliding_notch_nav.dart';
import '../widgets/floating_mini_player.dart';
import 'detect_screen.dart';
import 'history_screen.dart';
import 'home_screen.dart';
import 'profile_screen.dart';
import 'youtube_screen.dart';

class MainNavigationScreen extends StatefulWidget {
  final bool enableUpdateCheck;

  const MainNavigationScreen({
    super.key,
    this.enableUpdateCheck = true,
  });

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _currentIndex = 0;
  int _previousIndex = 0;
  ImageSource? _pendingQuickSource;
  int _quickTriggerNonce = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadInitialData();
      if (widget.enableUpdateCheck &&
          !const bool.fromEnvironment('FLUTTER_TEST') &&
          mounted) {
        UpdateCheckerService.checkAndPrompt(context);
      }
    });
  }

  Future<void> _loadInitialData() async {
    final token = context.read<AuthProvider>().accessToken;
    if (token == null || token.isEmpty) return;
    final detProvider = context.read<DetectionProvider>();
    await Future.wait([
      detProvider.loadSummary(token),
      detProvider.loadHistory(token),
    ]);
  }

  void _selectTab(int idx) {
    if (idx == _currentIndex) return;
    HapticFeedback.selectionClick();
    setState(() {
      _previousIndex = _currentIndex;
      _currentIndex = idx;
    });

    final token = context.read<AuthProvider>().accessToken;
    if (token == null || token.isEmpty) return;
    if (idx == 0) {
      context.read<DetectionProvider>().loadSummary(token);
    } else if (idx == 2) {
      context.read<DetectionProvider>().loadHistory(token);
    } else if (idx == 4) {
      context.read<AuthProvider>().refreshProfile();
    }
  }

  void _openDetectWithSource(ImageSource source) {
    HapticFeedback.selectionClick();
    setState(() {
      _previousIndex = _currentIndex;
      _currentIndex = 1;
      _pendingQuickSource = source;
      _quickTriggerNonce++;
    });
  }

  void _openHistoryTab() => _selectTab(2);

  void _openProfileTab() => _selectTab(4);

  Widget _buildActiveScreen() {
    switch (_currentIndex) {
      case 0:
        return KeyedSubtree(
          key: const ValueKey<int>(0),
          child: HomeScreen(
            onQuickCapture: () => _openDetectWithSource(ImageSource.camera),
            onQuickGallery: () => _openDetectWithSource(ImageSource.gallery),
            onViewAllHistory: _openHistoryTab,
            onOpenProfile: _openProfileTab,
          ),
        );
      case 1:
        return KeyedSubtree(
          key: const ValueKey<int>(1),
          child: DetectScreen(
            pendingSource: _pendingQuickSource,
            triggerNonce: _quickTriggerNonce,
            onSourceHandled: () {
              _pendingQuickSource = null;
            },
          ),
        );
      case 2:
        return const KeyedSubtree(
          key: ValueKey<int>(2),
          child: HistoryScreen(),
        );
      case 3:
        return const KeyedSubtree(
          key: ValueKey<int>(3),
          child: YoutubeScreen(),
        );
      case 4:
      default:
        return const KeyedSubtree(
          key: ValueKey<int>(4),
          child: ProfileScreen(),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final movingForward = _currentIndex >= _previousIndex;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final strings = AppStrings.of(context);

    AppPresetPalette palette;
    try {
      palette = context.watch<ThemeProvider>().palette;
    } catch (_) {
      palette = AppTheme.paletteOf(AppThemePreset.emeraldPorcelain);
    }

    YoutubeProvider? ytProvider;
    try {
      ytProvider = context.watch<YoutubeProvider>();
    } catch (_) {
      ytProvider = null;
    }

    final barColor = isDark
        ? palette.surfaceDark.withValues(alpha: 0.97)
        : Colors.white.withValues(alpha: 0.96);
    final inactiveColor =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final borderColor = theme.colorScheme.outline;
    final showMiniPlayer =
        _currentIndex != 3 && ytProvider != null && ytProvider.currentTrack != null;

    return Scaffold(
      extendBody: true,
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) {
          final isIncoming = child.key == ValueKey<int>(_currentIndex);
          final beginOffset = isIncoming
              ? Offset(movingForward ? 0.045 : -0.045, 0)
              : Offset(movingForward ? -0.025 : 0.025, 0);
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: beginOffset,
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          );
        },
        child: _buildActiveScreen(),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showMiniPlayer)
            FloatingMiniPlayer(
              onOpenYoutubeTab: () => _selectTab(3),
              onQuickDownload: () {
                final track = ytProvider?.currentTrack;
                if (track != null) {
                  showYoutubeDownloadDialog(context, track);
                }
              },
            ),
          CurvedSlidingNotchNavBar(
            currentIndex: _currentIndex,
            onTap: _selectTab,
            palette: palette,
            barColor: barColor,
            inactiveColor: inactiveColor,
            borderColor: borderColor,
            items: [
              CurvedNavTabItem(
                icon: LucideIcons.house,
                label: strings.tabHome,
              ),
              CurvedNavTabItem(
                icon: LucideIcons.scanLine,
                label: strings.tabDetect,
              ),
              CurvedNavTabItem(
                icon: LucideIcons.receiptText,
                label: strings.tabHistory,
              ),
              CurvedNavTabItem(
                icon: LucideIcons.circlePlay,
                label: strings.tabYoutube,
                isYoutube: true,
                showPlayingDot: ytProvider?.isPlaying == true,
              ),
              CurvedNavTabItem(
                icon: LucideIcons.userRound,
                label: strings.tabProfile,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
