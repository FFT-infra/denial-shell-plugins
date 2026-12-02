import 'dart:math' as math;

import 'package:denial_shell_kit/kit_motion.dart';
import 'package:denial_shell_kit/kit_springs.dart';
import 'package:denial_shell_kit/kit_style.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Shared Guard-7-safe micro-interaction slot for tray icons, cards, and rows.
///
/// Uses a translucent [Listener] + [MouseRegion] so pointer hover and press
/// scale work cleanly without competing with child SNI gesture handlers or
/// long-press/modifier drag-reorder detectors. Never wrap a `BackdropFilter`.
class TrayInteractiveSlot extends StatefulWidget {
  const TrayInteractiveSlot({
    required this.child,
    required this.radius,
    this.width,
    this.height,
    this.padding,
    this.alignment,
    this.baseColor = Colors.transparent,
    this.hoverColor,
    this.pressColor,
    this.borderColor,
    this.highlightBorderColor,
    this.highlighted = false,
    this.borderWidth = 1.0,
    this.highlightBorderWidth = 1.5,
    this.hoverScale = 1.04,
    this.pressScale = 0.92,
    this.dropIndicatorEdge,
    this.accentColor,
    this.cursor,
    this.onTap,
    super.key,
  });

  final Widget child;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final AlignmentGeometry? alignment;
  final double radius;
  final Color baseColor;
  final Color? hoverColor;
  final Color? pressColor;
  final Color? borderColor;
  final Color? highlightBorderColor;
  final bool highlighted;
  final double borderWidth;
  final double highlightBorderWidth;
  final double hoverScale;
  final double pressScale;
  final AxisDirection? dropIndicatorEdge;
  final Color? accentColor;
  final MouseCursor? cursor;
  final VoidCallback? onTap;

  @override
  State<TrayInteractiveSlot> createState() => _TrayInteractiveSlotState();
}

class _TrayInteractiveSlotState extends State<TrayInteractiveSlot> {
  bool _hovered = false;
  bool _pressed = false;

  void _setHovered(bool value) {
    if (_hovered == value) return;
    setState(() => _hovered = value);
  }

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final reduced = KitMotion.reduced(context);
    final scaleDur = KitMotion.duration(
      context,
      const Duration(milliseconds: 110),
    );
    final fillDur = KitMotion.duration(
      context,
      const Duration(milliseconds: 120),
    );
    final fill = _pressed
        ? (widget.pressColor ?? widget.hoverColor ?? widget.baseColor)
        : (_hovered ? (widget.hoverColor ?? widget.baseColor) : widget.baseColor);
    final scale = reduced
        ? 1.0
        : (_pressed
              ? widget.pressScale
              : (_hovered ? widget.hoverScale : 1.0));
    final border = widget.highlighted && widget.highlightBorderColor != null
        ? Border.all(
            color: widget.highlightBorderColor!,
            width: widget.highlightBorderWidth,
          )
        : (widget.borderColor != null
              ? Border.all(color: widget.borderColor!, width: widget.borderWidth)
              : null);

    Widget slot = AnimatedContainer(
      duration: fillDur,
      curve: KitMotion.outCubic,
      width: widget.width,
      height: widget.height,
      padding: widget.padding,
      alignment: widget.alignment,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(widget.radius),
        border: border,
      ),
      child: widget.child,
    );

    if (scale != 1.0 || scaleDur > Duration.zero) {
      slot = AnimatedScale(
        duration: scaleDur,
        curve: KitMotion.outCubic,
        scale: scale,
        child: slot,
      );
    }

    final dropEdge = widget.dropIndicatorEdge;
    if (dropEdge != null) {
      final caretColor =
          widget.accentColor ?? widget.highlightBorderColor ?? Colors.white;
      final horizontalBar =
          dropEdge == AxisDirection.up || dropEdge == AxisDirection.down;
      slot = Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          slot,
          Positioned(
            left: dropEdge == AxisDirection.right ? null : (horizontalBar ? 3 : -1),
            right: dropEdge == AxisDirection.left ? null : (horizontalBar ? 3 : -1),
            top: dropEdge == AxisDirection.down ? null : (horizontalBar ? -1 : 3),
            bottom: dropEdge == AxisDirection.up ? null : (horizontalBar ? -1 : 3),
            width: horizontalBar ? null : 2.2,
            height: horizontalBar ? 2.2 : null,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: caretColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
        ],
      );
    }

    slot = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        if ((event.buttons & kPrimaryMouseButton) != 0) _setPressed(true);
      },
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: slot,
    );

    if (widget.onTap != null) {
      slot = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: slot,
      );
    }

    return MouseRegion(
      cursor:
          widget.cursor ??
          (widget.onTap != null ? SystemMouseCursors.click : MouseCursor.defer),
      onEnter: (_) => _setHovered(true),
      onExit: (_) {
        _setHovered(false);
        _setPressed(false);
      },
      child: slot,
    );
  }
}

/// Smooth pill/icon action button replacing raw Material [InkWell] ripples
/// inside tray panels.
class TrayActionChip extends StatelessWidget {
  const TrayActionChip({
    required this.child,
    required this.onTap,
    required this.radius,
    this.padding = EdgeInsets.zero,
    this.width,
    this.height,
    this.alignment = Alignment.center,
    this.active = false,
    this.tooltip,
    this.fillColor = Colors.transparent,
    this.hoverFillColor,
    this.pressFillColor,
    this.activeFillColor,
    this.borderColor,
    this.activeBorderColor,
    this.pressScale = 0.94,
    this.hoverScale = 1.02,
    super.key,
  });

  final Widget child;
  final VoidCallback onTap;
  final double radius;
  final EdgeInsetsGeometry padding;
  final double? width;
  final double? height;
  final AlignmentGeometry? alignment;
  final bool active;
  final String? tooltip;
  final Color fillColor;
  final Color? hoverFillColor;
  final Color? pressFillColor;
  final Color? activeFillColor;
  final Color? borderColor;
  final Color? activeBorderColor;
  final double pressScale;
  final double hoverScale;

  @override
  Widget build(BuildContext context) {
    final slot = TrayInteractiveSlot(
      width: width,
      height: height,
      padding: padding,
      alignment: alignment,
      radius: radius,
      baseColor: active ? (activeFillColor ?? fillColor) : fillColor,
      hoverColor: active
          ? (activeFillColor ?? hoverFillColor ?? fillColor)
          : hoverFillColor,
      pressColor: pressFillColor,
      borderColor: active ? activeBorderColor : borderColor,
      hoverScale: hoverScale,
      pressScale: pressScale,
      cursor: SystemMouseCursors.click,
      onTap: onTap,
      child: child,
    );
    if (tooltip == null || tooltip!.isEmpty) return slot;
    return Tooltip(message: tooltip!, child: slot);
  }
}

/// Lightweight one-shot mount entrance stagger for flyout items (no timers).
///
/// Never wrap a `BackdropFilter` with this widget.
class TrayStaggerReveal extends StatefulWidget {
  const TrayStaggerReveal({
    required this.index,
    required this.child,
    this.axis = Axis.vertical,
    this.stepMs = 14,
    this.maxDelayMs = 84,
    this.durationMs = 190,
    this.slideOffset = 5.0,
    this.enabled = true,
    super.key,
  });

  final int index;
  final Widget child;
  final Axis axis;
  final int stepMs;
  final int maxDelayMs;
  final int durationMs;
  final double slideOffset;
  final bool enabled;

  @override
  State<TrayStaggerReveal> createState() => _TrayStaggerRevealState();
}

class _TrayStaggerRevealState extends State<TrayStaggerReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Animation<double> _curve;
  bool _started = false;
  bool _disabled = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
    _curve = _controller;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final reduced = !widget.enabled || KitMotion.reduced(context);
    if (reduced) {
      _disabled = true;
      _controller.value = 1.0;
      return;
    }
    final delayMs = (widget.index * widget.stepMs).clamp(0, widget.maxDelayMs);
    final totalMs = delayMs + widget.durationMs;
    _controller.duration = KitMotion.duration(
      context,
      Duration(milliseconds: totalMs),
    );
    final delayFrac = totalMs <= 0 ? 0.0 : (delayMs / totalMs).clamp(0.0, 0.85);
    _curve = CurvedAnimation(
      parent: _controller,
      curve: Interval(delayFrac, 1.0, curve: KitMotion.outCubic),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_disabled || !widget.enabled || KitMotion.reduced(context)) {
      return widget.child;
    }
    final horizontal = widget.axis == Axis.horizontal;
    return AnimatedBuilder(
      animation: _curve,
      child: widget.child,
      builder: (context, child) {
        final t = _curve.value.clamp(0.0, 1.0);
        if (t >= 0.999) return child!;
        final shift = widget.slideOffset * (1.0 - t);
        return Transform.translate(
          offset: horizontal ? Offset(-shift, 0) : Offset(0, -shift),
          child: Transform.scale(
            scale: 0.95 + 0.05 * t,
            child: Opacity(opacity: t, child: child),
          ),
        );
      },
    );
  }
}

/// 120fps spring reveal for collapsible sub-sections inside tray flyouts
/// (`Always Hidden` tier in capsule shelf, grid flyout, or labeled drawer).
///
/// Keeps collapsed children warm in [Offstage] by default so SNI icons do not
/// flash unready placeholders when revealed. Never wrap a `BackdropFilter`.
class TraySpringReveal extends StatefulWidget {
  const TraySpringReveal({
    required this.expanded,
    required this.axis,
    required this.child,
    this.featherExtent = 20.0,
    this.keepAliveOffstage = true,
    super.key,
  });

  final bool expanded;
  final Axis axis;
  final Widget child;
  final double featherExtent;
  final bool keepAliveOffstage;

  @override
  State<TraySpringReveal> createState() => _TraySpringRevealState();
}

class _TraySpringRevealState extends State<TraySpringReveal>
    with SingleTickerProviderStateMixin {
  static const KitSpringTuning _openTuning = KitSpringTuning(285, 0.98);
  static const KitSpringTuning _closeTuning = KitSpringTuning(350, 1.0);

  late final KitSpring _spring;
  late final KitSprings _springs;
  bool _lastExpanded = false;

  @override
  void initState() {
    super.initState();
    _lastExpanded = widget.expanded;
    _spring = KitSpring(
      widget.expanded ? 1.0 : 0.0,
      widget.expanded ? _openTuning : _closeTuning,
    );
    _springs = KitSprings(
      this,
      <KitSpring>[_spring],
      tolerance: 0.001,
    )..onRest = () {
      if (mounted) setState(() {});
    };
  }

  @override
  void didUpdateWidget(TraySpringReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expanded != widget.expanded ||
        _lastExpanded != widget.expanded) {
      _lastExpanded = widget.expanded;
      _spring
        ..tune(widget.expanded ? _openTuning : _closeTuning)
        ..target = widget.expanded ? 1.0 : 0.0;
      _springs.kick(reduceMotion: KitMotion.reduced(context));
    }
  }

  @override
  void dispose() {
    _springs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final horizontal = widget.axis == Axis.horizontal;
    return AnimatedBuilder(
      animation: _springs,
      child: widget.child,
      builder: (context, child) {
        final t = _spring.value.clamp(0.0, 1.0);
        final opening = _spring.target >= 0.5;
        if (t <= 0.001 && !widget.expanded && !_springs.moving) {
          return widget.keepAliveOffstage
              ? Offstage(offstage: true, child: child)
              : const SizedBox.shrink();
        }
        if (t >= 0.999 && widget.expanded && !_springs.moving) {
          return child!;
        }
        if (t <= 0.001) {
          return widget.keepAliveOffstage
              ? Offstage(offstage: true, child: child)
              : const SizedBox.shrink();
        }

        final opacity = opening
            ? (t / 0.5).clamp(0.0, 1.0)
            : (t / 0.7).clamp(0.0, 1.0);
        final scale = 0.90 + 0.10 * t;
        final scaledChild = Transform.scale(
          scale: scale,
          alignment: horizontal ? Alignment.centerLeft : Alignment.topCenter,
          child: Opacity(opacity: opacity, child: child),
        );
        final aligned = Align(
          alignment: horizontal ? Alignment.centerLeft : Alignment.topCenter,
          widthFactor: horizontal ? t : null,
          heightFactor: horizontal ? null : t,
          child: scaledChild,
        );

        final edgeAlpha = ((t - 0.72) / 0.28).clamp(0.0, 1.0);
        final Widget revealed;
        if (horizontal && edgeAlpha < 0.995 && widget.featherExtent > 0) {
          revealed = ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (Rect bounds) {
              final extent = bounds.width;
              if (extent <= 1.0) {
                return const LinearGradient(
                  colors: <Color>[Colors.white, Colors.white],
                ).createShader(bounds);
              }
              final stop = (1.0 - math.min(widget.featherExtent / extent, 0.55))
                  .clamp(0.0, 0.99);
              return LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                stops: <double>[0.0, stop, 1.0],
                colors: <Color>[
                  Colors.white,
                  Colors.white,
                  Colors.white.withValues(alpha: edgeAlpha),
                ],
              ).createShader(bounds);
            },
            child: aligned,
          );
        } else {
          revealed = aligned;
        }

        return ClipRect(child: revealed);
      },
    );
  }
}
