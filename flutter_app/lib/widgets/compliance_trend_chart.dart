import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

/// Kartu Grafik Tren Garis & Area Beranimasi 60fps — 1:1 selaras Bento Card 3 & 4 template HTML.
class AnimatedAreaTrendCard extends StatefulWidget {
  final String title;
  final Widget trailingBadge;
  final List<double> values;
  final List<String> labels;
  final Color strokeColor;
  final int delayMs;

  const AnimatedAreaTrendCard({
    super.key,
    required this.title,
    required this.trailingBadge,
    required this.values,
    required this.labels,
    required this.strokeColor,
    this.delayMs = 0,
  });

  @override
  State<AnimatedAreaTrendCard> createState() => _AnimatedAreaTrendCardState();
}

class _AnimatedAreaTrendCardState extends State<AnimatedAreaTrendCard>
    with TickerProviderStateMixin {
  late final AnimationController _drawController;
  late final AnimationController _pulseController;

  bool get _isFlutterTest =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  @override
  void initState() {
    super.initState();
    _drawController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1050),
    );
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final disable = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      if (disable) {
        _drawController.value = 1.0;
        return;
      }
      Future<void>.delayed(Duration(milliseconds: widget.delayMs), () {
        if (!mounted) return;
        _drawController.forward();
        if (!_isFlutterTest) {
          _pulseController.repeat();
        }
      });
    });
  }

  @override
  void dispose() {
    _drawController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                widget.trailingBadge,
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 66,
              width: double.infinity,
              child: AnimatedBuilder(
                animation: Listenable.merge([_drawController, _pulseController]),
                builder: (context, _) {
                  final drawT =
                      Curves.easeOutCubic.transform(_drawController.value);
                  return CustomPaint(
                    painter: _AreaLinePainter(
                      values: widget.values,
                      labels: widget.labels,
                      strokeColor: widget.strokeColor,
                      dotBorderColor: theme.scaffoldBackgroundColor,
                      labelColor: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary,
                      drawProgress: drawT,
                      pulseProgress: _pulseController.value,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AreaLinePainter extends CustomPainter {
  final List<double> values;
  final List<String> labels;
  final Color strokeColor;
  final Color dotBorderColor;
  final Color labelColor;
  final double drawProgress;
  final double pulseProgress;

  _AreaLinePainter({
    required this.values,
    required this.labels,
    required this.strokeColor,
    required this.dotBorderColor,
    required this.labelColor,
    required this.drawProgress,
    required this.pulseProgress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    const padX = 9.0;
    const padTop = 7.0;
    const padBot = 17.0;
    final usableW = math.max(1.0, size.width - padX * 2);
    final usableH = math.max(1.0, size.height - padTop - padBot);
    final maxV = values.fold<double>(1.0, math.max);

    final pts = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final fracX = values.length > 1 ? i / (values.length - 1) : 0.5;
      final x = padX + fracX * usableW;
      final y = padTop + usableH - (values[i] / maxV) * usableH;
      pts.add(Offset(x, y));
    }

    final linePath = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      linePath.lineTo(pts[i].dx, pts[i].dy);
    }

    // Area gradient fade
    final areaPath = Path.from(linePath)
      ..lineTo(pts.last.dx, size.height - padBot)
      ..lineTo(pts.first.dx, size.height - padBot)
      ..close();

    final areaAlpha = drawProgress.clamp(0.0, 1.0);
    final areaPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          strokeColor.withValues(alpha: 0.34 * areaAlpha),
          strokeColor.withValues(alpha: 0.02 * areaAlpha),
        ],
      ).createShader(Rect.fromLTWH(0, padTop, size.width, usableH));
    canvas.drawPath(areaPath, areaPaint);

    // Progressive stroke draw
    final strokePaint = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final metric in linePath.computeMetrics()) {
      final partial = metric.extractPath(0, metric.length * drawProgress);
      canvas.drawPath(partial, strokePaint);
    }

    // Staggered popping dots + pulsing last dot
    final last = pts.last;
    if (drawProgress > 0.85) {
      final pulseScale = 1.0 + 1.45 * pulseProgress;
      final pulseAlpha = (1.0 - pulseProgress).clamp(0.0, 0.72);
      canvas.drawCircle(
        last,
        4.0 * pulseScale,
        Paint()..color = strokeColor.withValues(alpha: pulseAlpha * 0.45),
      );
    }

    for (var i = 0; i < pts.length; i++) {
      final threshold = i / math.max(1, pts.length - 1);
      final pop = ((drawProgress - threshold * 0.7) / 0.3).clamp(0.0, 1.0);
      if (pop <= 0) continue;
      final r = (i == pts.length - 1 ? 3.8 : 2.5) * pop;
      canvas.drawCircle(pts[i], r + 1.3, Paint()..color = dotBorderColor);
      canvas.drawCircle(pts[i], r, Paint()..color = strokeColor);
    }

    // Bottom X labels
    for (var i = 0; i < labels.length && i < pts.length; i++) {
      final tp = TextPainter(
        text: TextSpan(
          text: labels[i],
          style: TextStyle(
            color: labelColor,
            fontSize: 8.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(pts[i].dx - tp.width / 2, size.height - 12));
    }
  }

  @override
  bool shouldRepaint(covariant _AreaLinePainter oldDelegate) {
    return oldDelegate.drawProgress != drawProgress ||
        oldDelegate.pulseProgress != pulseProgress ||
        oldDelegate.strokeColor != strokeColor ||
        oldDelegate.values != values;
  }
}
