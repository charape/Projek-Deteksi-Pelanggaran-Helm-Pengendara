import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import 'brand_logos.dart';

class CurvedNavTabItem {
  final IconData icon;
  final String label;
  final bool showPlayingDot;
  final bool isYoutube;

  const CurvedNavTabItem({
    required this.icon,
    required this.label,
    this.showPlayingDot = false,
    this.isYoutube = false,
  });
}

/// 5-Tab Curved Sliding Notch Bottom Navigation Bar — 1:1 selaras template HTML CekHelm.
/// Kurva geser elastis: Cubic(0.34, 1.28, 0.64, 1.0), FAB 48x48 + outer glow ring + ikon YouTube resmi.
class CurvedSlidingNotchNavBar extends StatefulWidget {
  final int currentIndex;
  final List<CurvedNavTabItem> items;
  final ValueChanged<int> onTap;
  final AppPresetPalette palette;
  final Color barColor;
  final Color inactiveColor;
  final Color borderColor;

  const CurvedSlidingNotchNavBar({
    super.key,
    required this.currentIndex,
    required this.items,
    required this.onTap,
    required this.palette,
    required this.barColor,
    required this.inactiveColor,
    required this.borderColor,
  });

  @override
  State<CurvedSlidingNotchNavBar> createState() =>
      _CurvedSlidingNotchNavBarState();
}

class _CurvedSlidingNotchNavBarState extends State<CurvedSlidingNotchNavBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _slideController;
  late Animation<double> _positionAnim;

  @override
  void initState() {
    super.initState();
    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _positionAnim = AlwaysStoppedAnimation<double>(widget.currentIndex.toDouble());
  }

  @override
  void didUpdateWidget(covariant CurvedSlidingNotchNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex != widget.currentIndex) {
      final start = _positionAnim.value;
      final end = widget.currentIndex.toDouble();
      _positionAnim = Tween<double>(begin: start, end: end).animate(
        CurvedAnimation(
          parent: _slideController,
          curve: const Cubic(0.34, 1.28, 0.64, 1.0),
        ),
      );
      _slideController.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _slideController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeTextColor = Theme.of(context).colorScheme.onSurface;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    const barHeight = 64.0;
    const fabSize = 48.0;
    const totalHeight = barHeight + 20.0;

    return Container(
      color: Colors.transparent,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: totalHeight,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final count = widget.items.length;
                final slotWidth = width / count;

                return AnimatedBuilder(
                  animation: _slideController,
                  builder: (context, _) {
                    final animPos =
                        _positionAnim.value.clamp(0.0, (count - 1).toDouble());
                    final notchCenterX = (animPos + 0.5) * slotWidth;
                    final fabLeft = (notchCenterX - fabSize / 2)
                        .clamp(6.0, width - fabSize - 6.0);
                    final activeItem = widget.items[widget.currentIndex];
                    final isYtActive = activeItem.isYoutube;

                    final fabGradient = isYtActive
                        ? LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: isDark
                                ? const [Color(0xFFFFFFFF), Color(0xFFF1F5F9)]
                                : const [Color(0xFF18181B), Color(0xFF27272A)],
                          )
                        : widget.palette.navFabGradient(isDark);

                    final ringColor = isYtActive
                        ? const Color(0xFFEF4444).withValues(alpha: isDark ? 0.28 : 0.22)
                        : (isDark
                                ? widget.palette.accentDark
                                : widget.palette.accentLight)
                            .withValues(alpha: isDark ? 0.36 : 0.24);

                    final fabIconColor = isDark
                        ? widget.palette.navFabIconDark
                        : Colors.white;

                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // Bar latar belakang dengan lekukan notch melengkung
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: barHeight,
                          child: CustomPaint(
                            painter: _NotchedBarPainter(
                              notchCenterX: notchCenterX,
                              barColor: widget.barColor,
                              borderColor: widget.borderColor,
                            ),
                          ),
                        ),

                        // FAB 48x48 melayang di atas lekukan notch dengan outer halo ring
                        Positioned(
                          left: fabLeft,
                          top: 2,
                          child: Container(
                            width: fabSize,
                            height: fabSize,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: fabGradient,
                              boxShadow: [
                                BoxShadow(
                                  color: ringColor,
                                  blurRadius: 16,
                                  offset: const Offset(0, 8),
                                ),
                                BoxShadow(
                                  color: ringColor,
                                  spreadRadius: 4,
                                  blurRadius: 0,
                                ),
                              ],
                            ),
                            child: Center(
                              child: isYtActive
                                  ? const YouTubeBrandLogo(size: 23)
                                  : Icon(
                                      activeItem.icon,
                                      color: fabIconColor,
                                      size: 21,
                                    ),
                            ),
                          ),
                        ),

                        // 5 tombol tab + label
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: barHeight,
                          child: Row(
                            children: [
                              for (int i = 0; i < count; i++)
                                Expanded(
                                  child: InkWell(
                                    onTap: () => widget.onTap(i),
                                    splashColor: Colors.transparent,
                                    highlightColor: Colors.transparent,
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        AnimatedOpacity(
                                          duration:
                                              const Duration(milliseconds: 180),
                                          opacity:
                                              widget.currentIndex == i ? 0 : 1,
                                          child: Stack(
                                            clipBehavior: Clip.none,
                                            children: [
                                              if (widget.items[i].isYoutube)
                                                const Padding(
                                                  padding: EdgeInsets.only(top: 2),
                                                  child: YouTubeBrandLogo(size: 22),
                                                )
                                              else
                                                Icon(
                                                  widget.items[i].icon,
                                                  size: 21,
                                                  color: widget.inactiveColor,
                                                ),
                                              if (widget.items[i].showPlayingDot)
                                                Positioned(
                                                  right: -4,
                                                  top: -3,
                                                  child: Container(
                                                    width: 8,
                                                    height: 8,
                                                    decoration: BoxDecoration(
                                                      color:
                                                          const Color(0xFFEF4444),
                                                      shape: BoxShape.circle,
                                                      border: Border.all(
                                                        color: widget.barColor,
                                                        width: 1.5,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 5),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 2,
                                          ),
                                          child: Text(
                                            widget.items[i].label,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight:
                                                  widget.currentIndex == i
                                                      ? FontWeight.w800
                                                      : FontWeight.w700,
                                              color: widget.currentIndex == i
                                                  ? activeTextColor
                                                  : widget.inactiveColor,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
          if (bottomInset > 0)
            Container(height: bottomInset, color: widget.barColor),
        ],
      ),
    );
  }
}

class _NotchedBarPainter extends CustomPainter {
  final double notchCenterX;
  final Color barColor;
  final Color borderColor;

  _NotchedBarPainter({
    required this.notchCenterX,
    required this.barColor,
    required this.borderColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    const notchRadius = 36.0;
    const notchDepth = 32.0;
    final cx = notchCenterX.clamp(notchRadius + 8.0, w - notchRadius - 8.0);

    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(cx - notchRadius - 8, 0)
      ..cubicTo(
        cx - notchRadius + 2,
        0,
        cx - notchRadius + 1,
        notchDepth,
        cx,
        notchDepth,
      )
      ..cubicTo(
        cx + notchRadius - 1,
        notchDepth,
        cx + notchRadius - 2,
        0,
        cx + notchRadius + 8,
        0,
      )
      ..lineTo(w, 0)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    canvas.drawShadow(path, Colors.black.withValues(alpha: 0.16), 10, false);

    canvas.drawPath(
      path,
      Paint()
        ..color = barColor
        ..style = PaintingStyle.fill,
    );

    final borderPath = Path()
      ..moveTo(0, 0.6)
      ..lineTo(cx - notchRadius - 8, 0.6)
      ..cubicTo(
        cx - notchRadius + 2,
        0.6,
        cx - notchRadius + 1,
        notchDepth + 0.6,
        cx,
        notchDepth + 0.6,
      )
      ..cubicTo(
        cx + notchRadius - 1,
        notchDepth + 0.6,
        cx + notchRadius - 2,
        0.6,
        cx + notchRadius + 8,
        0.6,
      )
      ..lineTo(w, 0.6);

    canvas.drawPath(
      borderPath,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );
  }

  @override
  bool shouldRepaint(covariant _NotchedBarPainter oldDelegate) {
    return oldDelegate.notchCenterX != notchCenterX ||
        oldDelegate.barColor != barColor ||
        oldDelegate.borderColor != borderColor;
  }
}
