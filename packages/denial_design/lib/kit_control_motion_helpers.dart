import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'kit_cached_vector.dart';
import 'kit_control_math.dart';
import 'kit_motion.dart';
import 'kit_pressable.dart';
import 'kit_springs.dart';

/// Checkmark vector painter shared by [KitCheckbox] and [KitPushButton].
class KitCheckmarkPainter extends CustomPainter {
  const KitCheckmarkPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.7, size.width * 0.12)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()
      ..moveTo(size.width * 0.24, size.height * 0.52)
      ..lineTo(size.width * 0.44, size.height * 0.71)
      ..lineTo(size.width * 0.76, size.height * 0.31);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(KitCheckmarkPainter old) => old.color != color;
}

/// 2x supersampled 4x MSAA settled switch visual backed by [KitCachedVector].
///
/// Denial's root Vulkan output target is single-sample (no MSAA), so directly
/// rasterizing small `18-26px` rounded pills via `ClipRRect` / `BoxDecoration`
/// produces visible stair-step aliasing along the capsule curves. Rendering the
/// resting switch into a shared 2x oversampled offscreen texture eliminates
/// jagged edges while sharing just two cached GPU textures (ON / OFF) across
/// every switch in Settings and panels.
class KitSwitchSettledVisual extends StatelessWidget {
  const KitSwitchSettledVisual({
    required this.on,
    required this.trackWidth,
    required this.trackHeight,
    required this.pad,
    required this.knobWidth,
    required this.knobHeight,
    required this.trackRadius,
    required this.knobRadius,
    required this.trackColor,
    required this.knobColor,
    this.borderColor,
    this.borderWidth = 0.0,
    this.shadowAlpha = 0.0,
    super.key,
  });

  static const double _bleed = 6.0;

  final bool on;
  final double trackWidth;
  final double trackHeight;
  final double pad;
  final double knobWidth;
  final double knobHeight;
  final double trackRadius;
  final double knobRadius;
  final Color trackColor;
  final Color knobColor;
  final Color? borderColor;
  final double borderWidth;
  final double shadowAlpha;

  @override
  Widget build(BuildContext context) {
    final fullW = trackWidth + _bleed * 2;
    final fullH = trackHeight + _bleed * 2;
    return SizedBox(
      width: trackWidth,
      height: trackHeight,
      child: OverflowBox(
        maxWidth: fullW,
        maxHeight: fullH,
        child: KitCachedVector(
          cacheKey: (
            'kit_switch_v1',
            on,
            (trackWidth * 10).round(),
            (trackHeight * 10).round(),
            (pad * 10).round(),
            (knobWidth * 10).round(),
            (knobHeight * 10).round(),
            (trackRadius * 10).round(),
            (knobRadius * 10).round(),
            trackColor.toARGB32(),
            borderColor?.toARGB32() ?? 0,
            (borderWidth * 100).round(),
            knobColor.toARGB32(),
            (shadowAlpha * 1000).round(),
          ),
          width: fullW,
          height: fullH,
          painter: _KitSwitchSettledPainter(
            bleed: _bleed,
            on: on,
            trackWidth: trackWidth,
            trackHeight: trackHeight,
            pad: pad,
            knobWidth: knobWidth,
            knobHeight: knobHeight,
            trackRadius: trackRadius,
            knobRadius: knobRadius,
            trackColor: trackColor,
            borderColor: borderColor,
            borderWidth: borderWidth,
            knobColor: knobColor,
            shadowAlpha: shadowAlpha,
          ),
        ),
      ),
    );
  }
}

class _KitSwitchSettledPainter extends CustomPainter {
  const _KitSwitchSettledPainter({
    required this.bleed,
    required this.on,
    required this.trackWidth,
    required this.trackHeight,
    required this.pad,
    required this.knobWidth,
    required this.knobHeight,
    required this.trackRadius,
    required this.knobRadius,
    required this.trackColor,
    required this.borderColor,
    required this.borderWidth,
    required this.knobColor,
    required this.shadowAlpha,
  });

  final double bleed;
  final bool on;
  final double trackWidth;
  final double trackHeight;
  final double pad;
  final double knobWidth;
  final double knobHeight;
  final double trackRadius;
  final double knobRadius;
  final Color trackColor;
  final Color? borderColor;
  final double borderWidth;
  final Color knobColor;
  final double shadowAlpha;

  @override
  void paint(Canvas canvas, Size size) {
    final trackRect = Rect.fromLTWH(bleed, bleed, trackWidth, trackHeight);
    final trackRRect = RRect.fromRectAndRadius(
      trackRect,
      Radius.circular(trackRadius),
    );
    if (trackColor.a > 0) {
      canvas.drawRRect(
        trackRRect,
        Paint()
          ..color = trackColor
          ..isAntiAlias = true,
      );
    }
    final bColor = borderColor;
    if (bColor != null && bColor.a > 0 && borderWidth > 0) {
      final inset = borderWidth * 0.5;
      final borderRect = trackRect.deflate(inset);
      final borderR = math.max(0.0, trackRadius - inset);
      canvas.drawRRect(
        RRect.fromRectAndRadius(borderRect, Radius.circular(borderR)),
        Paint()
          ..color = bColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = borderWidth
          ..isAntiAlias = true,
      );
    }

    final knobLeft = on ? (bleed + trackWidth - pad - knobWidth) : (bleed + pad);
    final knobTop = bleed + (trackHeight - knobHeight) * 0.5;
    final knobRect = Rect.fromLTWH(knobLeft, knobTop, knobWidth, knobHeight);
    final knobRRect = RRect.fromRectAndRadius(
      knobRect,
      Radius.circular(knobRadius),
    );

    if (shadowAlpha > 0.001) {
      canvas.drawRRect(
        knobRRect.shift(const Offset(0, 1.0)),
        Paint()
          ..color = Color.fromRGBO(0, 0, 0, shadowAlpha)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2)
          ..isAntiAlias = true,
      );
      canvas.drawRRect(
        knobRRect.shift(const Offset(0, 0.35)),
        Paint()
          ..color = Color.fromRGBO(0, 0, 0, shadowAlpha * 0.45)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.7)
          ..isAntiAlias = true,
      );
    }

    canvas.drawRRect(
      knobRRect,
      Paint()
        ..color = knobColor
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(_KitSwitchSettledPainter old) =>
      old.on != on ||
      old.trackWidth != trackWidth ||
      old.trackHeight != trackHeight ||
      old.pad != pad ||
      old.knobWidth != knobWidth ||
      old.knobHeight != knobHeight ||
      old.trackRadius != trackRadius ||
      old.knobRadius != knobRadius ||
      old.trackColor != trackColor ||
      old.borderColor != borderColor ||
      old.borderWidth != borderWidth ||
      old.knobColor != knobColor ||
      old.shadowAlpha != shadowAlpha;
}

/// Translucent glass travelling-lens knob rendered by [KitSwitch].
///
/// Renders a `1.28x` interior track slice plus optical dome and meniscus sheen
/// without introducing any extra `BackdropFilter` pass.
class KitSwitchGlassKnob extends StatelessWidget {
  const KitSwitchGlassKnob({
    required this.width,
    required this.height,
    required this.radius,
    required this.knobColor,
    required this.glass,
    required this.atValue,
    required this.activeTrack,
    required this.idleTrack,
    required this.trackHeight,
    required this.castShadow,
    required this.shadows,
    super.key,
  });

  final double width;
  final double height;
  final double radius;
  final Color knobColor;
  final double glass;
  final double atValue;
  final Color activeTrack;
  final Color idleTrack;
  final double trackHeight;
  final bool castShadow;
  final List<BoxShadow>? shadows;

  @override
  Widget build(BuildContext context) {
    final split = ((atValue + 1.0) * 0.5).clamp(0.0, 1.0);
    final innerBandH = math.min(height, trackHeight * 1.28);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        color: glass > 0
            ? Color.lerp(knobColor, const Color(0x14000000), glass)
            : knobColor,
        border: glass > 0.01
            ? Border.all(
                color: Color.fromRGBO(0, 0, 0, 0.24 * glass),
                width: 0.85,
              )
            : null,
        boxShadow: castShadow ? shadows : null,
      ),
      foregroundDecoration: glass > 0.01
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(math.max(0, radius - 0.8)),
              border: Border.all(
                color: Color.fromRGBO(255, 255, 255, 0.94 * glass),
                width: 1.0,
              ),
            )
          : null,
      child: glass > 0.01
          ? ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  // 1.28x magnified interior track slice across the split point.
                  Center(
                    child: SizedBox(
                      height: innerBandH,
                      child: Row(
                        children: <Widget>[
                          if (split > 0.001)
                            Expanded(
                              flex: math.max(1, (split * 1000).round()),
                              child: ColoredBox(
                                color: activeTrack.withValues(
                                  alpha: 0.34 * glass,
                                ),
                              ),
                            ),
                          if (split < 0.999)
                            Expanded(
                              flex: math.max(1, ((1 - split) * 1000).round()),
                              child: ColoredBox(
                                color: idleTrack.withValues(
                                  alpha: 0.22 * glass,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: Alignment.center,
                        radius: 0.88,
                        colors: <Color>[
                          const Color(0xffffffff).withValues(alpha: 0.10 * glass),
                          const Color(0xffffffff).withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const <double>[0.0, 0.42, 0.62, 1.0],
                        colors: <Color>[
                          Color.fromRGBO(255, 255, 255, 0.62 * glass),
                          Color.fromRGBO(255, 255, 255, 0.04 * glass),
                          Color.fromRGBO(255, 255, 255, 0.02 * glass),
                          Color.fromRGBO(255, 255, 255, 0.34 * glass),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            )
          : null,
    );
  }
}

/// Spring-sliding pill indicator shared by compact and expanded
/// [KitSegmentedControl] variants.
class KitSegmentedPillIndicator extends StatelessWidget {
  const KitSegmentedPillIndicator({
    required this.springs,
    required this.slide,
    required this.lift,
    required this.optionCount,
    required this.radius,
    required this.activeFill,
    required this.activeBorder,
    required this.dark,
    required this.flat,
    super.key,
  });

  final KitSprings springs;
  final KitSpring slide;
  final KitSpring lift;
  final int optionCount;
  final BorderRadius radius;
  final Color activeFill;
  final Color activeBorder;
  final bool dark;
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final count = math.max(1, optionCount);
    return AnimatedBuilder(
      animation: springs,
      builder: (context, _) {
        final motion = kitSegmentedPillMotion(lift.value);
        final liftVal = motion.glassTint;
        final alignX = count <= 1
            ? 0.0
            : -1.0 + 2.0 * (slide.value / (count - 1));
        final pillColor = liftVal > 0.01 && !flat
            ? Color.lerp(activeFill, const Color(0x18ffffff), liftVal * 0.85)!
            : activeFill;
        final borderColor = liftVal > 0.01 && !flat
            ? Color.lerp(activeBorder, const Color(0x66ffffff), liftVal * 0.65)!
            : activeBorder;

        return Align(
          alignment: Alignment(alignX, 0),
          child: FractionallySizedBox(
            widthFactor: 1.0 / count,
            heightFactor: 1.0,
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.diagonal3Values(
                motion.scaleX,
                motion.scaleY,
                1.0,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: pillColor,
                  borderRadius: radius,
                  border: Border.all(color: borderColor, width: 0.9),
                  boxShadow: dark || flat
                      ? null
                      : <BoxShadow>[
                          BoxShadow(
                            color: Color.fromRGBO(
                              0,
                              0,
                              0,
                              0.08 + 0.06 * liftVal,
                            ),
                            blurRadius: 3 + 4 * liftVal,
                            offset: Offset(0, 1 + 1.0 * liftVal),
                          ),
                        ],
                ),
                child: liftVal > 0.01 && !flat
                    ? ClipRRect(
                        borderRadius: radius,
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: Container(
                            height: 6,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: <Color>[
                                  Color.fromRGBO(
                                    255,
                                    255,
                                    255,
                                    0.46 * liftVal,
                                  ),
                                  const Color(0x00ffffff),
                                ],
                              ),
                            ),
                          ),
                        ),
                      )
                    : null,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Animated clear button with smooth [AnimatedScale] squeeze-in/out for
/// [KitTextField].
class KitTextFieldClearButton extends StatelessWidget {
  const KitTextFieldClearButton({
    required this.visible,
    required this.ink,
    required this.onClear,
    super.key,
  });

  final bool visible;
  final Color ink;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final duration = KitMotion.duration(context, KitMotion.turn);
    return AnimatedContainer(
      duration: duration,
      curve: KitMotion.outCubic,
      width: visible ? 22 : 0,
      height: 16,
      alignment: Alignment.centerRight,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedScale(
          scale: visible ? 1.0 : 0.0,
          duration: duration,
          curve: KitMotion.outCubic,
          child: Pressable(
            onTap: onClear,
            scale: 0.88,
            shape: BorderRadius.circular(999),
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: ink.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              child: CustomPaint(
                painter: _KitCloseCrossPainter(
                  color: ink.withValues(alpha: 0.78),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _KitCloseCrossPainter extends CustomPainter {
  const _KitCloseCrossPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    final p = size.width * 0.32;
    canvas
      ..drawLine(Offset(p, p), Offset(size.width - p, size.height - p), paint)
      ..drawLine(Offset(size.width - p, p), Offset(p, size.height - p), paint);
  }

  @override
  bool shouldRepaint(_KitCloseCrossPainter old) => old.color != color;
}

/// Optional loading spinner / completion checkmark glyph for [KitPushButton].
class KitPushButtonStatusIcon extends StatefulWidget {
  const KitPushButtonStatusIcon({
    required this.loading,
    required this.done,
    required this.color,
    super.key,
  });

  final bool loading;
  final bool done;
  final Color color;

  @override
  State<KitPushButtonStatusIcon> createState() =>
      _KitPushButtonStatusIconState();
}

class _KitPushButtonStatusIconState extends State<KitPushButtonStatusIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 780),
  );

  void _sync() {
    if (widget.loading) {
      if (!_spin.isAnimating) _spin.repeat();
    } else {
      _spin.stop();
    }
  }

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(KitPushButtonStatusIcon old) {
    super.didUpdateWidget(old);
    if (old.loading != widget.loading) _sync();
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final duration = KitMotion.duration(context, KitMotion.turn);
    return AnimatedSwitcher(
      duration: duration,
      switchInCurve: KitMotion.outCubic,
      switchOutCurve: KitMotion.outCubic,
      transitionBuilder: (child, anim) =>
          ScaleTransition(scale: anim, child: child),
      child: widget.loading
          ? SizedBox(
              key: const ValueKey<String>('loading'),
              width: 13,
              height: 13,
              child: RotationTransition(
                turns: _spin,
                child: CustomPaint(
                  painter: _KitSpinnerArcPainter(color: widget.color),
                ),
              ),
            )
          : widget.done
          ? SizedBox(
              key: const ValueKey<String>('done'),
              width: 13,
              height: 13,
              child: CustomPaint(
                painter: KitCheckmarkPainter(color: widget.color),
              ),
            )
          : const SizedBox.shrink(key: ValueKey<String>('idle')),
    );
  }
}

class _KitSpinnerArcPainter extends CustomPainter {
  const _KitSpinnerArcPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(1.5);
    canvas.drawArc(
      rect,
      0,
      math.pi * 1.45,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.7
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_KitSpinnerArcPainter old) => old.color != color;
}
