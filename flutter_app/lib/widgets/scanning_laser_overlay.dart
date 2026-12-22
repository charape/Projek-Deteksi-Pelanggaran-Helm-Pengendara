import 'package:flutter/material.dart';

/// Overlay animasi laser pemindaian 60fps pada pratinjau foto saat AI menganalisis.
class ScanningLaserOverlay extends StatefulWidget {
  final Color laserColor;

  const ScanningLaserOverlay({
    super.key,
    required this.laserColor,
  });

  @override
  State<ScanningLaserOverlay> createState() => _ScanningLaserOverlayState();
}

class _ScanningLaserOverlayState extends State<ScanningLaserOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1650),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnim = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnim) return const SizedBox.shrink();

    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final yFrac = Curves.easeInOutSine.transform(_controller.value);
          return LayoutBuilder(
            builder: (context, constraints) {
              final top = (constraints.maxHeight - 44) * yFrac;
              return Stack(
                fit: StackFit.expand,
                children: [
                  Container(
                    color: Colors.black.withValues(alpha: 0.22),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: top,
                    height: 44,
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            widget.laserColor.withValues(alpha: 0.0),
                            widget.laserColor.withValues(alpha: 0.28),
                            widget.laserColor.withValues(alpha: 0.92),
                            widget.laserColor.withValues(alpha: 0.28),
                            widget.laserColor.withValues(alpha: 0.0),
                          ],
                          stops: const [0.0, 0.38, 0.5, 0.62, 1.0],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
