import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:denial_design/kit_motion.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'omni_launcher_models.dart';
import 'omni_spotlight_logic.dart';
import 'omni_spotlight_rows.dart' show OmniSpotlightScopeGlyph;

/// Draws delicate translucent liquid-glass connecting necks between the
/// yielding Spotlight capsule right edge and each emerging circular scope
/// droplet during `t in (0.04, 0.46)`, before snapping cleanly apart.
///
/// Uses a single lightweight [CustomPainter] with zero additional
/// `BackdropFilter` passes so Stagecraft's real per-circle optical refraction
/// remains intact and unobstructed.
class OmniSpotlightLiquidNeckPainter extends CustomPainter {
  const OmniSpotlightLiquidNeckPainter({
    required this.capsuleRight,
    required this.centerY,
    required this.capsuleRadius,
    required this.buttonSize,
    required this.buttonGap,
    required this.budValues,
    required this.tint,
    required this.rimColor,
  });

  final double capsuleRight;
  final double centerY;
  final double capsuleRadius;
  final double buttonSize;
  final double buttonGap;
  final List<double> budValues;
  final Color tint;
  final Color rimColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (budValues.isEmpty) return;
    final btnRadius = buttonSize / 2;
    var anchorX = capsuleRight;

    for (var i = 0; i < budValues.length; i++) {
      final t = budValues[i].clamp(0.0, 1.0);
      final restCenterX =
          capsuleRight + buttonGap + btnRadius + i * (buttonSize + buttonGap);
      final dxOffset = -(1.0 - t) * (36.0 + 7.0 * i);
      final cx = restCenterX + dxOffset;
      final r = btnRadius * (0.38 + 0.62 * t);

      // Draw a subtle liquid meniscus bridge only while the droplet separates
      // from its previous edge (`t in (0.04, 0.46)`), fading cleanly to zero
      // right as the visual gap opens.
      if (t > 0.04 && t < 0.46) {
        final bridgeAlpha = math.sin(
          ((t - 0.04) / 0.42).clamp(0.0, 1.0) * math.pi,
        );
        final leftX = math.max(0.0, anchorX - 6.0);
        final rightX = cx;
        if (rightX > leftX + 2.0) {
          final midX = (leftX + rightX) * 0.5;
          final halfH = math.min(capsuleRadius, r) * (0.48 * bridgeAlpha + 0.14);
          final pinch = halfH * (0.42 + 0.35 * (1.0 - bridgeAlpha));
          final path = Path()
            ..moveTo(leftX, centerY - halfH)
            ..quadraticBezierTo(midX, centerY - pinch, rightX, centerY - halfH * 0.85)
            ..lineTo(rightX, centerY + halfH * 0.85)
            ..quadraticBezierTo(midX, centerY + pinch, leftX, centerY + halfH)
            ..close();

          canvas.drawPath(
            path,
            Paint()
              ..color = tint.withValues(
                alpha: (tint.a * 0.62 * bridgeAlpha).clamp(0.0, 0.45),
              )
              ..style = PaintingStyle.fill,
          );
          canvas.drawPath(
            path,
            Paint()
              ..color = rimColor.withValues(
                alpha: (rimColor.a * 0.55 * bridgeAlpha).clamp(0.0, 0.40),
              )
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.8,
          );
        }
      }
      anchorX = cx + r;
    }
  }

  @override
  bool shouldRepaint(OmniSpotlightLiquidNeckPainter oldDelegate) {
    if (oldDelegate.capsuleRight != capsuleRight ||
        oldDelegate.tint != tint ||
        oldDelegate.budValues.length != budValues.length) {
      return true;
    }
    for (var i = 0; i < budValues.length; i++) {
      if ((oldDelegate.budValues[i] - budValues[i]).abs() > 0.002) return true;
    }
    return false;
  }
}

/// Renders ONLY the 4 monochrome scope icons fading out gently in place inside
/// the expanding capsule when transitioning from bare -> scoped/typed.
///
/// Mirrors real macOS 26 Spotlight frame-by-frame: no circular glass plates
/// overlap or collide with the expanding main capsule's Stagecraft pass.
class OmniSpotlightAbsorbIcons extends StatelessWidget {
  const OmniSpotlightAbsorbIcons({
    required this.progress,
    required this.modes,
    required this.buttonSize,
    required this.buttonGap,
    required this.iconColor,
    super.key,
  });

  /// `1.0` at start of absorb, `0.0` once fully dissolved.
  final Animation<double> progress;
  final List<OmniLauncherMode> modes;
  final double buttonSize;
  final double buttonGap;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: progress,
        builder: (context, child) {
          final v = progress.value.clamp(0.0, 1.0);
          if (v <= 0.005) return const SizedBox.shrink();
          return Opacity(opacity: v, child: child);
        },
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final mode in modes) ...<Widget>[
              SizedBox(width: buttonGap),
              SizedBox.square(
                dimension: buttonSize,
                child: Center(
                  child: OmniSpotlightScopeGlyph(
                    mode: mode,
                    size: 22,
                    color: iconColor,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// True two-phase sequential scope/view transition matching real macOS 26
/// Spotlight (`Ctrl+1/2/3/4`):
/// - Phase 1 (`0..80ms`): outgoing pane softly defocuses (`0 -> 2.5px`) and
///   dissolves cleanly out — never double-exposing two dense views on top of
///   each other.
/// - Phase 2 (`80..290ms`): incoming pane glides up `6px -> 0px`, fades
///   `0 -> 1`, and optically locks into sharp focus (`blur 3.2px -> 0px`).
class OmniSpotlightSequentialPane extends StatefulWidget {
  const OmniSpotlightSequentialPane({
    required this.paneKey,
    required this.child,
    super.key,
  });

  final String paneKey;
  final Widget child;

  @override
  State<OmniSpotlightSequentialPane> createState() =>
      _OmniSpotlightSequentialPaneState();
}

class _OmniSpotlightSequentialPaneState
    extends State<OmniSpotlightSequentialPane>
    with SingleTickerProviderStateMixin {
  static const Duration _outDuration = Duration(milliseconds: 80);
  static const Duration _inDuration = Duration(milliseconds: 220);
  static const Curve _inCurve = Cubic(0.22, 0.90, 0.24, 1.0);

  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    value: 1.0,
    duration: _inDuration,
    reverseDuration: _outDuration,
  );

  late String _shownKey = widget.paneKey;
  late Widget _shownChild = widget.child;
  String? _pendingKey;
  Widget? _pendingChild;
  bool _exiting = false;

  @override
  void initState() {
    super.initState();
    _ctrl.addStatusListener(_onStatus);
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && _exiting && mounted) {
      _exiting = false;
      setState(() {
        if (_pendingKey != null && _pendingChild != null) {
          _shownKey = _pendingKey!;
          _shownChild = _pendingChild!;
        }
        _pendingKey = null;
        _pendingChild = null;
      });
      _ctrl.forward(from: 0.0);
    }
  }

  @override
  void didUpdateWidget(covariant OmniSpotlightSequentialPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.paneKey == _shownKey && !_exiting) {
      _shownChild = widget.child;
      return;
    }
    if (widget.paneKey == _pendingKey && _exiting) {
      _pendingChild = widget.child;
      return;
    }
    if (KitMotion.reduced(context)) {
      _exiting = false;
      _pendingKey = null;
      _pendingChild = null;
      _shownKey = widget.paneKey;
      _shownChild = widget.child;
      _ctrl.value = 1.0;
      return;
    }
    _pendingKey = widget.paneKey;
    _pendingChild = widget.child;
    if (!_exiting) {
      _exiting = true;
      _ctrl.reverse();
    }
  }

  @override
  void dispose() {
    _ctrl.removeStatusListener(_onStatus);
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pace = KitMotion.pace(context);
    _ctrl
      ..duration = pace.duration(_inDuration)
      ..reverseDuration = pace.duration(_outDuration);
    return AnimatedBuilder(
      animation: _ctrl,
      child: RepaintBoundary(child: _shownChild),
      builder: (context, cached) {
        final raw = _ctrl.value.clamp(0.0, 1.0);
        if (raw >= 0.998 && !_exiting) return cached!;
        final t = _exiting
            ? Curves.easeInCubic.transform(raw)
            : _inCurve.transform(raw);
        final dy = _exiting ? 0.0 : (1.0 - t) * 6.0;
        final sigma = (_exiting ? (1.0 - t) * 2.4 : (1.0 - t) * 3.2);
        Widget out = cached!;
        if (sigma > 0.25) {
          out = ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
            child: out,
          );
        }
        if (dy.abs() > 0.05) {
          out = Transform.translate(offset: Offset(0, dy), child: out);
        }
        return FadeTransition(
          opacity: AlwaysStoppedAnimation<double>(t),
          child: out,
        );
      },
    );
  }
}

/// Applies subtle 12px top/bottom soft edge fade masks to scrollable Spotlight
/// results only when the viewport can scroll past that edge (matching Vicinae
/// macOS variant & native Sequoia/Tahoe list masking).
class OmniSpotlightScrollFade extends StatelessWidget {
  const OmniSpotlightScrollFade({
    required this.controller,
    required this.child,
    super.key,
  });

  final ScrollController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      child: child,
      builder: (context, inner) {
        var fadeTop = false;
        var fadeBottom = false;
        if (controller.hasClients && controller.positions.length == 1) {
          final pos = controller.position;
          fadeTop = pos.extentBefore > 2.0;
          fadeBottom = pos.extentAfter > 2.0;
        }
        if (!fadeTop && !fadeBottom) return inner!;
        return ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (bounds) {
            final h = math.max(1.0, bounds.height);
            final edge = (14.0 / h).clamp(0.0, 0.14);
            return ui.Gradient.linear(
              Offset.zero,
              Offset(0, h),
              <Color>[
                fadeTop ? const Color(0x00FFFFFF) : const Color(0xFFFFFFFF),
                const Color(0xFFFFFFFF),
                const Color(0xFFFFFFFF),
                fadeBottom ? const Color(0x00FFFFFF) : const Color(0xFFFFFFFF),
              ],
              <double>[0.0, edge, 1.0 - edge, 1.0],
            );
          },
          child: inner,
        );
      },
    );
  }
}

/// Reports the laid-out height of its child via [onHeightChanged] whenever it
/// changes by more than 1px, so Spotlight's height spring locks onto the exact
/// rendered pixel height with zero overflow and zero trailing void.
class OmniSpotlightMeasuredHeight extends SingleChildRenderObjectWidget {
  const OmniSpotlightMeasuredHeight({
    required this.onHeightChanged,
    super.child,
    super.key,
  });

  final ValueChanged<double> onHeightChanged;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderOmniSpotlightMeasuredHeight(onHeightChanged);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderOmniSpotlightMeasuredHeight renderObject,
  ) {
    renderObject.onHeightChanged = onHeightChanged;
  }
}

class _RenderOmniSpotlightMeasuredHeight extends RenderProxyBox {
  _RenderOmniSpotlightMeasuredHeight(this.onHeightChanged);

  ValueChanged<double> onHeightChanged;
  double? _lastReported;

  @override
  void performLayout() {
    super.performLayout();
    final h = size.height;
    if (_lastReported == null || (h - _lastReported!).abs() > 1.0) {
      _lastReported = h;
      WidgetsBinding.instance.addPostFrameCallback((_) => onHeightChanged(h));
    }
  }
}

/// Deterministic initial height estimate for Spotlight's expanded body so the
/// unified spring kicks off on frame 0 without waiting for a measurement pass.
double estimateSpotlightBodyHeight({
  required bool listed,
  required bool showPreview,
  required bool hasActionsMenu,
  required int actionsCount,
  required bool showAppGrid,
  required bool showAppCategories,
  required int appCategoryCount,
  required bool showFileGrid,
  required bool showFileFilters,
  required bool showGlobalFilters,
  required bool showFooter,
  required bool showSuggestedDivider,
  required bool hasQuery,
  required int appGridColumns,
  required int fileGridColumns,
  required double maxListHeight,
  required double maxBodyHeight,
  required List<OmniLauncherEntry> ordered,
  required List<OmniSpotlightSection> sections,
}) {
  if (!listed) return 0.0;
  final chromeH = showFooter ? 36.0 : 1.0;
  if (showPreview) {
    final extra = showFileFilters ? 42.0 : 0.0;
    return math.min(maxBodyHeight, chromeH + extra + maxListHeight);
  }
  if (hasActionsMenu) {
    final listH = (16.0 + 28.0 + actionsCount * 40.0).clamp(
      64.0,
      maxListHeight,
    );
    return chromeH + listH;
  }
  if (showAppGrid) {
    final catH = showAppCategories && appCategoryCount >= 2 ? 42.0 : 0.0;
    final gridH = computeSpotlightGridCanvasHeight(
      itemCount: ordered.length,
      columns: appGridColumns,
      rowHeight: 102.0,
      rowGap: 10.0,
      verticalPadding: 30.0,
      maxListHeight: maxListHeight,
      showDivider: showSuggestedDivider,
      hasQuery: hasQuery,
    );
    return math.min(maxBodyHeight, chromeH + catH + gridH);
  }
  if (showFileGrid) {
    final gridH = computeSpotlightGridCanvasHeight(
      itemCount: ordered.length,
      columns: fileGridColumns,
      rowHeight: 112.0,
      rowGap: 8.0,
      verticalPadding: 52.0,
      maxListHeight: maxListHeight,
      hasQuery: hasQuery,
    );
    return math.min(maxBodyHeight, chromeH + 42.0 + gridH);
  }
  final filterH = (showFileFilters ? 42.0 : 0.0) +
      (showGlobalFilters ? 40.0 : 0.0);
  if (ordered.isEmpty) return chromeH + filterH + 56.0;
  var contentH = 20.0;
  for (final sec in sections) {
    if (sec.title.isNotEmpty) contentH += 34.0;
    for (final e in sec.entries) {
      contentH += e.mode == OmniLauncherMode.calc ? 68.0 : 54.0;
    }
  }
  final clampedList = contentH.clamp(56.0, maxListHeight);
  return math.min(maxBodyHeight, chromeH + filterH + clampedList);
}
