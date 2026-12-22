import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../models/detection_model.dart';

/// Grafik Tren Kepatuhan & Pelanggaran beranimasi 60fps untuk Bento Grid Beranda.
class ComplianceTrendChart extends StatefulWidget {
  final List<DetectionRecord> recentItems;
  final int todayCompliant;
  final int todayViolation;
  final String title;
  final String compliantLabel;
  final String violationLabel;

  const ComplianceTrendChart({
    super.key,
    required this.recentItems,
    required this.todayCompliant,
    required this.todayViolation,
    required this.title,
    required this.compliantLabel,
    required this.violationLabel,
  });

  @override
  State<ComplianceTrendChart> createState() => _ComplianceTrendChartState();
}

class _ComplianceTrendChartState extends State<ComplianceTrendChart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final disable = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      if (disable) {
        _controller.value = 1.0;
      } else {
        _controller.forward();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<(String, int, int)> _buildSeries() {
    final now = DateTime.now();
    final buckets = <String, List<int>>{};
    final labels = <String>[];
    const dayNames = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];

    for (var i = 5; i >= 0; i--) {
      final d = now.subtract(Duration(days: i));
      final key = '${d.year}-${d.month}-${d.day}';
      labels.add(dayNames[(d.weekday - 1).clamp(0, 6)]);
      buckets[key] = [0, 0];
    }

    for (final rec in widget.recentItems) {
      final dt = rec.createdAt?.toLocal();
      if (dt == null) continue;
      final key = '${dt.year}-${dt.month}-${dt.day}';
      final entry = buckets[key];
      if (entry != null) {
        if (rec.isViolation) {
          entry[1]++;
        } else if (rec.isCompliant) {
          entry[0]++;
        }
      }
    }

    final todayKey = '${now.year}-${now.month}-${now.day}';
    if (buckets.containsKey(todayKey)) {
      buckets[todayKey]![0] = math.max(buckets[todayKey]![0], widget.todayCompliant);
      buckets[todayKey]![1] = math.max(buckets[todayKey]![1], widget.todayViolation);
    }

    final keys = buckets.keys.toList();
    return [
      for (var i = 0; i < keys.length; i++)
        (labels[i], buckets[keys[i]]![0], buckets[keys[i]]![1]),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final series = _buildSeries();
    final maxVal = series.fold<int>(
      1,
      (prev, e) => math.max(prev, math.max(e.$2, e.$3)),
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                _LegendDot(
                  color: AppColors.compliant,
                  label: widget.compliantLabel,
                ),
                const SizedBox(width: 10),
                _LegendDot(
                  color: AppColors.violation,
                  label: widget.violationLabel,
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 112,
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  final t = Curves.easeOutCubic.transform(_controller.value);
                  return CustomPaint(
                    size: const Size(double.infinity, 112),
                    painter: _DualBarTrendPainter(
                      series: series,
                      maxValue: maxVal,
                      progress: t,
                      gridColor: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.06),
                      labelColor: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary,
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

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
      ],
    );
  }
}

class _DualBarTrendPainter extends CustomPainter {
  final List<(String, int, int)> series;
  final int maxValue;
  final double progress;
  final Color gridColor;
  final Color labelColor;

  _DualBarTrendPainter({
    required this.series,
    required this.maxValue,
    required this.progress,
    required this.gridColor,
    required this.labelColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final chartH = size.height - 22;
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    for (var i = 0; i <= 2; i++) {
      final y = chartH * (i / 2);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final slotW = size.width / series.length;
    final barW = math.min(11.0, slotW * 0.24);
    final okPaint = Paint()..color = AppColors.compliant;
    final violPaint = Paint()..color = AppColors.violation;

    for (var i = 0; i < series.length; i++) {
      final (label, ok, viol) = series[i];
      final cx = (i + 0.5) * slotW;

      final okH = math.max(
        ok > 0 ? 6.0 : 3.0,
        (ok / maxValue) * (chartH - 8) * progress,
      );
      final violH = math.max(
        viol > 0 ? 6.0 : 3.0,
        (viol / maxValue) * (chartH - 8) * progress,
      );

      final okRect = RRect.fromRectAndCorners(
        Rect.fromLTWH(cx - barW - 2, chartH - okH, barW, okH),
        topLeft: const Radius.circular(4),
        topRight: const Radius.circular(4),
      );
      final violRect = RRect.fromRectAndCorners(
        Rect.fromLTWH(cx + 2, chartH - violH, barW, violH),
        topLeft: const Radius.circular(4),
        topRight: const Radius.circular(4),
      );

      canvas.drawRRect(okRect, okPaint);
      canvas.drawRRect(violRect, violPaint);

      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: labelColor,
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(cx - tp.width / 2, chartH + 6));
    }
  }

  @override
  bool shouldRepaint(covariant _DualBarTrendPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.series != series;
  }
}
