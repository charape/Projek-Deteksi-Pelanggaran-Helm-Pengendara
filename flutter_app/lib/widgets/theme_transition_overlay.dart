import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../core/theme/app_theme.dart';
import '../providers/theme_provider.dart';

/// Pembungkus root dengan RepaintBoundary untuk animasi transisi tema 60fps (750ms).
///
/// Arah sapuan wajib:
/// - Terang -> Gelap (toDark = true): menyapu dari Alignment.topRight menuju Alignment.bottomLeft
/// - Gelap -> Terang (toDark = false): menyapu dari Alignment.bottomLeft menuju Alignment.topRight
class ThemeTransitionScope extends StatefulWidget {
  final ThemeProvider themeProvider;
  final Widget child;

  const ThemeTransitionScope({
    super.key,
    required this.themeProvider,
    required this.child,
  });

  @override
  State<ThemeTransitionScope> createState() => _ThemeTransitionScopeState();
}

class _ThemeTransitionScopeState extends State<ThemeTransitionScope>
    with SingleTickerProviderStateMixin {
  final GlobalKey _boundaryKey = GlobalKey();
  late final AnimationController _controller;

  ui.Image? _snapshot;
  bool _toDark = true;
  ThemeTransitionStyle _activeStyle = ThemeTransitionStyle.diagonalSlash;
  bool _isTransitioning = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    )..addStatusListener(_onAnimationStatus);

    widget.themeProvider.attachTransitionRunner(_runTransition);
  }

  @override
  void didUpdateWidget(covariant ThemeTransitionScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.themeProvider != widget.themeProvider) {
      oldWidget.themeProvider.attachTransitionRunner(null);
      widget.themeProvider.attachTransitionRunner(_runTransition);
    }
  }

  @override
  void dispose() {
    widget.themeProvider.attachTransitionRunner(null);
    _controller.removeStatusListener(_onAnimationStatus);
    _controller.dispose();
    _disposeSnapshot();
    super.dispose();
  }

  void _disposeSnapshot() {
    _snapshot?.dispose();
    _snapshot = null;
  }

  void _onAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed) {
      _disposeSnapshot();
      if (mounted) {
        setState(() {
          _isTransitioning = false;
        });
      }
    }
  }

  Future<void> _runTransition({
    required bool toDark,
    required ThemeTransitionStyle style,
    required VoidCallback applyTheme,
  }) async {
    if (!mounted) {
      applyTheme();
      return;
    }

    final disableAnimations = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnimations || _isTransitioning) {
      applyTheme();
      return;
    }

    ui.Image? captured;
    try {
      final renderObj = _boundaryKey.currentContext?.findRenderObject();
      if (renderObj is RenderRepaintBoundary &&
          renderObj.hasSize &&
          !renderObj.debugNeedsPaint) {
        final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
        captured = await renderObj.toImage(pixelRatio: dpr.clamp(1.0, 2.0));
      }
    } catch (_) {
      captured = null;
    }

    if (captured == null || !mounted) {
      captured?.dispose();
      applyTheme();
      return;
    }

    _disposeSnapshot();
    _snapshot = captured;
    _toDark = toDark;
    _activeStyle = style;
    _isTransitioning = true;

    // Terapkan tema baru di lapisan bawah sementara snapshot tema lama menutupi di atasnya.
    applyTheme();
    if (mounted) {
      setState(() {});
      await _controller.forward(from: 0.0).orCancel.catchError((_) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      textDirection: TextDirection.ltr,
      children: [
        RepaintBoundary(
          key: _boundaryKey,
          child: widget.child,
        ),
        if (_isTransitioning && _snapshot != null)
          IgnorePointer(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final raw = _controller.value.clamp(0.0, 1.0);
                final imageWidget = RawImage(
                  image: _snapshot,
                  fit: BoxFit.cover,
                );

                switch (_activeStyle) {
                  case ThemeTransitionStyle.diagonalSlash:
                    final t = Curves.easeInOutCubic.transform(raw);
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipPath(
                          clipper: _DiagonalSlashClipper(
                            progress: t,
                            toDark: _toDark,
                          ),
                          child: imageWidget,
                        ),
                        CustomPaint(
                          painter: _DiagonalLightEdgePainter(
                            progress: t,
                            toDark: _toDark,
                            accent: widget.themeProvider.isDarkMode
                                ? widget.themeProvider.palette.accentDark
                                : widget.themeProvider.palette.accentLight,
                          ),
                        ),
                      ],
                    );

                  case ThemeTransitionStyle.radialWave:
                    final t = Curves.easeOutQuart.transform(raw);
                    return ClipPath(
                      clipper: _RadialWaveClipper(
                        progress: t,
                        toDark: _toDark,
                      ),
                      child: imageWidget,
                    );

                  case ThemeTransitionStyle.silkAurora:
                    final t = Curves.easeInOutCubic.transform(raw);
                    final sweepBegin =
                        _toDark ? Alignment.topRight : Alignment.bottomLeft;
                    final sweepEnd =
                        _toDark ? Alignment.bottomLeft : Alignment.topRight;
                    final edge = (t * 1.35) - 0.175;
                    final stopA = (edge - 0.16).clamp(0.0, 1.0);
                    final stopB = (edge + 0.16).clamp(0.0, 1.0);
                    return ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (bounds) => LinearGradient(
                        begin: sweepBegin,
                        end: sweepEnd,
                        colors: const [
                          Colors.transparent,
                          Colors.white,
                        ],
                        stops: [stopA, stopB],
                      ).createShader(bounds),
                      child: imageWidget,
                    );
                }
              },
            ),
          ),
      ],
    );
  }
}

/// Memotong snapshot lama dengan garis diagonal.
/// - toDark (Terang -> Gelap): menyapu dari topRight menuju bottomLeft.
/// - !toDark (Gelap -> Terang): menyapu dari bottomLeft menuju topRight.
class _DiagonalSlashClipper extends CustomClipper<Path> {
  final double progress;
  final double _p;
  final bool toDark;

  _DiagonalSlashClipper({required this.progress, required this.toDark})
      : _p = progress.clamp(0.0, 1.0);

  @override
  Path getClip(Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path();
    if (_p >= 1.0) return path;

    if (toDark) {
      // Sapuan baru datang dari topRight (w, 0) ke bottomLeft (0, h).
      // Area TERSISA dari snapshot lama berada di sisi bottomLeft garis diagonal.
      // Persamaan batas: (w - x)/w + y/h = 2 * progress
      // Titik potong pada sisi atas (y=0): xTop = w * (1 - 2*p)
      // Titik potong pada sisi kanan (x=w): yRight = h * (2*p)
      final span = 2.0 * _p;
      final xTop = w * (1.0 - span);
      final yRight = h * span;
      path
        ..moveTo(0, 0)
        ..lineTo(xTop.clamp(0.0, w), 0)
        ..lineTo(w, yRight.clamp(0.0, h))
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();

      // Jika span > 1, sudut top-left sudah terlewati dan sisi kiri mulai terpotong:
      if (span > 1.0) {
        final yLeft = h * (span - 1.0);
        final xBottom = w * (2.0 - span);
        return Path()
          ..moveTo(0, yLeft.clamp(0.0, h))
          ..lineTo(xBottom.clamp(0.0, w), h)
          ..lineTo(0, h)
          ..close();
      }
      return path;
    } else {
      // Sapuan baru datang dari bottomLeft (0, h) ke topRight (w, 0).
      // Area TERSISA dari snapshot lama berada di sisi topRight garis diagonal.
      final span = 2.0 * _p;
      if (span <= 1.0) {
        final yLeft = h * (1.0 - span);
        final xBottom = w * span;
        return Path()
          ..moveTo(0, 0)
          ..lineTo(w, 0)
          ..lineTo(w, h)
          ..lineTo(xBottom.clamp(0.0, w), h)
          ..lineTo(0, yLeft.clamp(0.0, h))
          ..close();
      } else {
        final xTop = w * (span - 1.0);
        final yRight = h * (2.0 - span);
        return Path()
          ..moveTo(xTop.clamp(0.0, w), 0)
          ..lineTo(w, 0)
          ..lineTo(w, yRight.clamp(0.0, h))
          ..close();
      }
    }
  }

  @override
  bool shouldReclip(covariant _DiagonalSlashClipper oldClipper) {
    return oldClipper.progress != progress || oldClipper.toDark != toDark;
  }
}

class _DiagonalLightEdgePainter extends CustomPainter {
  final double progress;
  final bool toDark;
  final Color accent;

  _DiagonalLightEdgePainter({
    required this.progress,
    required this.toDark,
    required this.accent,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.01 || progress >= 0.99) return;
    final w = size.width;
    final h = size.height;
    final span = 2.0 * progress;

    late Offset p1;
    late Offset p2;

    if (toDark) {
      if (span <= 1.0) {
        p1 = Offset(w * (1.0 - span), 0);
        p2 = Offset(w, h * span);
      } else {
        p1 = Offset(0, h * (span - 1.0));
        p2 = Offset(w * (2.0 - span), h);
      }
    } else {
      if (span <= 1.0) {
        p1 = Offset(0, h * (1.0 - span));
        p2 = Offset(w * span, h);
      } else {
        p1 = Offset(w * (span - 1.0), 0);
        p2 = Offset(w, h * (2.0 - span));
      }
    }

    final glowPaint = Paint()
      ..color = accent.withValues(alpha: 0.42 * (1.0 - (progress - 0.5).abs()))
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    canvas.drawLine(p1, p2, glowPaint);

    final corePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.72)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(p1, p2, corePaint);
  }

  @override
  bool shouldRepaint(covariant _DiagonalLightEdgePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.toDark != toDark ||
        oldDelegate.accent != accent;
  }
}

class _RadialWaveClipper extends CustomClipper<Path> {
  final double progress;
  final bool toDark;

  _RadialWaveClipper({required this.progress, required this.toDark});

  @override
  Path getClip(Size size) {
    final fullRect = Offset.zero & size;
    final origin = toDark ? Offset(size.width, 0) : Offset(0, size.height);
    final maxRadius =
        math.sqrt(size.width * size.width + size.height * size.height) * 1.08;
    final currentRadius = maxRadius * progress.clamp(0.0, 1.0);

    return Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(fullRect)
      ..addOval(Rect.fromCircle(center: origin, radius: currentRadius));
  }

  @override
  bool shouldReclip(covariant _RadialWaveClipper oldClipper) {
    return oldClipper.progress != progress || oldClipper.toDark != toDark;
  }
}
