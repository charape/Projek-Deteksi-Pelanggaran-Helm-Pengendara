import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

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

  void _openDetectWithSource(ImageSource source) {
    setState(() {
      _currentIndex = 1;
      _pendingQuickSource = source;
      _quickTriggerNonce++;
    });
  }

  void _openHistoryTab() {
    setState(() => _currentIndex = 2);
    final token = context.read<AuthProvider>().accessToken;
    if (token != null && token.isNotEmpty) {
      context.read<DetectionProvider>().loadHistory(token);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      HomeScreen(
        onQuickCapture: () => _openDetectWithSource(ImageSource.camera),
        onQuickGallery: () => _openDetectWithSource(ImageSource.gallery),
        onViewAllHistory: _openHistoryTab,
      ),
      DetectScreen(
        pendingSource: _pendingQuickSource,
        triggerNonce: _quickTriggerNonce,
        onSourceHandled: () {
          _pendingQuickSource = null;
        },
      ),
      const HistoryScreen(),
      const ProfileScreen(),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: screens,
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: Theme.of(context).dividerColor,
              width: 1,
            ),
          ),
        ),
        child: NavigationBar(
          selectedIndex: _currentIndex,
          onDestinationSelected: (idx) {
            setState(() => _currentIndex = idx);
            final token = context.read<AuthProvider>().accessToken;
            if (token == null || token.isEmpty) return;
            if (idx == 0) {
              context.read<DetectionProvider>().loadSummary(token);
            } else if (idx == 2) {
              context.read<DetectionProvider>().loadHistory(token);
            } else if (idx == 3) {
              context.read<AuthProvider>().refreshProfile();
            }
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(LucideIcons.house),
              selectedIcon: Icon(LucideIcons.house),
              label: 'Beranda',
            ),
            NavigationDestination(
              icon: Icon(LucideIcons.camera),
              selectedIcon: Icon(LucideIcons.camera),
              label: 'Deteksi',
            ),
            NavigationDestination(
              icon: Icon(LucideIcons.receiptText),
              selectedIcon: Icon(LucideIcons.receiptText),
              label: 'Riwayat',
            ),
            NavigationDestination(
              icon: Icon(LucideIcons.user),
              selectedIcon: Icon(LucideIcons.user),
              label: 'Profil',
            ),
          ],
        ),
      ),
    );
  }
}
