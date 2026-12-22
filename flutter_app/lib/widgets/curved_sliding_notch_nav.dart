import 'package:flutter/material.dart';

class CurvedNavTabItem {
  final IconData icon;
  final String label;
  final bool showPlayingDot;

  const CurvedNavTabItem({
    required this.icon,
    required this.label,
    this.showPlayingDot = false,
  });
}

/// 5-Tab Curved Sliding Notch Bottom Navigation Bar (60fps, Cubic(0.34, 1.28, 0.64, 1.0)).
class CurvedSlidingNotchNavBar extends StatefulWidget {
  final int currentIndex;
  final List<CurvedNavTabItem> items;
  final ValueChanged<int> onTap;
  final Color barColor;
  final Color activeColor;
  final Color inactiveColor;
  final Color borderColor;

  const CurvedSlidingNotchNavBar({
    super.key,
    required this.currentIndex,
    required this.items,
    required this.onTap,
    required this.barColor,
    required this.activeColor,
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
  double _currentPos = 0;

  @override
  void initState() {
    super.initState();
    _currentPos = widget.currentIndex.toDouble();
    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _positionAnim = AlwaysStoppedAnimation<double>(_currentPos);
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
      _currentPos = end;
    }
  }

  @override
  void dispose() {
    _slideController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    const barHeight = 66.0;
    const fabSize = 50.0;
    const totalHeight = barHeight + 22.0;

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
                    final animPos = _positionAnim.value
                        .clamp(0.0, (count - 1).toDouble());
                    final notchCenterX = (animPos + 0.5) * slotWidth;
                    final fabLeft = (notchCenterX - fabSize / 2)
                        .clamp(4.0, width - fabSize - 4.0);
                    final activeItem = widget.items[widget.currentIndex];

                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // Latar belakang bar dengan lekukan notch melengkung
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

                        // FAB Melayang di atas lekukan notch
                        Positioned(
                          left: fabLeft,
                          top: 2,
                          child: Container(
                            width: fabSize,
                            height: fabSize,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: widget.activeColor,
                              boxShadow: [
                                BoxShadow(
                                  color: widget.activeColor.withValues(alpha: 0.36),
                                  blurRadius: 14,
                                  offset: const Offset(0, 5),
                                ),
                              ],
                            ),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Icon(
                                  activeItem.icon,
                                  color: Colors.white,
                                  size: 22,
                                ),
                                if (activeItem.showPlayingDot)
                                  Positioned(
                                    right: 10,
                                    top: 10,
                                    child: _RedPlayingDot(),
                                  ),
                              ],
                            ),
                          ),
                        ),

                        // Baris tombol & label 5 tab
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
                                              Icon(
                                                widget.items[i].icon,
                                                size: 21,
                                                color: widget.inactiveColor,
                                              ),
                                              if (widget.items[i].showPlayingDot)
                                                const Positioned(
                                                  right: -4,
                                                  top: -3,
                                                  child: _RedPlayingDot(),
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
                                              fontSize: 10.5,
                                              fontWeight:
                                                  widget.currentIndex == i
                                                      ? FontWeight.w800
                                                      : FontWeight.w500,
                                              color: widget.currentIndex == i
                                                  ? widget.activeColor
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

class _RedPlayingDot extends StatelessWidget {
  const _RedPlayingDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 9,
      height: 9,
      decoration: BoxDecoration(
        color: const Color(0xFFEF4444),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.4),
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
    const notchRadius = 35.0;
    const notchDepth = 30.0;
    final cx = notchCenterX.clamp(notchRadius + 10.0, w - notchRadius - 10.0);

    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(cx - notchRadius - 14, 0)
      ..cubicTo(
        cx - notchRadius,
        0,
        cx - notchRadius * 0.68,
        notchDepth,
        cx,
        notchDepth,
      )
      ..cubicTo(
        cx + notchRadius * 0.68,
        notchDepth,
        cx + notchRadius,
        0,
        cx + notchRadius + 14,
        0,
      )
      ..lineTo(w, 0)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    // Bayangan halus di tepi atas bar
    canvas.drawShadow(path, Colors.black.withValues(alpha: 0.16), 8, false);

    final fillPaint = Paint()
      ..color = barColor
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);

    final borderPath = Path()
      ..moveTo(0, 0.5)
      ..lineTo(cx - notchRadius - 14, 0.5)
      ..cubicTo(
        cx - notchRadius,
        0.5,
        cx - notchRadius * 0.68,
        notchDepth + 0.5,
        cx,
        notchDepth + 0.5,
      )
      ..cubicTo(
        cx + notchRadius * 0.68,
        notchDepth + 0.5,
        cx + notchRadius,
        0.5,
        cx + notchRadius + 14,
        0.5,
      )
      ..lineTo(w, 0.5);

    final strokePaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawPath(borderPath, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _NotchedBarPainter oldDelegate) {
    return oldDelegate.notchCenterX != notchCenterX ||
        oldDelegate.barColor != barColor ||
        oldDelegate.borderColor != borderColor;
  }
}
