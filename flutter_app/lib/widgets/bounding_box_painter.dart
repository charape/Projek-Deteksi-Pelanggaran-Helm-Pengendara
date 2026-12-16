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
      default:
        return Colors.blueGrey;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (imageWidth <= 0 || imageHeight <= 0) return;

    final scaleX = size.width / imageWidth;
    final scaleY = size.height / imageHeight;

    for (final det in detections) {
      final color = _colorForLabel(det.label);
      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4;

      final rect = Rect.fromLTRB(
        (det.bbox.x1 * scaleX).clamp(0.0, size.width),
        (det.bbox.y1 * scaleY).clamp(0.0, size.height),
        (det.bbox.x2 * scaleX).clamp(0.0, size.width),
        (det.bbox.y2 * scaleY).clamp(0.0, size.height),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(4)),
        paint,
      );

      final text =
          '${det.displayLabel} (${(det.confidence * 100).toStringAsFixed(0)}%)';
      final textPainter = TextPainter(
        text: TextSpan(
          text: text,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: size.width);

      final labelTop = (rect.top - textPainter.height - 6).clamp(0.0, size.height);
      final maxLeft = (size.width - textPainter.width - 10).clamp(0.0, size.width);
      final labelRect = Rect.fromLTWH(
        rect.left.clamp(0.0, maxLeft),
        labelTop,
        textPainter.width + 10,
        textPainter.height + 4,
      );

      canvas.drawRRect(
        RRect.fromRectAndRadius(labelRect, const Radius.circular(4)),
        Paint()..color = color,
      );
      textPainter.paint(canvas, Offset(labelRect.left + 5, labelRect.top + 2));
    }
  }

  @override
  bool shouldRepaint(covariant BoundingBoxPainter oldDelegate) {
    return oldDelegate.detections != detections ||
        oldDelegate.imageWidth != imageWidth ||
        oldDelegate.imageHeight != imageHeight;
  }
}
