import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Lencana Verifikasi Meta / WhatsApp resmi (8-lobe scalloped blue seal + centang putih).
class MetaVerifiedBadge extends StatelessWidget {
  final double size;

  const MetaVerifiedBadge({super.key, this.size = 17});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _MetaSealPainter(),
    );
  }
}

class _MetaSealPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final cy = h / 2;
    final outerR = w * 0.48;
    final innerR = w * 0.37;

    // 8-lobe symmetrical scalloped seal
    final path = Path();
    const lobes = 8;
    const steps = lobes * 16;
    for (var i = 0; i <= steps; i++) {
      final angle = (i / steps) * 2 * math.pi - math.pi / 2;
      final wave = (math.cos(angle * lobes) + 1) * 0.5;
      final r = innerR + (outerR - innerR) * math.pow(wave, 0.72);
      final x = cx + r * math.cos(angle);
      final y = cy + r * math.sin(angle);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();

    final fillPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF28A9FF), Color(0xFF0088F5), Color(0xFF0066DC)],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawPath(path, fillPaint);

    final checkPath = Path()
      ..moveTo(w * 0.33, h * 0.51)
      ..lineTo(w * 0.45, h * 0.63)
      ..lineTo(w * 0.68, h * 0.38);

    final checkPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.115
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(checkPath, checkPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Logo resmi Telegram (lingkaran biru gradien + pesawat kertas putih).
class TelegramBrandLogo extends StatelessWidget {
  final double size;

  const TelegramBrandLogo({super.key, this.size = 24});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _TelegramPainter(),
    );
  }
}

class _TelegramPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final circlePaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF37AEE2), Color(0xFF1E96C8)],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawCircle(Offset(w / 2, h / 2), w * 0.48, circlePaint);

    final plane = Path()
      ..moveTo(w * 0.23, h * 0.49)
      ..lineTo(w * 0.72, h * 0.30)
      ..lineTo(w * 0.64, h * 0.71)
      ..lineTo(w * 0.49, h * 0.60)
      ..lineTo(w * 0.41, h * 0.67)
      ..lineTo(w * 0.42, h * 0.54)
      ..lineTo(w * 0.65, h * 0.35)
      ..lineTo(w * 0.36, h * 0.52)
      ..close();

    canvas.drawPath(plane, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Logo resmi YouTube (persegi panjang merah melengkung + ikon play putih).
class YouTubeBrandLogo extends StatelessWidget {
  final double size;

  const YouTubeBrandLogo({super.key, this.size = 22});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size * 0.72),
      painter: _YouTubePainter(),
    );
  }
}

class _YouTubePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height * 0.28),
    );
    canvas.drawRRect(rrect, Paint()..color = const Color(0xFFFF0000));

    final tri = Path()
      ..moveTo(size.width * 0.40, size.height * 0.26)
      ..lineTo(size.width * 0.40, size.height * 0.74)
      ..lineTo(size.width * 0.67, size.height * 0.50)
      ..close();
    canvas.drawPath(tri, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Bendera mini Indonesia / Inggris (selaras tombol bahasa di template HTML).
class LanguageFlagIcon extends StatelessWidget {
  final bool isEnglish;

  const LanguageFlagIcon({super.key, required this.isEnglish});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(2.5),
      child: CustomPaint(
        size: const Size(18, 12),
        painter: _FlagPainter(isEnglish: isEnglish),
      ),
    );
  }
}

class _FlagPainter extends CustomPainter {
  final bool isEnglish;

  _FlagPainter({required this.isEnglish});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (!isEnglish) {
      canvas.drawRect(Rect.fromLTWH(0, 0, w, h / 2), Paint()..color = const Color(0xFFE11D48));
      canvas.drawRect(Rect.fromLTWH(0, h / 2, w, h / 2), Paint()..color = Colors.white);
    } else {
      canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = const Color(0xFF012169));
      final whiteDiag = Paint()
        ..color = Colors.white
        ..strokeWidth = 2.2;
      canvas.drawLine(Offset.zero, Offset(w, h), whiteDiag);
      canvas.drawLine(Offset(w, 0), Offset(0, h), whiteDiag);
      final redDiag = Paint()
        ..color = const Color(0xFFC8102E)
        ..strokeWidth = 1.0;
      canvas.drawLine(Offset.zero, Offset(w, h), redDiag);
      canvas.drawLine(Offset(w, 0), Offset(0, h), redDiag);
      canvas.drawRect(Rect.fromLTWH(w * 0.40, 0, w * 0.20, h), Paint()..color = Colors.white);
      canvas.drawRect(Rect.fromLTWH(0, h * 0.35, w, h * 0.30), Paint()..color = Colors.white);
      canvas.drawRect(Rect.fromLTWH(w * 0.44, 0, w * 0.12, h), Paint()..color = const Color(0xFFC8102E));
      canvas.drawRect(Rect.fromLTWH(0, h * 0.41, w, h * 0.18), Paint()..color = const Color(0xFFC8102E));
    }
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.15)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7,
    );
  }

  @override
  bool shouldRepaint(covariant _FlagPainter oldDelegate) =>
      oldDelegate.isEnglish != isEnglish;
}
