import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../providers/auth_provider.dart';
import '../providers/detection_provider.dart';
import 'detect_screen.dart';
import 'history_screen.dart';
import 'home_screen.dart';
import 'profile_screen.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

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
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadInitialData());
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
    } else if (idx == 3) {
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

  Widget _buildActiveScreen() {
    switch (_currentIndex) {
      case 0:
        return KeyedSubtree(
          key: const ValueKey<int>(0),
          child: HomeScreen(
            onQuickCapture: () => _openDetectWithSource(ImageSource.camera),
            onQuickGallery: () => _openDetectWithSource(ImageSource.gallery),
            onViewAllHistory: _openHistoryTab,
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
      default:
        return const KeyedSubtree(
          key: ValueKey<int>(3),
          child: ProfileScreen(),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final movingForward = _currentIndex >= _previousIndex;

    return Scaffold(
      extendBody: true,
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) {
          final isIncoming = child.key == ValueKey<int>(_currentIndex);
          final beginOffset = isIncoming
              ? Offset(movingForward ? 0.06 : -0.06, 0)
              : Offset(movingForward ? -0.04 : 0.04, 0);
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
      bottomNavigationBar: _AnimatedFloatingNavBar(
        currentIndex: _currentIndex,
        onTap: _selectTab,
      ),
    );
  }
}

class _NavItemData {
  final IconData icon;
  final String label;

  const _NavItemData({required this.icon, required this.label});
}

class _AnimatedFloatingNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;

  const _AnimatedFloatingNavBar({
    required this.currentIndex,
    required this.onTap,
  });

  static const _items = <_NavItemData>[
    _NavItemData(icon: LucideIcons.house, label: 'Beranda'),
    _NavItemData(icon: LucideIcons.scanLine, label: 'Deteksi'),
    _NavItemData(icon: LucideIcons.receiptText, label: 'Riwayat'),
    _NavItemData(icon: LucideIcons.userRound, label: 'Profil'),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dockBg = isDark
        ? AppColors.darkSurfaceElevated.withValues(alpha: 0.96)
        : AppColors.lightSurface.withValues(alpha: 0.97);
    final dockBorder = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final activePillBg = isDark
        ? AppColors.primaryBlue.withValues(alpha: 0.28)
        : AppColors.navy.withValues(alpha: 0.11);
    final activeColor = isDark ? AppColors.primaryBlueDark : AppColors.navy;
    final inactiveColor =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Container(
          height: 68,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: dockBg,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: dockBorder, width: 1.1),
            boxShadow: [
              BoxShadow(
                color: isDark
                    ? Colors.black.withValues(alpha: 0.45)
                    : AppColors.navy.withValues(alpha: 0.10),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: List.generate(_items.length, (idx) {
              final item = _items[idx];
              final selected = idx == currentIndex;
              return Expanded(
                child: Semantics(
                  selected: selected,
                  button: true,
                  label: item.label,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => onTap(idx),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                      decoration: BoxDecoration(
                        color: selected ? activePillBg : Colors.transparent,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AnimatedScale(
                            duration: const Duration(milliseconds: 240),
                            curve: Curves.easeOutBack,
                            scale: selected ? 1.12 : 0.96,
                            child: Icon(
                              item.icon,
                              size: 21,
                              color: selected ? activeColor : inactiveColor,
                            ),
                          ),
                          const SizedBox(height: 3),
                          AnimatedDefaultTextStyle(
                            duration: const Duration(milliseconds: 220),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight:
                                  selected ? FontWeight.w800 : FontWeight.w500,
                              color: selected ? activeColor : inactiveColor,
                              letterSpacing: selected ? 0.1 : 0,
                            ),
                            child: Text(
                              item.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
