import 'dart:math' as math;
import 'dart:ui' as ui;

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

/// Unified 2x supersampled 4x MSAA visual for [KitSwitch] across BOTH resting
/// and live open/close/drag animation frames.
///
/// Denial's root Vulkan output target is single-sample (no MSAA), so directly
/// rasterizing small `18-26px` rounded pills via `ClipRRect` / `BoxDecoration`
/// causes jagged stair-step aliasing during rest and open/close motion.
///
/// - When [settled] is `true`, renders through [KitCachedVector] (LRU cached,
///   sharing just two GPU textures for ON and OFF across the entire UI).
/// - When [settled] is `false` (press, drag, or open/close spring), renders the
///   exact same [_KitSwitchPainter] through a 2x supersampled offscreen
///   4x MSAA image whose prior frame texture is safely disposed post-frame,
///   guaranteeing zero aliasing and zero visual snap between motion and rest.
class KitSwitchVisual extends StatelessWidget {
  const KitSwitchVisual({
    required this.settled,
    required this.atValue,
    required this.stretch,
    required this.glass,
    required this.trackWidth,
    required this.trackHeight,
    required this.idlePad,
    required this.activePad,
    required this.idleKnobWidth,
    required this.activeKnobWidth,
    required this.idleKnobHeight,
    required this.activeKnobHeight,
    required this.trackRadius,
    required this.squareKnob,
    required this.idleTrack,
    required this.activeTrack,
    required this.idleKnobColor,
    required this.activeKnobColor,
    this.idleBorderColor,
    this.activeBorderColor,
    this.borderWidth = 0.0,
    this.shadowAlpha = 0.0,
    this.maxStretchPx = 4.0,
    super.key,
  });

  static const double _bleed = 6.0;

  final bool settled;
  final double atValue;
  final double stretch;
  final double glass;
  final double trackWidth;
  final double trackHeight;
  final double idlePad;
  final double activePad;
  final double idleKnobWidth;
  final double activeKnobWidth;
  final double idleKnobHeight;
  final double activeKnobHeight;
  final double trackRadius;
  final bool squareKnob;
  final Color idleTrack;
  final Color activeTrack;
  final Color idleKnobColor;
  final Color activeKnobColor;
  final Color? idleBorderColor;
  final Color? activeBorderColor;
  final double borderWidth;
  final double shadowAlpha;
  final double maxStretchPx;

  @override
  Widget build(BuildContext context) {
    final fullW = trackWidth + _bleed * 2;
    final fullH = trackHeight + _bleed * 2;
    final painter = _KitSwitchPainter(
      bleed: _bleed,
      atValue: atValue,
      stretch: stretch,
      glass: glass,
      trackWidth: trackWidth,
      trackHeight: trackHeight,
      idlePad: idlePad,
      activePad: activePad,
      idleKnobWidth: idleKnobWidth,
      activeKnobWidth: activeKnobWidth,
      idleKnobHeight: idleKnobHeight,
      activeKnobHeight: activeKnobHeight,
      trackRadius: trackRadius,
      squareKnob: squareKnob,
      idleTrack: idleTrack,
      activeTrack: activeTrack,
      idleKnobColor: idleKnobColor,
      activeKnobColor: activeKnobColor,
      idleBorderColor: idleBorderColor,
      activeBorderColor: activeBorderColor,
      borderWidth: borderWidth,
      shadowAlpha: shadowAlpha,
      maxStretchPx: maxStretchPx,
    );
    final Widget surface;
    if (settled) {
      final on = atValue >= 0.0;
      surface = KitCachedVector(
        cacheKey: (
          'kit_switch_v2',
          on,
          (trackWidth * 10).round(),
          (trackHeight * 10).round(),
          (idlePad * 10).round(),
          (activePad * 10).round(),
          (idleKnobWidth * 10).round(),
          (activeKnobWidth * 10).round(),
          (idleKnobHeight * 10).round(),
          (activeKnobHeight * 10).round(),
          (trackRadius * 10).round(),
          squareKnob,
          (on ? activeTrack : idleTrack).toARGB32(),
          (on ? activeBorderColor : idleBorderColor)?.toARGB32() ?? 0,
          (borderWidth * 100).round(),
          (on ? activeKnobColor : idleKnobColor).toARGB32(),
          (shadowAlpha * 1000).round(),
        ),
        width: fullW,
        height: fullH,
        painter: painter,
      );
    } else {
      surface = _KitSwitchLiveSupersampled(
        width: fullW,
        height: fullH,
        painter: painter,
      );
    }
    return SizedBox(
      width: trackWidth,
      height: trackHeight,
      child: OverflowBox(
        maxWidth: fullW,
        maxHeight: fullH,
        child: surface,
      ),
    );
  }
}

class _KitSwitchLiveSupersampled extends StatefulWidget {
  const _KitSwitchLiveSupersampled({
    required this.width,
    required this.height,
    required this.painter,
  });

  final double width;
  final double height;
  final _KitSwitchPainter painter;

  @override
  State<_KitSwitchLiveSupersampled> createState() =>
      _KitSwitchLiveSupersampledState();
}

class _KitSwitchLiveSupersampledState
    extends State<_KitSwitchLiveSupersampled> {
  ui.Image? _lastImage;
  final List<ui.Image> _stale = <ui.Image>[];
  bool _cleanupScheduled = false;

  void _retire(ui.Image image) {
    _stale.add(image);
    if (_cleanupScheduled) return;
    _cleanupScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _cleanupScheduled = false;
      for (final old in List<ui.Image>.of(_stale)) {
        old.dispose();
      }
      _stale.clear();
    });
  }

  ui.Image? _rasterize(Size size, double dpr) {
    final pxW = (((size.width * dpr * 2.0).ceil() + 15) ~/ 16 * 16).clamp(
      48,
      256,
    );
    final pxH = (((size.height * dpr * 2.0).ceil() + 15) ~/ 16 * 16).clamp(
      48,
      256,
    );
    try {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.scale(pxW / size.width, pxH / size.height);
      widget.painter.paint(canvas, size);
      final picture = recorder.endRecording();
      try {
        final next = picture.toImageSync(pxW, pxH);
        final prev = _lastImage;
        _lastImage = next;
        if (prev != null) _retire(prev);
        return next;
      } finally {
        picture.dispose();
      }
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    final prev = _lastImage;
    _lastImage = null;
    final toDispose = <ui.Image>[?prev, ..._stale];
    _stale.clear();
    if (toDispose.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final img in toDispose) {
          img.dispose();
        }
      });
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: CustomPaint(
        painter: _LiveSupersampledBridgePainter(
          delegate: widget.painter,
          dpr: dpr,
          rasterize: _rasterize,
        ),
      ),
    );
  }
}

class _LiveSupersampledBridgePainter extends CustomPainter {
  const _LiveSupersampledBridgePainter({
    required this.delegate,
    required this.dpr,
    required this.rasterize,
  });

  final _KitSwitchPainter delegate;
  final double dpr;
  final ui.Image? Function(Size size, double dpr) rasterize;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final image = rasterize(size, dpr);
    if (image == null) {
      delegate.paint(canvas, size);
      return;
    }
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(_LiveSupersampledBridgePainter old) =>
      old.dpr != dpr || delegate.shouldRepaint(old.delegate);
}

class _KitSwitchPainter extends CustomPainter {
  const _KitSwitchPainter({
    required this.bleed,
    required this.atValue,
    required this.stretch,
    required this.glass,
    required this.trackWidth,
    required this.trackHeight,
    required this.idlePad,
    required this.activePad,
    required this.idleKnobWidth,
    required this.activeKnobWidth,
    required this.idleKnobHeight,
    required this.activeKnobHeight,
    required this.trackRadius,
    required this.squareKnob,
    required this.idleTrack,
    required this.activeTrack,
    required this.idleKnobColor,
    required this.activeKnobColor,
    required this.idleBorderColor,
    required this.activeBorderColor,
    required this.borderWidth,
    required this.shadowAlpha,
    required this.maxStretchPx,
  });

  final double bleed;
  final double atValue;
  final double stretch;
  final double glass;
  final double trackWidth;
  final double trackHeight;
  final double idlePad;
  final double activePad;
  final double idleKnobWidth;
  final double activeKnobWidth;
  final double idleKnobHeight;
  final double activeKnobHeight;
  final double trackRadius;
  final bool squareKnob;
  final Color idleTrack;
  final Color activeTrack;
  final Color idleKnobColor;
  final Color activeKnobColor;
  final Color? idleBorderColor;
  final Color? activeBorderColor;
  final double borderWidth;
  final double shadowAlpha;
  final double maxStretchPx;

  @override
  void paint(Canvas canvas, Size size) {
    final progress = ((atValue + 1.0) * 0.5).clamp(0.0, 1.0);
    final trackColor = Color.lerp(idleTrack, activeTrack, progress) ?? activeTrack;
    final knobColor =
        Color.lerp(idleKnobColor, activeKnobColor, progress) ?? activeKnobColor;
    final Color? borderColor;
    if (idleBorderColor == null && activeBorderColor == null) {
      borderColor = null;
    } else {
      borderColor = Color.lerp(
        idleBorderColor ?? activeBorderColor!.withValues(alpha: 0),
        activeBorderColor ?? idleBorderColor!.withValues(alpha: 0),
        progress,
      );
    }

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
    if (borderColor != null && borderColor.a > 0 && borderWidth > 0) {
      final inset = borderWidth * 0.5;
      final borderRect = trackRect.deflate(inset);
      final borderR = math.max(0.0, trackRadius - inset);
      canvas.drawRRect(
        RRect.fromRectAndRadius(borderRect, Radius.circular(borderR)),
        Paint()
          ..color = borderColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = borderWidth
          ..isAntiAlias = true,
      );
    }

    final pad = ui.lerpDouble(idlePad, activePad, progress) ?? activePad;
    final baseW =
        ui.lerpDouble(idleKnobWidth, activeKnobWidth, progress) ??
        activeKnobWidth;
    final baseH =
        ui.lerpDouble(idleKnobHeight, activeKnobHeight, progress) ??
        activeKnobHeight;
    final maxAllowedW = math.max(baseW, trackWidth - pad * 2);
    final currentW = (baseW + maxStretchPx * stretch.clamp(0.0, 1.0)).clamp(
      baseW,
      maxAllowedW,
    );
    final currentH = baseH;
    final knobRadius = squareKnob ? 0.0 : currentH * 0.5;
    final travelSpan = math.max(0.0, trackWidth - pad * 2 - currentW);
    final knobLeft = bleed + pad + travelSpan * progress;
    final knobTop = bleed + (trackHeight - currentH) * 0.5;
    final knobRect = Rect.fromLTWH(knobLeft, knobTop, currentW, currentH);
    final knobRRect = RRect.fromRectAndRadius(
      knobRect,
      Radius.circular(knobRadius),
    );

    final g = glass.clamp(0.0, 1.0);
    if (shadowAlpha > 0.001) {
      canvas.drawRRect(
        knobRRect.shift(Offset(0, 1.0 + 0.5 * g)),
        Paint()
          ..color = Color.fromRGBO(0, 0, 0, (shadowAlpha + 0.04 * g).clamp(0, 1))
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 2.2 + 0.8 * g)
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

    // During capsule motion, softly lift the knob into a luminous specular
    // glass pill without darkening or introducing harsh 1px rings.
    final resolvedKnob = g > 0.01
        ? (Color.lerp(
                knobColor,
                knobColor.withValues(alpha: (knobColor.a * 0.86).clamp(0, 1)),
                g,
              ) ??
              knobColor)
        : knobColor;
    canvas.drawRRect(
      knobRRect,
      Paint()
        ..color = resolvedKnob
        ..isAntiAlias = true,
    );
    if (g > 0.01) {
      final sheenPaint = Paint()
        ..shader = ui.Gradient.linear(
          knobRect.topCenter,
          knobRect.bottomCenter,
          <Color>[
            Color.fromRGBO(255, 255, 255, 0.42 * g),
            Color.fromRGBO(255, 255, 255, 0.0),
            Color.fromRGBO(255, 255, 255, 0.22 * g),
          ],
          const <double>[0.0, 0.55, 1.0],
        )
        ..isAntiAlias = true;
      canvas.drawRRect(knobRRect, sheenPaint);
    }
  }

  @override
  bool shouldRepaint(_KitSwitchPainter old) =>
      old.atValue != atValue ||
      old.stretch != stretch ||
      old.glass != glass ||
      old.trackWidth != trackWidth ||
      old.trackHeight != trackHeight ||
      old.idlePad != idlePad ||
      old.activePad != activePad ||
      old.idleKnobWidth != idleKnobWidth ||
      old.activeKnobWidth != activeKnobWidth ||
      old.idleKnobHeight != idleKnobHeight ||
      old.activeKnobHeight != activeKnobHeight ||
      old.trackRadius != trackRadius ||
      old.squareKnob != squareKnob ||
      old.idleTrack != idleTrack ||
      old.activeTrack != activeTrack ||
      old.idleKnobColor != idleKnobColor ||
      old.activeKnobColor != activeKnobColor ||
      old.idleBorderColor != idleBorderColor ||
      old.activeBorderColor != activeBorderColor ||
      old.borderWidth != borderWidth ||
      old.shadowAlpha != shadowAlpha ||
      old.maxStretchPx != maxStretchPx;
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
