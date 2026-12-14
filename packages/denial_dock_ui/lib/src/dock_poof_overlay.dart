import 'dart:math' as math;

import 'package:denial_design/kit_motion.dart';
import 'package:flutter/widgets.dart';

/// Plays the signature macOS Dock "poof" cloud dissolve at [origin] when a
/// pinned application, folder, file, or shortcut is dragged out of the Dock
/// and removed.
class DockPoofOverlay extends StatefulWidget {
  const DockPoofOverlay({
    required this.origin,
    required this.iconSize,
    required this.onFinished,
    this.surfaceSize,
    super.key,
  });

  final Offset origin;
  final double iconSize;
  final VoidCallback onFinished;
  final Size? surfaceSize;

  @override
  State<DockPoofOverlay> createState() => _DockPoofOverlayState();
}

class _DockPoofOverlayState extends State<DockPoofOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
  );

  @override
  void initState() {
    super.initState();
    _ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        widget.onFinished();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (KitMotion.reduced(context)) {
        widget.onFinished();
        return;
      }
      _ctrl.forward();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final extent = math.max(96.0, widget.iconSize * 2.4);
    final rawLeft = widget.origin.dx - extent / 2;
    final rawTop = widget.origin.dy - extent / 2;
    final bounds = widget.surfaceSize;
    final left = bounds != null && bounds.width > 0
        ? rawLeft.clamp(0.0, math.max(0.0, bounds.width - extent)).toDouble()
        : rawLeft;
    final top = bounds != null && bounds.height > 0
        ? rawTop.clamp(0.0, math.max(0.0, bounds.height - extent)).toDouble()
        : rawTop;
    return Positioned(
      left: left,
      top: top,
      width: extent,
      height: extent,
      child: IgnorePointer(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (context, _) => CustomPaint(
              painter: _DockPoofPainter(progress: _ctrl.value),
            ),
          ),
        ),
      ),
    );
  }
}

class _DockPoofPainter extends CustomPainter {
  const _DockPoofPainter({required this.progress});

  final double progress;

  static const int _puffCount = 6;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final center = Offset(size.width / 2, size.height / 2);
    final easeOut = 1.0 - math.pow(1.0 - progress, 3).toDouble();
    final fade = progress < 0.25
        ? (progress / 0.25)
        : (1.0 - ((progress - 0.25) / 0.75)).clamp(0.0, 1.0);
    final maxReach = size.width * 0.34;
    final baseR = size.width * (0.14 + 0.13 * easeOut);

    // Soft central puff.
    _drawPuff(
      canvas,
      center,
      baseR * 1.15,
      (fade * 0.58).clamp(0.0, 1.0),
    );

    // Six outer radial cloud lobes expanding outward with subtle rotation.
    for (var i = 0; i < _puffCount; i++) {
      final angle = (i * 2 * math.pi / _puffCount) - math.pi / 6 + progress * 0.28;
      final radiusScale = i.isEven ? 1.0 : 0.84;
      final dist = maxReach * easeOut * (i.isEven ? 1.0 : 0.78);
      final pos = Offset(
        center.dx + math.cos(angle) * dist,
        center.dy + math.sin(angle) * dist,
      );
      _drawPuff(
        canvas,
        pos,
        baseR * radiusScale,
        (fade * 0.65).clamp(0.0, 1.0),
      );
    }
  }

  void _drawPuff(Canvas canvas, Offset center, double radius, double alpha) {
    if (radius <= 0.5 || alpha <= 0.005) return;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          Color.fromRGBO(245, 247, 250, alpha),
          Color.fromRGBO(218, 224, 232, alpha * 0.68),
          const Color(0x00DCE2EA),
        ],
        stops: const <double>[0.0, 0.55, 1.0],
      ).createShader(rect);
    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(_DockPoofPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
