import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../models/detection_model.dart';

class BoundingBoxPainter extends CustomPainter {
  final List<DetectionBox> detections;
  final int imageWidth;
  final int imageHeight;

  const BoundingBoxPainter({
    required this.detections,
    required this.imageWidth,
    required this.imageHeight,
  });

  Color _colorForLabel(String label) {
    switch (label) {
      case 'with_helmet':
        return AppColors.compliant;
      case 'without_helmet':
        return AppColors.violation;
      case 'number_plate':
        return AppColors.primaryBlue;
      case 'rider':
        return AppColors.warning;
      case 'spion':
        return AppColors.accentViolet;
      default:
        return Colors.blueGrey;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (imageWidth <= 0 || imageHeight <= 0) return;

    final scaleX = size.width / imageWidth;
    final scaleY = size.height / imageHeight;
    final counters = <String, int>{};

    for (final det in detections) {
      final color = _colorForLabel(det.label);
      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6;

      final rect = Rect.fromLTRB(
        (det.bbox.x1 * scaleX).clamp(0.0, size.width),
        (det.bbox.y1 * scaleY).clamp(0.0, size.height),
        (det.bbox.x2 * scaleX).clamp(0.0, size.width),
        (det.bbox.y2 * scaleY).clamp(0.0, size.height),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(6)),
        paint,
      );

      final nextCount = (counters[det.label] ?? 0) + 1;
      counters[det.label] = nextCount;
      // Label bersih tanpa angka persen (%) — sinkron dengan anotator Bot Telegram
      final text = det.label == 'rider'
          ? 'Pengendara #$nextCount'
          : (det.label == 'spion' ? 'Spion #$nextCount' : det.displayLabel);

      final textPainter = TextPainter(
        text: TextSpan(
          text: text,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: size.width);

      final labelTop = (rect.top - textPainter.height - 6).clamp(0.0, size.height);
      final maxLeft = (size.width - textPainter.width - 12).clamp(0.0, size.width);
      final labelRect = Rect.fromLTWH(
        rect.left.clamp(0.0, maxLeft),
        labelTop,
        textPainter.width + 12,
        textPainter.height + 5,
      );

      canvas.drawRRect(
        RRect.fromRectAndRadius(labelRect, const Radius.circular(6)),
        Paint()..color = color,
      );
      textPainter.paint(canvas, Offset(labelRect.left + 6, labelRect.top + 2.5));
    }
  }

  @override
  bool shouldRepaint(covariant BoundingBoxPainter oldDelegate) {
    return oldDelegate.detections != detections ||
        oldDelegate.imageWidth != imageWidth ||
        oldDelegate.imageHeight != imageHeight;
  }
}
