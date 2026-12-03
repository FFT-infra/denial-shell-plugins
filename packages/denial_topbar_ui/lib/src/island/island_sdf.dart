import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'island_motion.dart';
import 'island_skin.dart';

/// Shared async loader for `packages/denial_topbar_ui/shaders/island_blob.frag`.
class IslandSdfProgram {
  IslandSdfProgram._();

  static const String _asset =
      'packages/denial_topbar_ui/shaders/island_blob.frag';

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

/// Pass selection for [IslandSdfSurface].
enum IslandSdfPass { combined, fillOnly, rimOnly }

/// Analytically anti-aliased Dynamic Island silhouette rendered via
/// `island_blob.frag` in a single quad draw call, with automatic fallback to
/// [IslandBlobPainter] during cold load or headless widget tests.
class IslandSdfSurface extends LeafRenderObjectWidget {
  const IslandSdfSurface({
    required this.body,
    required this.radius,
    required this.drops,
    required this.bubbleRadius,
    required this.shadow,
    required this.skin,
    required this.notch,
    this.sheenCenter = Offset.zero,
    this.sheenRadius = 0,
    this.sheenColor = const Color(0x00000000),
    this.pass = IslandSdfPass.combined,
    super.key,
  });

  final Rect body;
  final double radius;
  final List<IslandDrop> drops;
  final double bubbleRadius;
  final double shadow;
  final IslandSkin skin;
  final bool notch;
  final Offset sheenCenter;
  final double sheenRadius;
  final Color sheenColor;
  final IslandSdfPass pass;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderIslandSdfSurface(
        devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
        body: body,
        radius: radius,
        drops: drops,
        bubbleRadius: bubbleRadius,
        shadow: shadow,
        skin: skin,
        notch: notch,
        sheenCenter: sheenCenter,
        sheenRadius: sheenRadius,
        sheenColor: sheenColor,
        pass: pass,
      );

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderIslandSdfSurface)
      ..devicePixelRatio = MediaQuery.devicePixelRatioOf(context)
      ..body = body
      ..radius = radius
      ..drops = drops
      ..bubbleRadius = bubbleRadius
      ..shadow = shadow
      ..skin = skin
      ..notch = notch
      ..sheenCenter = sheenCenter
      ..sheenRadius = sheenRadius
      ..sheenColor = sheenColor
      ..pass = pass;
  }
}

class _RenderIslandSdfSurface extends RenderBox {
  _RenderIslandSdfSurface({
    required this._devicePixelRatio,
    required this._body,
    required this._radius,
    required this._drops,
    required this._bubbleRadius,
    required this._shadow,
    required this._skin,
    required this._notch,
    required this._sheenCenter,
    required this._sheenRadius,
    required this._sheenColor,
    required this._pass,
  });

  double _devicePixelRatio;
  Rect _body;
  double _radius;
  List<IslandDrop> _drops;
  double _bubbleRadius;
  double _shadow;
  IslandSkin _skin;
  bool _notch;
  Offset _sheenCenter;
  double _sheenRadius;
  Color _sheenColor;
  IslandSdfPass _pass;

  ui.FragmentShader? _shader;
  final Paint _paint = Paint();

  set devicePixelRatio(double v) {
    if (_devicePixelRatio == v) return;
    _devicePixelRatio = v;
    markNeedsPaint();
  }

  set body(Rect v) {
    if (_body == v) return;
    _body = v;
    markNeedsPaint();
  }

  set radius(double v) {
    if (_radius == v) return;
    _radius = v;
    markNeedsPaint();
  }

  set drops(List<IslandDrop> v) {
    if (listEquals(_drops, v)) return;
    _drops = v;
    markNeedsPaint();
  }

  set bubbleRadius(double v) {
    if (_bubbleRadius == v) return;
    _bubbleRadius = v;
    markNeedsPaint();
  }

  set shadow(double v) {
    if (_shadow == v) return;
    _shadow = v;
    markNeedsPaint();
  }

  set skin(IslandSkin v) {
    if (_skin == v) return;
    _skin = v;
    markNeedsPaint();
  }

  set notch(bool v) {
    if (_notch == v) return;
    _notch = v;
    markNeedsPaint();
  }

  set sheenCenter(Offset v) {
    if (_sheenCenter == v) return;
    _sheenCenter = v;
    markNeedsPaint();
  }

  set sheenRadius(double v) {
    if (_sheenRadius == v) return;
    _sheenRadius = v;
    markNeedsPaint();
  }

  set sheenColor(Color v) {
    if (_sheenColor == v) return;
    _sheenColor = v;
    markNeedsPaint();
  }

  set pass(IslandSdfPass v) {
    if (_pass == v) return;
    _pass = v;
    markNeedsPaint();
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    IslandSdfProgram.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    IslandSdfProgram.removeListener(markNeedsPaint);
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
    if (size.isEmpty) return;
    final canvas = context.canvas;
    final program = IslandSdfProgram.current;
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
        // Cast soft blurred drop shadow on fill/combined pass using Impeller's
        // analytic blurred RRect fast path.
        if (_pass != IslandSdfPass.rimOnly) {
          final cast = _shadow.clamp(0.0, 1.0) * _skin.shadow;
          if (cast > 0.01) {
            final shadowRect = _body.shift(offset + const Offset(0, 12));
            canvas.drawRRect(
              RRect.fromRectAndRadius(shadowRect, Radius.circular(_radius)),
              Paint()
                ..color = Color.fromRGBO(0, 0, 0, 0.36 * cast)
                ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 15),
            );
          }
        }
        final drop0 = _drops.isNotEmpty ? _drops[0] : null;
        final drop1 = _drops.length > 1 ? _drops[1] : null;
        final mode = switch (_pass) {
          IslandSdfPass.combined => 0.0,
          IslandSdfPass.fillOnly => 1.0,
          IslandSdfPass.rimOnly => 2.0,
        };
        final shader = _shader ??= program.fragmentShader();
        shader
          ..setFloat(0, offset.dx)
          ..setFloat(1, offset.dy)
          ..setFloat(2, scaleX)
          ..setFloat(3, scaleY)
          ..setFloat(4, _body.left * scaleX)
          ..setFloat(5, _body.top * scaleY)
          ..setFloat(6, _body.width * scaleX)
          ..setFloat(7, _body.height * scaleY)
          ..setFloat(8, _radius * scale)
          ..setFloat(9, _bubbleRadius * scale)
          ..setFloat(10, _notch ? 1.0 : 0.0)
          ..setFloat(11, (drop0?.box.left ?? 0) * scaleX)
          ..setFloat(12, (drop0?.box.top ?? 0) * scaleY)
          ..setFloat(13, (drop0?.box.width ?? 0) * scale)
          ..setFloat(14, drop0?.neck ?? 0)
          ..setFloat(15, (drop1?.box.left ?? 0) * scaleX)
          ..setFloat(16, (drop1?.box.top ?? 0) * scaleY)
          ..setFloat(17, (drop1?.box.width ?? 0) * scale)
          ..setFloat(18, drop1?.neck ?? 0)
          ..setFloat(19, _skin.fill.r)
          ..setFloat(20, _skin.fill.g)
          ..setFloat(21, _skin.fill.b)
          ..setFloat(22, _skin.fill.a)
          ..setFloat(23, _skin.edge.r)
          ..setFloat(24, _skin.edge.g)
          ..setFloat(25, _skin.edge.b)
          ..setFloat(26, _skin.edge.a)
          ..setFloat(27, _skin.edgeWidth * scale)
          ..setFloat(28, (_body.left + _sheenCenter.dx) * scaleX)
          ..setFloat(29, (_body.top + _sheenCenter.dy) * scaleY)
          ..setFloat(30, _sheenRadius * scale)
          ..setFloat(31, _sheenColor.r)
          ..setFloat(32, _sheenColor.g)
          ..setFloat(33, _sheenColor.b)
          ..setFloat(34, _sheenColor.a)
          ..setFloat(35, mode);
        _paint.shader = shader;
        final extraX = _notch ? 16.0 : _skin.edgeWidth + 2.0;
        final extraY = _skin.edgeWidth + 2.0;
        canvas.drawRect(
          Rect.fromLTRB(
            offset.dx - extraX,
            offset.dy - extraY,
            offset.dx + size.width + extraX,
            offset.dy + size.height + extraY,
          ),
          _paint,
        );
        return;
      }
    }

    // Fallback when shader asset is not yet compiled or unavailable in tests.
    if (_pass == IslandSdfPass.rimOnly) return;
    canvas.save();
    if (offset != Offset.zero) {
      canvas.translate(offset.dx, offset.dy);
    }
    IslandBlobPainter(
      body: _body,
      radius: _radius,
      drops: _drops,
      bubbleRadius: _bubbleRadius,
      shadow: _shadow,
      skin: _skin,
      notch: _notch,
    ).paint(canvas, size);
    canvas.restore();
  }
}
