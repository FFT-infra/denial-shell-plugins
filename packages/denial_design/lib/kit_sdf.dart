import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'kit_material.dart';

/// Shared async loader for `packages/denial_design/shaders/kit_rrect_surface.frag`.
///
/// Mirrors Denial SDK's `window_backdrop_cache.dart` pattern: loads once per
/// isolate, notifies mounted render objects to repaint as soon as compiled,
/// and returns `null` cleanly during cold-start frames or stripped unit tests.
class KitSdfProgram {
  KitSdfProgram._();

  static const String _asset =
      'packages/denial_design/shaders/kit_rrect_surface.frag';

  static final ChangeNotifier _ready = ChangeNotifier();
  static ui.FragmentProgram? _program;
  static bool _started = false;

  static ui.FragmentProgram? get current {
    if (!_started) {
      _started = true;
      unawaited(
        ui.FragmentProgram.fromAsset(_asset).then<void>(
          (program) {
            _program = program;
            // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
            _ready.notifyListeners();
          },
          onError: (Object _, StackTrace _) {},
        ),
      );
    }
    return _program;
  }

  static void addListener(VoidCallback listener) =>
      _ready.addListener(listener);

  static void removeListener(VoidCallback listener) =>
      _ready.removeListener(listener);
}

/// Paints an analytically anti-aliased rounded rectangle or continuous
/// superellipse (fill, optional top/bottom glow, and inner or outer hairline)
/// in a single quad draw call using `kit_rrect_surface.frag`.
///
/// Falls back to [fallback] during the cold shader-load frame or in headless
/// tests where shader assets are unavailable.
class KitSdfSurface extends SingleChildRenderObjectWidget {
  const KitSdfSurface({
    required this.radius,
    required this.continuous,
    required this.fill,
    required this.strokeColor,
    required this.strokeWidth,
    required this.outside,
    required this.edges,
    required this.tail,
    required this.reach,
    this.convexity = 0.0,
    this.bevelWidth = 0.0,
    this.touchOrigin = Alignment.center,
    this.touchIntensity = 0.0,
    this.touchPress = 0.0,
    required this.fallback,
    super.child,
    super.key,
  });

  final double radius;
  final bool continuous;
  final Color fill;
  final Color strokeColor;
  final double strokeWidth;
  final bool outside;
  final KitEdges edges;
  final double tail;
  final double reach;
  final double convexity;
  final double bevelWidth;
  final Alignment touchOrigin;
  final double touchIntensity;
  final double touchPress;
  final void Function(Canvas canvas, Size size) fallback;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderKitSdfSurface(
    devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
    radius: radius,
    continuous: continuous,
    fill: fill,
    strokeColor: strokeColor,
    strokeWidth: strokeWidth,
    outside: outside,
    edges: edges,
    tail: tail,
    reach: reach,
    convexity: convexity,
    bevelWidth: bevelWidth,
    touchOrigin: touchOrigin,
    touchIntensity: touchIntensity,
    touchPress: touchPress,
    fallback: fallback,
  );

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderKitSdfSurface)
      ..devicePixelRatio = MediaQuery.devicePixelRatioOf(context)
      ..radius = radius
      ..continuous = continuous
      ..fill = fill
      ..strokeColor = strokeColor
      ..strokeWidth = strokeWidth
      ..outside = outside
      ..edges = edges
      ..tail = tail
      ..reach = reach
      ..convexity = convexity
      ..bevelWidth = bevelWidth
      ..touchOrigin = touchOrigin
      ..touchIntensity = touchIntensity
      ..touchPress = touchPress
      ..fallback = fallback;
  }
}

class _RenderKitSdfSurface extends RenderProxyBox {
  _RenderKitSdfSurface({
    required this._devicePixelRatio,
    required this._radius,
    required this._continuous,
    required this._fill,
    required this._strokeColor,
    required this._strokeWidth,
    required this._outside,
    required this._edges,
    required this._tail,
    required this._reach,
    required this._convexity,
    required this._bevelWidth,
    required this._touchOrigin,
    required this._touchIntensity,
    required this._touchPress,
    required this.fallback,
  });

  double _devicePixelRatio;
  double _radius;
  bool _continuous;
  Color _fill;
  Color _strokeColor;
  double _strokeWidth;
  bool _outside;
  KitEdges _edges;
  double _tail;
  double _reach;
  double _convexity;
  double _bevelWidth;
  Alignment _touchOrigin;
  double _touchIntensity;
  double _touchPress;
  void Function(Canvas canvas, Size size) fallback;

  ui.FragmentShader? _shader;
  final Paint _paint = Paint();

  set devicePixelRatio(double v) {
    if (_devicePixelRatio == v) return;
    _devicePixelRatio = v;
    markNeedsPaint();
  }

  set radius(double v) {
    if (_radius == v) return;
    _radius = v;
    markNeedsPaint();
  }

  set continuous(bool v) {
    if (_continuous == v) return;
    _continuous = v;
    markNeedsPaint();
  }

  set fill(Color v) {
    if (_fill == v) return;
    _fill = v;
    markNeedsPaint();
  }

  set strokeColor(Color v) {
    if (_strokeColor == v) return;
    _strokeColor = v;
    markNeedsPaint();
  }

  set strokeWidth(double v) {
    if (_strokeWidth == v) return;
    _strokeWidth = v;
    markNeedsPaint();
  }

  set outside(bool v) {
    if (_outside == v) return;
    _outside = v;
    markNeedsPaint();
  }

  set edges(KitEdges v) {
    if (_edges == v) return;
    _edges = v;
    markNeedsPaint();
  }

  set tail(double v) {
    if (_tail == v) return;
    _tail = v;
    markNeedsPaint();
  }

  set reach(double v) {
    if (_reach == v) return;
    _reach = v;
    markNeedsPaint();
  }

  set convexity(double v) {
    if (_convexity == v) return;
    _convexity = v;
    markNeedsPaint();
  }

  set bevelWidth(double v) {
    if (_bevelWidth == v) return;
    _bevelWidth = v;
    markNeedsPaint();
  }

  set touchOrigin(Alignment v) {
    if (_touchOrigin == v) return;
    _touchOrigin = v;
    markNeedsPaint();
  }

  set touchIntensity(double v) {
    if (_touchIntensity == v) return;
    _touchIntensity = v;
    markNeedsPaint();
  }

  set touchPress(double v) {
    if (_touchPress == v) return;
    _touchPress = v;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    KitSdfProgram.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    KitSdfProgram.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void dispose() {
    _shader?.dispose();
    _shader = null;
    super.dispose();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    if (!size.isEmpty) {
      final program = KitSdfProgram.current;
      if (program != null) {
        final global = getTransformTo(null).storage;
        final scaleX =
            math.sqrt(global[0] * global[0] + global[1] * global[1]) *
            _devicePixelRatio;
        final scaleY =
            math.sqrt(global[4] * global[4] + global[5] * global[5]) *
            _devicePixelRatio;
        if (scaleX > 0 && scaleY > 0) {
          final scale = math.min(scaleX, scaleY);
          final widthPx = size.width * scaleX;
          final heightPx = size.height * scaleY;
          final radiusPx = _radius * scale;
          final rawStrokePx = _strokeWidth * scale;
          // On @1x non-HiDPI displays, a 0.5pt hairline falls below 1 physical
          // pixel and smears into a fuzzy gray band. Snap sub-pixel strokes to
          // 1 physical pixel while preserving their optical luminance weight.
          final bool snap1xHairline = rawStrokePx > 0.0 && rawStrokePx < 1.0;
          final strokePx = snap1xHairline ? 1.0 : rawStrokePx;
          final strokeAlpha = snap1xHairline
              ? (_strokeColor.a * rawStrokePx).clamp(0.0, 1.0)
              : _strokeColor.a;
          final reachPx = _reach * scale;
          final edgeMode = switch (_edges) {
            KitEdges.all => 0.0,
            KitEdges.ends => 1.0,
            KitEdges.topBottom => 2.0,
            KitEdges.specular => 3.0,
          };
          final shader = _shader ??= program.fragmentShader();
          shader
            ..setFloat(0, offset.dx)
            ..setFloat(1, offset.dy)
            ..setFloat(2, scaleX)
            ..setFloat(3, scaleY)
            ..setFloat(4, widthPx)
            ..setFloat(5, heightPx)
            ..setFloat(6, radiusPx)
            ..setFloat(7, _continuous ? 3.0 : 2.0)
            ..setFloat(8, _fill.r)
            ..setFloat(9, _fill.g)
            ..setFloat(10, _fill.b)
            ..setFloat(11, _fill.a)
            ..setFloat(12, _strokeColor.r)
            ..setFloat(13, _strokeColor.g)
            ..setFloat(14, _strokeColor.b)
            ..setFloat(15, strokeAlpha)
            ..setFloat(16, strokePx)
            ..setFloat(17, _outside ? 1.0 : 0.0)
            ..setFloat(18, edgeMode)
            ..setFloat(19, _tail)
            ..setFloat(20, reachPx)
            ..setFloat(21, _outside ? 0.0 : _convexity)
            ..setFloat(22, _outside ? 0.0 : _bevelWidth * scale)
            ..setFloat(23, _touchOrigin.x)
            ..setFloat(24, _touchOrigin.y)
            ..setFloat(25, _outside ? 0.0 : _touchIntensity)
            ..setFloat(26, _outside ? 0.0 : _touchPress);
          _paint.shader = shader;
          final pad = _outside ? _strokeWidth + 2.0 : 1.0;
          canvas.drawRect((offset & size).inflate(pad), _paint);
          if (child != null) {
            context.paintChild(child!, offset);
          }
          return;
        }
      }
      canvas.save();
      if (offset != Offset.zero) {
        canvas.translate(offset.dx, offset.dy);
      }
      fallback(canvas, size);
      canvas.restore();
    }
    if (child != null) {
      context.paintChild(child!, offset);
    }
  }
}
