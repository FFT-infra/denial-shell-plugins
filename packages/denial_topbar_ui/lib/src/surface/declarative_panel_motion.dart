import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:denial_design/kit_convex_glass.dart';
import 'package:denial_design/kit_feathered_blur.dart';
import 'package:denial_design/kit_glass.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_morph.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_springs.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../panels/nc_motion.dart';

/// Velocity-continuing single-spring edge-slide container (D1 primitive).
///
/// Tracks `(value, velocity)` per `(outputName, surfaceId)` in
/// [shellSurfaceRuntime] (zero static fields, multi-output safe) so rapid
/// close-during-open or reopen-during-close reversals turn smoothly from their
/// instantaneous position and velocity on a single critically damped spring
/// (`NcMotion.slide`).
///
/// Optional [deferHeavyChildren] mounts a lightweight placeholder on frame 0
/// and promotes [child] after the first frame so the opening slide starts
/// without first-frame layout jank.
class DeclarativeEdgeSlideShell extends StatefulWidget {
  const DeclarativeEdgeSlideShell({
    required this.outputName,
    required this.surfaceId,
    required this.edge,
    required this.travelDistance,
    required this.child,
    this.deferHeavyChildren = false,
    super.key,
  });

  final String outputName;
  final String surfaceId;
  final ShellEdgeAttachment edge;
  final double travelDistance;
  final bool deferHeavyChildren;
  final Widget child;

  @override
  State<DeclarativeEdgeSlideShell> createState() =>
      _DeclarativeEdgeSlideShellState();
}

class _DeclarativeEdgeSlideShellState extends State<DeclarativeEdgeSlideShell>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onTick);
  SpringSimulation? _sim;
  Duration _simOrigin = Duration.zero;
  double _value = 0.0;
  double _velocity = 0.0;
  double _target = 1.0;
  Animation<double>? _layerAnim;
  VoidCallback? _finishClose;
  bool _finishSignaled = false;
  bool _bodyMounted = true;

  @override
  void initState() {
    super.initState();
    final saved = shellSurfaceRuntime.edgeSlideMotion(
      widget.outputName,
      widget.surfaceId,
    );
    _value = (saved?.value ?? 0.0).clamp(0.0, 1.0);
    _velocity = saved?.velocity ?? 0.0;
    _bodyMounted = !widget.deferHeavyChildren;
    if (widget.deferHeavyChildren) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_bodyMounted) {
          setState(() => _bodyMounted = true);
        }
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final layer = KitLayer.of(context);
    _finishClose = layer.finish;
    if (_layerAnim != layer.animation) {
      _layerAnim?.removeStatusListener(_onLayerStatus);
      _layerAnim = layer.animation;
      _layerAnim!.addStatusListener(_onLayerStatus);
      _syncTargetForStatus(_layerAnim!.status);
    }
  }

  void _onLayerStatus(AnimationStatus status) => _syncTargetForStatus(status);

  void _syncTargetForStatus(AnimationStatus status) {
    final closing =
        status == AnimationStatus.reverse ||
        status == AnimationStatus.dismissed;
    final nextTarget = closing ? 0.0 : 1.0;
    if (_sim != null && (_target - nextTarget).abs() < 1e-4) return;
    _target = nextTarget;
    _finishSignaled = false;

    if (KitMotion.reduced(context)) {
      _ticker.stop();
      _sim = null;
      _value = nextTarget;
      _velocity = 0.0;
      _saveState();
      if (closing && !_finishSignaled) {
        _finishSignaled = true;
        _finishClose?.call();
      }
      if (mounted) setState(() {});
      return;
    }

    final desc = SpringDescription.withDampingRatio(
      mass: 1.0,
      stiffness: NcMotion.slide.stiffness,
      ratio: NcMotion.slide.dampingRatio,
    );
    _sim = SpringSimulation(desc, _value, nextTarget, _velocity);
    _simOrigin = Duration.zero;
    if (!_ticker.isActive) _ticker.start();
  }

  void _onTick(Duration elapsed) {
    final sim = _sim;
    if (sim == null) {
      _ticker.stop();
      return;
    }
    if (_simOrigin == Duration.zero) _simOrigin = elapsed;
    final t = (elapsed - _simOrigin).inMicroseconds / 1e6;
    _value = sim.x(t);
    _velocity = sim.dx(t);
    _saveState();
    if (sim.isDone(t)) {
      _value = _target;
      _velocity = 0.0;
      _sim = null;
      _ticker.stop();
      _saveState();
      if (_target <= 0.001 && !_finishSignaled) {
        _finishSignaled = true;
        _finishClose?.call();
      }
    }
    if (mounted) setState(() {});
  }

  void _saveState() {
    shellSurfaceRuntime.setEdgeSlideMotion(
      widget.outputName,
      widget.surfaceId,
      value: _value,
      velocity: _velocity,
    );
  }

  @override
  void dispose() {
    _layerAnim?.removeStatusListener(_onLayerStatus);
    _ticker.dispose();
    if (_value <= 0.005) {
      shellSurfaceRuntime.clearEdgeSlideMotion(
        widget.outputName,
        widget.surfaceId,
      );
    } else {
      _saveState();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = (1.0 - _value.clamp(0.0, 1.0)) * math.max(24.0, widget.travelDistance);
    final offset = switch (widget.edge) {
      ShellEdgeAttachment.leftEdge => Offset(-d, 0),
      ShellEdgeAttachment.rightEdge => Offset(d, 0),
      ShellEdgeAttachment.topEdge => Offset(0, -d),
      ShellEdgeAttachment.bottomEdge => Offset(0, d),
      ShellEdgeAttachment.none => Offset(d, 0),
    };
    return Transform.translate(
      offset: offset,
      child: _bodyMounted ? widget.child : const SizedBox.shrink(),
    );
  }
}

/// Generic declarative subpage transition container (C2 primitive).
///
/// Supports `subpageTransition`:
/// - `'tileMorph'`: grows the detail page out of the tapped source tile's rect
///   via [KitMorph] (falling back to a smooth spring cross-fade when opened
///   from IPC with no tap anchor).
/// - `'slide'`: horizontal slide-and-crossfade transition.
/// - `'fade'`: crisp fade transition.
/// - `'instant'`: immediate swap.
class DeclarativeSubpageTransition extends StatefulWidget {
  const DeclarativeSubpageTransition({
    required this.transitionKind,
    required this.rootChild,
    required this.subpageId,
    required this.subpageChild,
    required this.panelRadius,
    this.fadeChildren = true,
    this.anchorGlobalRect,
    this.anchorRadius,
    this.homeOpacityOut,
    super.key,
  });

  final String transitionKind;
  final Widget rootChild;
  final String? subpageId;
  final Widget? subpageChild;
  final double panelRadius;
  final bool fadeChildren;
  final Rect? anchorGlobalRect;
  final double? anchorRadius;
  final ValueNotifier<double>? homeOpacityOut;

  @override
  State<DeclarativeSubpageTransition> createState() =>
      _DeclarativeSubpageTransitionState();
}

class _MorphFadeValue extends Animation<double>
    with AnimationLocalListenersMixin, AnimationLocalStatusListenersMixin {
  _MorphFadeValue(this._value);

  double _value;
  AnimationStatus _status = AnimationStatus.completed;

  @override
  double get value => _value;

  @override
  AnimationStatus get status => _status;

  void setState(double next, AnimationStatus nextStatus) {
    final clamped = next.clamp(0.0, 1.0).toDouble();
    final valueChanged = (clamped - _value).abs() > 1e-4;
    final statusChanged = nextStatus != _status;
    if (!valueChanged && !statusChanged) return;
    _value = clamped;
    _status = nextStatus;
    if (statusChanged) notifyStatusListeners(_status);
    if (valueChanged) notifyListeners();
  }

  @override
  void didRegisterListener() {}

  @override
  void didUnregisterListener() {}
}

class _DeclarativeSubpageTransitionState
    extends State<DeclarativeSubpageTransition>
    with SingleTickerProviderStateMixin {
  static const KitSpringTuning _liquidGrow = KitSpringTuning(380, 0.88);
  static const KitSpringTuning _plainGrow = KitSpringTuning(322, 1);

  static KitSpringTuning _growTuning(KitStyle style) => style.liquid
      ? _liquidGrow
      : style.pace > 1
      ? style.panelGrow
      : _plainGrow;

  late final KitSpring _grow = KitSpring(
    widget.subpageId != null ? 1.0 : 0.0,
    _liquidGrow,
  );
  late final KitSprings _springs = KitSprings(this, <KitSpring>[_grow])
    ..onRest = _rested;
  late final _MorphFadeValue _homeFade = _MorphFadeValue(
    widget.subpageId != null ? 0.0 : 1.0,
  );
  late final _MorphFadeValue _detailShellFade = _MorphFadeValue(
    widget.subpageId != null ? 1.0 : 0.0,
  );
  late final _MorphFadeValue _detailFade = _MorphFadeValue(
    widget.subpageId != null ? 1.0 : 0.0,
  );

  Animation<double>? _layerAnim;
  String? _shownId;
  Widget? _lastDetail;
  Rect? _localFrom;

  @override
  void initState() {
    super.initState();
    _shownId = widget.subpageId;
    _lastDetail = widget.subpageChild;
    _springs.addListener(_syncFade);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final layer = context.dependOnInheritedWidgetOfExactType<KitLayer>()?.animation;
    if (layer != _layerAnim) {
      _layerAnim?.removeListener(_syncFade);
      _layerAnim = layer;
      _layerAnim?.addListener(_syncFade);
    }
    _syncFade();
  }

  void _syncFade() {
    final layer = _layerAnim;
    final layerStatus = layer?.status ?? AnimationStatus.completed;
    final lv = layer?.value.clamp(0.0, 1.0).toDouble() ?? 1.0;
    final hasShown = _shownId != null;
    // Pass linear layer progress on open/close so KitGlass.condenseOpen
    // executes its calibrated 120fps macOS condensation & synchronized close
    // curve undistorted (matching pre-3B _WaveRowFade).
    final layerAlpha = lv;
    final homeFactor = !hasShown
        ? 1.0
        : KitMorph.floatingHomeOpacity(_grow.value);
    final detailShellFactor = !hasShown
        ? 0.0
        : KitMorph.floatingDetailShellOpacity(_grow.value);
    final detailFactor = !hasShown
        ? 0.0
        : KitMorph.floatingDetailOpacity(_grow.value);
    final rawHome = layerAlpha * homeFactor;
    final rawShell = layerAlpha * detailShellFactor;
    // Keep floating BackdropFilter subtrees pre-warmed (alpha = 0.004, zero
    // visible pixels) while a detail page is mounted so neither opening nor
    // returning stalls mid-spring.
    final prewarm = hasShown && layerAlpha > 0.008;
    final homeStatus = hasShown
        ? (rawHome <= 0 ? AnimationStatus.dismissed : AnimationStatus.completed)
        : layerStatus;
    final shellStatus = hasShown && layerStatus == AnimationStatus.reverse
        ? AnimationStatus.reverse
        : (rawShell <= 0
              ? AnimationStatus.dismissed
              : AnimationStatus.completed);
    final detailStatus = rawShell <= 0
        ? AnimationStatus.dismissed
        : AnimationStatus.completed;
    _homeFade.setState(prewarm && rawHome < 0.004 ? 0.004 : rawHome, homeStatus);
    _detailShellFade.setState(
      prewarm && rawShell < 0.004 ? 0.004 : rawShell,
      shellStatus,
    );
    _detailFade.setState(layerAlpha * detailFactor, detailStatus);
    final out = widget.homeOpacityOut;
    if (out != null && (out.value - homeFactor).abs() > 1e-4) {
      out.value = homeFactor;
    }
  }

  void _rested() {
    if (_grow.target == 0 && _shownId != null && mounted) {
      setState(() {
        _shownId = null;
        _lastDetail = null;
      });
      _syncFade();
    }
  }

  @override
  void didUpdateWidget(DeclarativeSubpageTransition old) {
    super.didUpdateWidget(old);
    if (widget.subpageChild != null) {
      _lastDetail = widget.subpageChild;
    }
    if (old.subpageId != widget.subpageId) {
      if (widget.subpageId != null) {
        _shownId = widget.subpageId;
        _resolveLocalAnchor();
      } else if (old.subpageId != null && _shownId == null) {
        _shownId = old.subpageId;
      }
      if (widget.transitionKind == 'tileMorph') {
        final target = widget.subpageId != null ? 1.0 : 0.0;
        _grow
          ..tune(_growTuning(KitStyle.of(context)))
          ..target = target;
        _springs.kick(reduceMotion: KitMotion.reduced(context));
        if (target == 0 && KitMotion.reduced(context)) {
          _shownId = null;
          _lastDetail = null;
        }
        _syncFade();
      } else {
        _shownId = widget.subpageId;
      }
    }
  }

  void _resolveLocalAnchor() {
    final global = widget.anchorGlobalRect;
    if (global == null) {
      _localFrom = null;
      return;
    }
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) {
      _localFrom = null;
      return;
    }
    final localTopLeft = box.globalToLocal(global.topLeft);
    final localBottomRight = box.globalToLocal(global.bottomRight);
    final mapped = Rect.fromPoints(localTopLeft, localBottomRight);
    _localFrom = mapped.width > 4 && mapped.height > 4
        ? mapped
        : (localTopLeft & global.size);
  }

  @override
  void dispose() {
    _layerAnim?.removeListener(_syncFade);
    _springs.removeListener(_syncFade);
    _springs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeKey = ValueKey<String>(widget.subpageId ?? 'root');
    final activeChild = widget.subpageChild ?? widget.rootChild;

    if (widget.transitionKind == 'instant' || KitMotion.reduced(context)) {
      return KeyedSubtree(key: activeKey, child: activeChild);
    }

    if (widget.transitionKind == 'tileMorph') {
      final theme = context.shellTheme;
      final style = KitStyle.of(context);
      final floating = !widget.fadeChildren;
      final toRadius = style.corner(widget.panelRadius);
      final fromRadius = widget.anchorRadius ?? style.corner(14);
      final Widget home = ExcludeFocus(
        excluding: widget.subpageId != null,
        child: floating
            ? KitMorphGlassScope(fade: _homeFade, child: widget.rootChild)
            : widget.rootChild,
      );
      return AnimatedBuilder(
        animation: _springs,
        builder: (context, _) {
          final p = _grow.value;
          final settled = !_springs.moving;
          final rawDetail =
              widget.subpageChild ?? (_shownId != null ? _lastDetail : null);
          final Widget? detail = rawDetail == null
              ? null
              : (floating
                    ? FadeTransition(opacity: _detailFade, child: rawDetail)
                    : rawDetail);
          final double shellRadius = lerpDouble(
            fromRadius,
            toRadius,
            p.clamp(0.0, 1.0),
          )!;
          return KitMorph(
            progress: p,
            from: _localFrom,
            fromRadius: fromRadius,
            toRadius: toRadius,
            plate: floating
                ? const Color(0x00000000)
                : theme.colors.panelBackground.withValues(alpha: 0.14),
            rim: floating
                ? const Color(0x00000000)
                : theme.colors.hairlineSoft,
            settled: settled,
            fadeChildren: widget.fadeChildren,
            anchorDetailToTile: floating,
            home: home,
            detail: detail,
            detailShell: floating && detail != null
                ? KitGlass(
                    material: kitConvexGlassMaterial(
                      context,
                      tier: KitTier.popover,
                    ),
                    tier: KitTier.popover,
                    radius: shellRadius,
                    convexityOverride: kitEffectiveControlCenterConvexity(),
                    blurScale: KitMorph.floatingDetailShellBlurScale(p),
                    grouped: false,
                    blur: true,
                    fade: _detailShellFade,
                  )
                : null,
          );
        },
      );
    }

    if (widget.transitionKind == 'fade' && widget.fadeChildren) {
      return AnimatedSwitcher(
        duration: KitMotion.duration(context, KitMotion.enter),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        layoutBuilder: _topAlignedLayoutBuilder,
        child: KeyedSubtree(key: activeKey, child: activeChild),
      );
    }

    // Default `'slide'`: WinUI 3 / Fluent 2 horizontal drill-in slide + smooth
    // height interpolation on subpage navigation.
    final forward = widget.subpageId != null;
    final dur = KitMotion.duration(context, const Duration(milliseconds: 210));
    return AnimatedSize(
      duration: dur,
      curve: const Cubic(0.1, 0.9, 0.2, 1.0),
      alignment: Alignment.bottomCenter,
      clipBehavior: Clip.hardEdge,
      child: AnimatedSwitcher(
        duration: dur,
        switchInCurve: const Cubic(0.1, 0.9, 0.2, 1.0),
        switchOutCurve: const Cubic(0.7, 0.0, 1.0, 0.5),
        layoutBuilder: _topAlignedLayoutBuilder,
        transitionBuilder: (child, anim) {
          final isIncoming = child.key == activeKey;
          final dx = isIncoming
              ? (forward ? 0.12 : -0.12)
              : (forward ? -0.08 : 0.08);
          final slid = SlideTransition(
            position: Tween<Offset>(
              begin: Offset(dx, 0),
              end: Offset.zero,
            ).animate(anim),
            child: child,
          );
          return widget.fadeChildren
              ? FadeTransition(opacity: anim, child: slid)
              : slid;
        },
        child: KeyedSubtree(key: activeKey, child: activeChild),
      ),
    );
  }

  static Widget _topAlignedLayoutBuilder(
    Widget? currentChild,
    List<Widget> previousChildren,
  ) => Stack(
    alignment: Alignment.topCenter,
    children: <Widget>[
      ...previousChildren,
      if (currentChild != null) currentChild,
    ],
  );
}

/// Edge-anchored linear dimming scrim painted behind frameless sliding drawers
/// so white-on-wallpaper text remains legible over bright windows.
class DeclarativeEdgeDimPainter extends CustomPainter {
  DeclarativeEdgeDimPainter({
    required this.shown,
    required this.fromLeft,
    required this.strength,
  }) : super(repaint: shown);

  final Animation<double> shown;
  final bool fromLeft;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    final alpha = strength * shown.value.clamp(0.0, 1.0);
    if (alpha <= 0 || size.isEmpty) return;
    Color dark(double share) =>
        Color.fromRGBO(0, 0, 0, (alpha * share).clamp(0.0, 1.0));
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: fromLeft ? Alignment.centerLeft : Alignment.centerRight,
          end: fromLeft ? Alignment.centerRight : Alignment.centerLeft,
          colors: <Color>[dark(1), dark(0.82), dark(0.3), dark(0)],
          stops: const <double>[0, 0.55, 0.82, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(DeclarativeEdgeDimPainter old) =>
      old.shown != shown ||
      old.fromLeft != fromLeft ||
      old.strength != strength;
}

/// Builds either the single-pass feathered progressive backdrop blur behind
/// floating Control Centre grids or the linear edge dimming scrim behind
/// sliding drawers.
Widget? buildDeclarativeBackdropEffect({
  required ShellSurfaceSpec surface,
  required Animation<double> shown,
  required bool edgeFromLeft,
  required double sceneWidth,
  required double sceneHeight,
  required double barTop,
  required double resolvedW,
  required double resolvedMaxH,
  required double sidePad,
  required double defaultScrimStrength,
  required double defaultScrimReach,
  required bool allowFeatheredBlur,
  required bool dark,
  ValueListenable<double>? featheredOpacityFactor,
}) {
  final usesFeatheredBlur =
      allowFeatheredBlur && surface.config['featheredBlur'] == true;
  if (usesFeatheredBlur) {
    final rawReach = surface.config['featheredBlurReach'];
    final reach = rawReach is num && rawReach.isFinite
        ? rawReach.toDouble().clamp(40.0, 360.0)
        : 220.0;
    final rawBottom = surface.config['featheredBlurBottom'];
    final bottomFeather = rawBottom is num && rawBottom.isFinite
        ? rawBottom.toDouble().clamp(0.0, 280.0)
        : 180.0;
    final rawRadius = surface.config['featheredBlurRadius'];
    final maxRadius = rawRadius is num && rawRadius.isFinite
        ? rawRadius.toDouble().clamp(4.0, 36.0)
        : 18.0;
    final rawVeil = surface.config['featheredBlurVeil'];
    final veilAlpha = rawVeil is num && rawVeil.isFinite
        ? rawVeil.toDouble().clamp(0.0, 0.22)
        : 0.022;
    final availH = math.max(1.0, sceneHeight - barTop);
    final blurW = math.min(sceneWidth, resolvedW + sidePad + reach);
    final rawMaxH = surface.config['featheredBlurHeight'];
    final contentCapH = rawMaxH is num && rawMaxH.isFinite
        ? rawMaxH.toDouble().clamp(240.0, availH)
        : math.min(resolvedMaxH, 660.0);
    final blurH = math.min(availH, contentCapH + bottomFeather);
    final originX = edgeFromLeft ? 0.0 : math.max(0.0, sceneWidth - blurW);
    return Positioned(
      key: const ValueKey<String>('declarative_backdrop_effect'),
      left: edgeFromLeft ? 0 : null,
      right: edgeFromLeft ? null : 0,
      top: barTop,
      width: blurW,
      height: blurH,
      child: IgnorePointer(
        child: RepaintBoundary(
          child: KitFeatheredBackdropBlur(
            shown: shown,
            intensityFactor: featheredOpacityFactor,
            originX: originX,
            originY: barTop,
            width: blurW,
            height: blurH,
            horizontalFeatherPx: reach,
            bottomFeatherPx: bottomFeather,
            fromLeft: edgeFromLeft,
            maxRadius: maxRadius,
            veilAlpha: veilAlpha,
            dark: dark,
          ),
        ),
      ),
    );
  }

  final usesEdgeScrim = surface.config['edgeScrim'] == true;
  if (!usesEdgeScrim) return null;
  final rawScrimOpacity = surface.config['edgeScrimOpacity'];
  final edgeScrimStrength =
      rawScrimOpacity is num && rawScrimOpacity.isFinite
      ? rawScrimOpacity.toDouble().clamp(0.0, 0.8)
      : defaultScrimStrength;
  final rawScrimReach = surface.config['edgeScrimReach'];
  final edgeScrimReach = rawScrimReach is num && rawScrimReach.isFinite
      ? rawScrimReach.toDouble().clamp(0.0, 400.0)
      : defaultScrimReach;
  return Positioned(
    key: const ValueKey<String>('declarative_backdrop_effect'),
    left: edgeFromLeft ? 0 : null,
    right: edgeFromLeft ? null : 0,
    top: 0,
    bottom: 0,
    width: math.min(sceneWidth, resolvedW + sidePad + edgeScrimReach),
    child: IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: DeclarativeEdgeDimPainter(
            shown: shown,
            fromLeft: edgeFromLeft,
            strength: edgeScrimStrength,
          ),
        ),
      ),
    ),
  );
}

/// Generic subpage back header rendered when a declarative subpage does not
/// supply its own self-headed title bar.
class DeclarativeSubpageBackHeader extends StatelessWidget {
  const DeclarativeSubpageBackHeader({
    required this.title,
    required this.onBack,
    super.key,
  });

  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    return Row(
      children: <Widget>[
        Pressable(
          onTap: onBack,
          scale: Pressable.small,
          shape: BorderRadius.circular(style.corner(8)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  KitIcons.chevronLeft,
                  size: 14,
                  color: style.accent(theme),
                ),
                const SizedBox(width: 4),
                Text(
                  kitTr(context, 'Back'),
                  style: KitTypography.caption.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: style.accent(theme),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: KitTypography.title.copyWith(
              fontSize: 14,
              color: theme.colors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
