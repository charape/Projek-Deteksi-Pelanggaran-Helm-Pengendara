import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/constants/api_config.dart';
import '../core/theme/app_theme.dart';
import '../providers/auth_provider.dart';
import '../providers/theme_provider.dart';
import '../widgets/animated_rider_illustration.dart';
import '../widgets/helmet_icon.dart';
import 'login_screen.dart';
import 'main_navigation_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _entryController;
  late final AnimationController _exitController;
  late final Animation<double> _riderSlide;
  late final Animation<double> _titleOpacity;
  late final Animation<double> _titleSlide;
  late final Animation<double> _subtitleOpacity;
  late final Animation<double> _subtitleSlide;
  late final Animation<double> _exitSlide;
  late final Animation<double> _exitFade;
  AudioPlayer? _audioPlayer;
  Timer? _fadeTimer;
  double _currentVolume = 0.0;
  bool _audioStarted = false;

  @override
  void initState() {
    super.initState();
    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1850),
    );
    _exitController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );

    _riderSlide = Tween<double>(begin: -1.15, end: 0).animate(
      CurvedAnimation(
        parent: _entryController,
        curve: const Interval(0.0, 0.38, curve: Curves.easeOutCubic),
      ),
    );
    _titleOpacity = CurvedAnimation(
      parent: _entryController,
      curve: const Interval(0.54, 0.76, curve: Curves.easeOut),
    );
    _titleSlide = Tween<double>(begin: 14, end: 0).animate(
      CurvedAnimation(
        parent: _entryController,
        curve: const Interval(0.54, 0.76, curve: Curves.easeOutCubic),
      ),
    );
    _subtitleOpacity = CurvedAnimation(
      parent: _entryController,
      curve: const Interval(0.73, 0.95, curve: Curves.easeOut),
    );
    _subtitleSlide = Tween<double>(begin: 12, end: 0).animate(
      CurvedAnimation(
        parent: _entryController,
        curve: const Interval(0.73, 0.95, curve: Curves.easeOutCubic),
      ),
    );

    _exitSlide = Tween<double>(begin: 0, end: 1.35).animate(
      CurvedAnimation(parent: _exitController, curve: Curves.easeInOutCubic),
    );
    _exitFade = Tween<double>(begin: 1, end: 0).animate(
      CurvedAnimation(parent: _exitController, curve: Curves.easeIn),
    );

    _entryController.forward();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  @override
  void dispose() {
    _fadeTimer?.cancel();
    _fadeTimer = null;
    try {
      _audioPlayer?.stop();
      _audioPlayer?.dispose();
    } catch (_) {}
    _entryController.dispose();
    _exitController.dispose();
    super.dispose();
  }

  Future<void> _fadeVolume({
    required double from,
    required double to,
    required Duration duration,
    VoidCallback? onComplete,
  }) async {
    _fadeTimer?.cancel();
    final player = _audioPlayer;
    if (player == null) {
      onComplete?.call();
      return;
    }
    const steps = 14;
    final stepMs = (duration.inMilliseconds / steps).round().clamp(16, 120);
    var tick = 0;
    final completer = Completer<void>();

    _fadeTimer = Timer.periodic(Duration(milliseconds: stepMs), (timer) {
      if (!mounted) {
        timer.cancel();
        if (!completer.isCompleted) completer.complete();
        return;
      }
      tick++;
      final progress = (tick / steps).clamp(0.0, 1.0);
      final vol = from + (to - from) * progress;
      _currentVolume = vol.clamp(0.0, 1.0);
      try {
        player.setVolume(_currentVolume);
      } catch (_) {}
      if (progress >= 1.0) {
        timer.cancel();
        onComplete?.call();
        if (!completer.isCompleted) completer.complete();
      }
    });

    await completer.future;
  }

  Future<void> _startSirenFadeIn() async {
    if (_audioStarted || !mounted) return;
    _audioStarted = true;
    try {
      final player = AudioPlayer();
      _audioPlayer = player;
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setVolume(0.0);
      await player.play(AssetSource('audio/siren-intro.mp3'));
      _currentVolume = 0.0;
      unawaited(
        _fadeVolume(
          from: 0.0,
          to: 0.7,
          duration: const Duration(milliseconds: 700),
        ),
      );
    } catch (_) {
      // Aman di flutter test atau perangkat tanpa layanan audio.
    }
  }

  Future<void> _stopSirenWithFadeOut() async {
    final player = _audioPlayer;
    if (player == null) return;
    try {
      await _fadeVolume(
        from: _currentVolume,
        to: 0.0,
        duration: const Duration(milliseconds: 550),
      );
      await player.stop();
    } catch (_) {}
  }

  Future<void> _bootstrap() async {
    if (ApiConfig.isReleaseBaseUrlMissing) {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => const ReleaseConfigMissingScreen(),
        ),
      );
      return;
    }

    final auth = context.read<AuthProvider>();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (!disableAnimations) {
      unawaited(_startSirenFadeIn());
    }
    final results = await Future.wait<dynamic>([
      auth.checkSavedSession(),
      Future<void>.delayed(Duration(milliseconds: disableAnimations ? 0 : 3100)),
    ]);
    final hasSession = results.first as bool;
    if (!mounted) return;

    if (!disableAnimations) {
      await Future.wait<void>([
        _exitController.forward().orCancel.catchError((_) {}),
        _stopSirenWithFadeOut(),
      ]);
      if (!mounted) return;
    }

    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (_, _, _) =>
            hasSession ? const MainNavigationScreen() : const LoginScreen(),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          ),
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = context.watch<ThemeProvider>().palette;
    final screenW = MediaQuery.sizeOf(context).width;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: isDark
              ? palette.heroDarkGradient
              : palette.heroLightGradient,
        ),
        child: SafeArea(
          child: Center(
            child: AnimatedBuilder(
              animation: Listenable.merge([_entryController, _exitController]),
              builder: (context, _) {
                final riderOffsetX =
                    (_riderSlide.value + _exitSlide.value) * screenW * 0.6;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Opacity(
                      opacity: (_titleOpacity.value * _exitFade.value)
                          .clamp(0.0, 1.0),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.25),
                            width: 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.28),
                              blurRadius: 22,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: Image.asset(
                            'assets/icons/motocheck_logo.png',
                            width: 96,
                            height: 96,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Transform.translate(
                      offset: Offset(riderOffsetX, 0),
                      child: const AnimatedRiderIllustration(
                        width: 220,
                        height: 152,
                        onDarkGradient: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Opacity(
                      opacity: (_titleOpacity.value * _exitFade.value)
                          .clamp(0.0, 1.0),
                      child: Transform.translate(
                        offset: Offset(0, _titleSlide.value),
                        child: ShaderMask(
                          shaderCallback: (bounds) => const LinearGradient(
                            colors: [
                              Color(0xFFF8FAFC),
                              Color(0xFFA7F3D0),
                              Color(0xFF34D399),
                            ],
                          ).createShader(bounds),
                          child: Text(
                            'MotoCheck • CekHelm',
                            style: Theme.of(context)
                                .textTheme
                                .headlineSmall
                                ?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.5,
                                ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Opacity(
                      opacity: (_subtitleOpacity.value * _exitFade.value)
                          .clamp(0.0, 1.0),
                      child: Transform.translate(
                        offset: Offset(0, _subtitleSlide.value),
                        child: Text(
                          'Traffic Safety & Enforcement',
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(
                                color: Colors.white.withValues(alpha: 0.84),
                                letterSpacing: 0.3,
                              ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class ReleaseConfigMissingScreen extends StatelessWidget {
  const ReleaseConfigMissingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: AppColors.violation,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const HelmetIcon(size: 38, color: Colors.white),
                ),
                const SizedBox(height: 20),
                Text(
                  'Konfigurasi Server Belum Diatur',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Build rilis CekHelm memerlukan API_BASE_URL server HTTPS yang valid melalui --dart-define-from-file=dart_defines.release.json dan tidak boleh mengarah ke localhost.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.lightTextSecondary,
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
