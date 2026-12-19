import 'dart:math' as math;

import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import 'kit_glass.dart';
import 'kit_material.dart';
import 'kit_motion.dart';
import 'kit_pressable.dart';
import 'kit_springs.dart';
import 'kit_style.dart';

/// High-legibility white ink palette for smoked convex Liquid Glass surfaces,
/// lifting secondary/tertiary labels so subtitles remain crisp over bright
/// windows without preset-specific hardcoding.
final ShellColorScheme kitHighContrastDarkGlassColors = ShellColorScheme(
  brightness: Brightness.dark,
  background: ShellColorScheme.dark.background,
  surfaceContainerLow: ShellColorScheme.dark.surfaceContainerLow,
  surfaceContainer: ShellColorScheme.dark.surfaceContainer,
  surfaceContainerHigh: ShellColorScheme.dark.surfaceContainerHigh,
  surfaceContainerHighest: ShellColorScheme.dark.surfaceContainerHighest,
  textPrimary: const Color(0xffffffff),
  panelText: const Color(0xffffffff),
  textSecondary: const Color(0xd6ffffff),
  textTertiary: const Color(0xa8ffffff),
  panelBackground: ShellColorScheme.dark.panelBackground,
  panelBackgroundBottom: ShellColorScheme.dark.panelBackgroundBottom,
  panelHighlight: ShellColorScheme.dark.panelHighlight,
  tileOff: ShellColorScheme.dark.tileOff,
  tileIcon: ShellColorScheme.dark.tileIcon,
  chip: ShellColorScheme.dark.chip,
  overviewScrim: ShellColorScheme.dark.overviewScrim,
  hairline: ShellColorScheme.dark.hairline,
  hairlineSoft: ShellColorScheme.dark.hairlineSoft,
  hairlineWindow: ShellColorScheme.dark.hairlineWindow,
  windowFrameSurface: ShellColorScheme.dark.windowFrameSurface,
  shadow: ShellColorScheme.dark.shadow,
  shadowSoft: ShellColorScheme.dark.shadowSoft,
  brightnessTrack: ShellColorScheme.dark.brightnessTrack,
  volumeTrack: ShellColorScheme.dark.volumeTrack,
  wallpaperEffectTrack: ShellColorScheme.dark.wallpaperEffectTrack,
  sliderThumb: ShellColorScheme.dark.sliderThumb,
  glyphInactive: ShellColorScheme.dark.glyphInactive,
  gesturePill: ShellColorScheme.dark.gesturePill,
  gestureArmed: ShellColorScheme.dark.gestureArmed,
  fallbackAppIcon: ShellColorScheme.dark.fallbackAppIcon,
  launchSurface: ShellColorScheme.dark.launchSurface,
  performanceGood: ShellColorScheme.dark.performanceGood,
  performanceWarning: ShellColorScheme.dark.performanceWarning,
  performanceBad: ShellColorScheme.dark.performanceBad,
);

/// Synthesizes the neutral cool-crystal 3D convex Liquid Glass [KitMaterial]
/// driven continuously by [kitGlassFrost] and [kitGlassConvexity].
///
/// Strictly avoids `ImageFilterConfig.compose` and uses native hardware
/// [KitGlass] composition.
KitMaterial kitConvexGlassMaterial(
  BuildContext context, {
  KitTier tier = KitTier.popover,
}) {
  final base = kitMaterialOf(context, tier);
  final style = KitStyle.of(context);
  if (kitGlassTint.value || style.surfaceMode == KitSurfaceMode.solid) {
    return base;
  }
  final dark = context.shellTheme.brightness == Brightness.dark;
  final systemDark =
      MediaQuery.maybeOf(context)?.platformBrightness == Brightness.dark;
  final tuning = kitResolveEffectiveMacLiquidGlass(
    tier,
    dark: dark,
    controlCenter: true,
    systemDark: systemDark,
  );
  return KitMaterial(
    fill: KitTone(0xffffff, tuning.fillOpacity),
    saturation: tuning.saturation,
    radius: base.radius,
    continuous: base.continuous,
    outer: KitLine(
      KitTone(KitTone.black, tuning.outerRimAlpha),
      width: tuning.outerRimWidth,
      edges: KitEdges.all,
    ),
    inner: KitLine(
      KitTone(KitTone.white, tuning.innerRimAlpha),
      width: tuning.innerRimWidth,
      edges: KitEdges.specular,
      tail: tuning.innerRimTail,
      reach: tuning.innerRimReach,
    ),
    shadow: const KitShadow(KitTone(KitTone.black, 0.078), blur: 20, dy: 4),
  );
}

/// Supplies a morph fade [Animation] to descendant [KitConvexGlassShell] tiles
/// so floating home grids fade via [KitGlass.fade] without intermediate opacity
/// layers clipping desktop backdrop blur.
class KitMorphGlassScope extends InheritedWidget {
  const KitMorphGlassScope({
    required this.fade,
    required super.child,
    super.key,
  });

  final Animation<double>? fade;

  static Animation<double>? maybeFadeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<KitMorphGlassScope>()
      ?.fade;

  @override
  bool updateShouldNotify(KitMorphGlassScope oldWidget) =>
      fade != oldWidget.fade;
}

/// Generic 3D convex interactive Liquid Glass shell (C1 primitive) combining:
/// - Pointer-tracking specular highlight (`hoverOrigin`)
/// - Spring-driven hover lift & press growth (`Pressable.glassPressTuning`)
/// - Directional rubber-band drag pull and squash/stretch deformation
/// - Optional [highContrastDarkGlass] white-ink theme override
///
/// Safe for single-`BackdropGroup` surfaces and never wraps `BackdropFilter`
/// in `Opacity` or `FadeTransition`.
class KitConvexGlassShell extends StatefulWidget {
  const KitConvexGlassShell({
    required this.radius,
    required this.child,
    this.tier = KitTier.popover,
    this.interactive = true,
    this.highContrastDarkGlass = false,
    this.hoverDarken = false,
    this.hovered = false,
    this.pressed = false,
    this.grouped = false,
    this.condenseOpen = true,
    this.fade,
    this.convexityOverride,
    this.opticalSizeHint,
    this.material,
    super.key,
  });

  final double radius;
  final Widget child;
  final KitTier tier;
  final bool interactive;
  final bool highContrastDarkGlass;
  final bool hoverDarken;
  final bool hovered;
  final bool pressed;
  final bool grouped;
  final bool condenseOpen;
  final Animation<double>? fade;
  final double? convexityOverride;
  final double? opticalSizeHint;
  final KitMaterial? material;

  @override
  State<KitConvexGlassShell> createState() => _KitConvexGlassShellState();
}

class _KitConvexGlassShellState extends State<KitConvexGlassShell>
    with SingleTickerProviderStateMixin {
  static const KitSpringTuning _hoverTuning = KitSpringTuning(420, 0.94);

  late final KitSpring _hoverSpring = KitSpring(0.0, _hoverTuning);
  late final KitSpring _pressSpring = KitSpring(
    0.0,
    Pressable.glassPressTuning,
  );
  late final KitSprings _springs = KitSprings(this, <KitSpring>[
    _hoverSpring,
    _pressSpring,
  ]);

  bool _pointerHovered = false;
  bool _pointerPressed = false;
  Alignment _hoverOrigin = Alignment.center;
  Alignment _pressOrigin = Alignment.center;
  Offset? _downLocal;
  Offset _dragPull = Offset.zero;
  double _stretchX = 1.0;
  double _stretchY = 1.0;

  bool get _effectivePressed => widget.pressed || _pointerPressed;

  @override
  void initState() {
    super.initState();
    watchKitInput();
    touchInput.addListener(_onTouchInput);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTargets();
  }

  @override
  void didUpdateWidget(KitConvexGlassShell old) {
    super.didUpdateWidget(old);
    if (!widget.interactive && _pointerHovered) {
      _pointerHovered = false;
    }
    if (old.pressed && !widget.pressed && !_pointerPressed) {
      _resetDrag();
    }
    if (old.hovered != widget.hovered ||
        old.pressed != widget.pressed ||
        old.interactive != widget.interactive) {
      _syncTargets();
    }
  }

  @override
  void dispose() {
    touchInput.removeListener(_onTouchInput);
    _springs.dispose();
    super.dispose();
  }

  void _onTouchInput() {
    if (touchInput.value && _pointerHovered && mounted) {
      setState(() => _pointerHovered = false);
      _syncTargets();
    }
  }

  void _syncTargets() {
    final effectiveHovered =
        widget.interactive &&
        !touchInput.value &&
        (_pointerHovered || widget.hovered);
    final nextHover = effectiveHovered ? 1.0 : 0.0;
    final nextPress = _effectivePressed ? 1.0 : 0.0;
    if (nextHover == _hoverSpring.target && nextPress == _pressSpring.target) {
      return;
    }
    _hoverSpring.target = nextHover;
    _pressSpring.target = nextPress;
    _springs.kick(reduceMotion: KitMotion.reduced(context));
  }

  Alignment? _alignmentAt(Offset globalPosition) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || box.size.isEmpty) return null;
    final local = box.globalToLocal(globalPosition);
    final ax = ((local.dx / box.size.width) * 2.0 - 1.0).clamp(-1.0, 1.0);
    final ay = ((local.dy / box.size.height) * 2.0 - 1.0).clamp(-1.0, 1.0);
    return Alignment(ax, ay);
  }

  static bool _isTouchKind(PointerDeviceKind kind) =>
      kind == PointerDeviceKind.touch || kind == PointerDeviceKind.stylus;

  void _onHoverEnter(PointerEnterEvent event) {
    if (!widget.interactive || touchInput.value || _isTouchKind(event.kind)) {
      return;
    }
    final next = _alignmentAt(event.position);
    setState(() {
      _pointerHovered = true;
      if (next != null) _hoverOrigin = next;
    });
    _syncTargets();
  }

  void _onHoverMove(PointerHoverEvent event) {
    if (!widget.interactive || touchInput.value || _isTouchKind(event.kind)) {
      return;
    }
    final next = _alignmentAt(event.position);
    if (next == null) return;
    final dx = next.x - _hoverOrigin.x;
    final dy = next.y - _hoverOrigin.y;
    if (!_pointerHovered || dx * dx + dy * dy > 0.0002) {
      setState(() {
        _pointerHovered = true;
        _hoverOrigin = next;
      });
      _syncTargets();
    }
  }

  void _onHoverExit(PointerExitEvent _) {
    if (!_pointerHovered) return;
    setState(() => _pointerHovered = false);
    _syncTargets();
  }

  void _onPointerDown(PointerDownEvent event) {
    if (!widget.interactive) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || box.size.isEmpty) return;
    _downLocal = box.globalToLocal(event.position);
    _dragPull = Offset.zero;
    _stretchX = 1.0;
    _stretchY = 1.0;
    final next = _alignmentAt(event.position);
    setState(() {
      _pointerPressed = true;
      if (next != null) _pressOrigin = next;
    });
    _syncTargets();
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (!_effectivePressed || _downLocal == null) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || box.size.isEmpty) return;
    final local = box.globalToLocal(event.position);
    final w = box.size.width;
    final h = box.size.height;
    final aspect = w / h;
    final dx = (local.dx - _downLocal!.dx) / aspect;
    final dy = local.dy - _downLocal!.dy;
    final len = math.sqrt(dx * dx + dy * dy);
    final nextOrigin = _alignmentAt(event.position) ?? _pressOrigin;
    if (len < 0.5) {
      if (_dragPull != Offset.zero || _stretchX != 1.0 || _stretchY != 1.0) {
        setState(() {
          _pressOrigin = nextOrigin;
          _dragPull = Offset.zero;
          _stretchX = 1.0;
          _stretchY = 1.0;
        });
      }
      return;
    }
    final nx = dx / len;
    final ny = dy / len;
    final rubber = 1.0 - 1.0 / (1.0 + len / h / (5.0 * aspect));
    final stretch = 1.0 + (4.2 / h) * rubber * (nx.abs() - ny.abs()).abs();
    final horizontal = nx.abs() > ny.abs();
    setState(() {
      _pressOrigin = nextOrigin;
      _stretchX = horizontal ? stretch : 1.0 / stretch;
      _stretchY = horizontal ? 1.0 / stretch : stretch;
      _dragPull = Offset(nx * 4.5 * rubber, ny * 4.5 * rubber);
    });
  }

  void _resetDrag() {
    _downLocal = null;
    _pointerPressed = false;
    _dragPull = Offset.zero;
    _stretchX = 1.0;
    _stretchY = 1.0;
  }

  void _onPointerEnd() {
    if (!_pointerPressed && _downLocal == null) return;
    if (mounted) {
      setState(_resetDrag);
      _syncTargets();
    } else {
      _resetDrag();
    }
  }

  @override
  Widget build(BuildContext context) {
    final material =
        widget.material ?? kitConvexGlassMaterial(context, tier: widget.tier);
    final convexity =
        widget.convexityOverride ?? kitEffectiveControlCenterConvexity();

    Widget content = widget.child;
    if (widget.highContrastDarkGlass) {
      final baseTheme = context.shellTheme;
      content = ShellTheme(
        data: baseTheme.copyWith(colors: kitHighContrastDarkGlassColors),
        child: content,
      );
    }

    Widget shell = AnimatedBuilder(
      animation: _springs,
      child: content,
      builder: (context, child) {
        final h = _hoverSpring.value.clamp(0.0, 1.0).toDouble();
        final p = _pressSpring.value.clamp(0.0, 1.0).toDouble();
        final t = p.clamp(0.0, 1.15).toDouble();
        final scale = 1.0 + (Pressable.glassGrow - 1.0) * p;
        final sx = scale * (1.0 + (_stretchX - 1.0) * t);
        final sy = scale * (1.0 + (_stretchY - 1.0) * t);
        final pull = _dragPull * p.clamp(0.0, 1.0);
        return Transform.translate(
          offset: pull,
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.diagonal3Values(sx, sy, 1),
            child: KitGlass(
              material: material,
              tier: widget.tier,
              radius: widget.radius,
              convexityOverride: convexity,
              opticalSizeHint: widget.opticalSizeHint,
              grouped: widget.grouped,
              condenseOpen: widget.condenseOpen,
              fadeFocusBlur: widget.condenseOpen ? 3.5 : 0.0,
              fade: widget.fade ?? KitMorphGlassScope.maybeFadeOf(context),
              hover: h,
              hoverOrigin: _hoverOrigin,
              hoverDarken: widget.hoverDarken,
              press: p,
              pressOrigin: _pressOrigin,
              child: child!,
            ),
          ),
        );
      },
    );

    if (!widget.interactive) return shell;
    return MouseRegion(
      opaque: false,
      onEnter: _onHoverEnter,
      onHover: _onHoverMove,
      onExit: _onHoverExit,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _onPointerDown,
        onPointerMove: _onPointerMove,
        onPointerUp: (_) => _onPointerEnd(),
        onPointerCancel: (_) => _onPointerEnd(),
        child: shell,
      ),
    );
  }
}
