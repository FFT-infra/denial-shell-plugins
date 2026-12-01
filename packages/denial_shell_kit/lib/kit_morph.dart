import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'kit_control_math.dart';

Rect _computeMorphFrame(Rect? from, Rect target, double progress) {
  if (target.isEmpty) return target;
  final start =
      from ??
      Rect.fromCenter(
        center: target.center,
        width: target.width * 0.92,
        height: target.height * 0.92,
      );
  final raw = Rect.lerp(start, target, progress)!;
  return Rect.fromLTWH(
    raw.left,
    math.max(0.0, raw.top),
    math.max(4.0, raw.width),
    math.max(4.0, raw.height),
  );
}

class _MorphShellBoundary extends SingleChildRenderObjectWidget {
  const _MorphShellBoundary({
    required this.progress,
    required this.from,
    required super.child,
  });

  final double progress;
  final Rect? from;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMorphShellBoundary(progress: progress, from: from);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderMorphShellBoundary)
      ..progress = progress
      ..from = from;
  }
}

class _RenderMorphShellBoundary extends RenderShiftedBox {
  _RenderMorphShellBoundary({required this._progress, required this._from})
    : super(null);

  double _progress;
  set progress(double value) {
    if (value == _progress) return;
    _progress = value;
    markNeedsLayout();
  }

  Rect? _from;
  set from(Rect? value) {
    if (value == _from) return;
    _from = value;
    markNeedsLayout();
  }

  Offset _origin = Offset.zero;
  void updateOrigin(Offset origin) {
    _origin = origin;
  }

  @override
  void performLayout() {
    size = constraints.biggest;
    final child = this.child;
    if (child == null) return;
    final target = _origin & size;
    final frame = _computeMorphFrame(_from, target, _progress);
    child.layout(BoxConstraints.tight(frame.size), parentUsesSize: false);
    (child.parentData! as BoxParentData).offset = frame.topLeft - _origin;
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      false;
}

/// A surface whose detail page grows out of one of its own tiles.
///
/// One [progress] drives everything, so nothing can drift apart: 0 is the
/// [home] face, 1 the [detail]. Between them a frame travels from [from], the
/// tile's rectangle in this widget, to the whole surface, its corners going
/// from [fromRadius] to [toRadius]; the home face fades early, the detail
/// fades in late inside the frame, laid out at its final size and only
/// clipped; and the surface's own height runs from one face's to the
/// other's. A progress a little outside 0..1 is allowed, so a spring may
/// overshoot.
class KitMorph extends MultiChildRenderObjectWidget {
  KitMorph({
    required this.progress,
    required this.from,
    required this.fromRadius,
    required this.toRadius,
    required this.plate,
    required this.rim,
    required Widget home,
    Widget? detail,
    Widget? detailShell,
    this.settled,
    this.fadeChildren = true,
    this.anchorDetailToTile = true,
    super.key,
  }) : super(
         children: <Widget>[
           home,
           if (detail != null) ...<Widget>[
             detail,
             if (detailShell != null)
               _MorphShellBoundary(
                 progress: progress,
                 from: from,
                 child: detailShell,
               ),
           ],
         ],
       );

  static double floatingHomeOpacity(double progress) =>
      kitFloatingHomeOpacity(progress);

  static double floatingDetailShellOpacity(double progress) =>
      kitFloatingDetailShellOpacity(progress);

  static double floatingDetailShellBlurScale(double progress) =>
      kitFloatingDetailShellBlurScale(progress);

  static double floatingDetailOpacity(double progress) =>
      kitFloatingDetailOpacity(progress);

  final double progress;

  /// When provided, prevents an overshooting spring from flickering across
  /// `_arrived` before the animation settles.
  final bool? settled;

  /// When false, skips wrapping [home]/[detail] in intermediate `pushOpacity`
  /// layers so individual Liquid Glass children fade smoothly via their own
  /// [KitGlass.fade] without cutting off desktop backdrop blur.
  final bool fadeChildren;

  /// When true in floating mode ([fadeChildren] == false), anchors shorter
  /// detail popovers at their natural compact height near [from] instead of
  /// shrinking the panel frame to the popover's top edge.
  final bool anchorDetailToTile;

  /// Null grows the detail out of the whole home face: a plain cross-fade.
  final Rect? from;
  final double fromRadius;
  final double toRadius;

  /// The travelling frame's fill and edge, the tile's own, so the frame
  /// starts as the tile and dissolves into the surface.
  final Color plate;
  final Color rim;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderKitMorph(
    progress: progress,
    from: from,
    fromRadius: fromRadius,
    toRadius: toRadius,
    plate: plate,
    rim: rim,
    isSettled: settled,
    fadeChildren: fadeChildren,
    anchorDetailToTile: anchorDetailToTile,
  );

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderKitMorph)
      ..progress = progress
      ..from = from
      ..fromRadius = fromRadius
      ..toRadius = toRadius
      ..plate = plate
      ..rim = rim
      ..settled = settled
      ..fadeChildren = fadeChildren
      ..anchorDetailToTile = anchorDetailToTile;
  }
}

class _MorphParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderKitMorph extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _MorphParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _MorphParentData> {
  _RenderKitMorph({
    required this._progress,
    required this._from,
    required this._fromRadius,
    required this._toRadius,
    required this._plate,
    required this._rim,
    bool? isSettled,
    this._fadeChildren = true,
    this._anchorDetailToTile = true,
  }) : _settled = isSettled;

  bool? _settled;
  set settled(bool? value) {
    if (value == _settled) return;
    _settled = value;
    if (_fadeChildren || _detailShell == null) {
      markNeedsPaint();
    }
  }

  bool _fadeChildren;
  set fadeChildren(bool value) {
    if (value == _fadeChildren) return;
    _fadeChildren = value;
    markNeedsLayout();
  }

  bool _anchorDetailToTile;
  set anchorDetailToTile(bool value) {
    if (value == _anchorDetailToTile) return;
    _anchorDetailToTile = value;
    markNeedsLayout();
  }

  final LayerHandle<ClipRRectLayer> _detailClipLayer =
      LayerHandle<ClipRRectLayer>();
  final LayerHandle<TransformLayer> _homeScaleLayer =
      LayerHandle<TransformLayer>();
  final LayerHandle<TransformLayer> _detailScaleLayer =
      LayerHandle<TransformLayer>();

  @override
  void dispose() {
    _detailClipLayer.layer = null;
    _homeScaleLayer.layer = null;
    _detailScaleLayer.layer = null;
    super.dispose();
  }

  bool _fixedHeight = false;
  double _detailFullHeight = 0.0;
  double _lastFullWidth = -1.0;

  double _progress;
  set progress(double value) {
    if (value == _progress) return;
    _progress = value;
    final dynamicWidth =
        !_fadeChildren &&
        _anchorDetailToTile &&
        _from != null &&
        (_from!.width - _targetRect.width).abs() > 1.0;
    if (_fixedHeight && !_fadeChildren && !dynamicWidth) {
      markNeedsPaint();
    } else {
      markNeedsLayout();
    }
  }

  Rect? _from;
  set from(Rect? value) {
    if (value == _from) return;
    _from = value;
    markNeedsLayout();
  }

  double _fromRadius;
  set fromRadius(double value) {
    if (value == _fromRadius) return;
    _fromRadius = value;
    markNeedsPaint();
  }

  double _toRadius;
  set toRadius(double value) {
    if (value == _toRadius) return;
    _toRadius = value;
    markNeedsPaint();
  }

  Color _plate;
  set plate(Color value) {
    if (value == _plate) return;
    _plate = value;
    markNeedsPaint();
  }

  Color _rim;
  set rim(Color value) {
    if (value == _rim) return;
    _rim = value;
    markNeedsPaint();
  }

  RenderBox get _home => firstChild!;
  RenderBox? get _detail => childAfter(firstChild!);
  RenderBox? get _detailShell {
    final detail = _detail;
    return detail == null ? null : childAfter(detail);
  }

  /// The travelling frame and settled detail rect, in this box's coordinates.
  Rect _frame = Rect.zero;
  Rect _targetRect = Rect.zero;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _MorphParentData) {
      child.parentData = _MorphParentData();
    }
  }

  // The faces are painted through opacity and clip layers of this box's own.
  @override
  bool get alwaysNeedsCompositing => childCount > 1;

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final inner = BoxConstraints(
      minWidth: width,
      maxWidth: width,
      maxHeight: constraints.maxHeight,
    );
    final home = _home..layout(inner, parentUsesSize: true);
    final detail = _detail;
    (home.parentData! as _MorphParentData).offset = Offset.zero;
    if (detail == null) {
      _fixedHeight = false;
      _detailFullHeight = 0.0;
      _lastFullWidth = -1.0;
      _frame = Offset.zero & home.size;
      _targetRect = _frame;
      size = constraints.constrain(home.size);
      return;
    }
    final t = _progress;
    final floatingFixed = !_fadeChildren && _anchorDetailToTile;
    _fixedHeight = floatingFixed;
    if (floatingFixed) {
      // Always lay out `detail` at full width once the moving box reaches
      // target width (or on start/settle) so late scan updates apply right away
      // instead of waiting for spring rest; during the narrow mid-morph phase
      // adapt width to the moving frame so controls track box edges 1:1.
      final approxFrame = _detailFullHeight > 0 && _lastFullWidth == width
          ? _computeMorphFrame(
              _from,
              Offset.zero & Size(width, _detailFullHeight),
              t,
            )
          : null;
      final narrowMidMorph =
          approxFrame != null &&
          t > 0.001 &&
          t < 0.999 &&
          (approxFrame.width - width).abs() > 1.0;
      if (!narrowMidMorph || _detailFullHeight <= 0 || _lastFullWidth != width) {
        detail.layout(inner, parentUsesSize: true);
        _detailFullHeight = detail.size.height;
        _lastFullWidth = width;
      }
      _targetRect = Offset.zero & Size(width, _detailFullHeight);
      final height = math.max(home.size.height, _detailFullHeight);
      size = constraints.constrain(Size(width, height < 0 ? 0 : height));
      _frame = Rect.lerp(
        _from ?? Offset.zero & home.size,
        _targetRect,
        t,
      )!;
      if (narrowMidMorph) {
        final liveFrame = _computeMorphFrame(_from, _targetRect, t);
        final liveWidth = math.max(160.0, liveFrame.width);
        detail.layout(
          BoxConstraints(
            minWidth: liveWidth,
            maxWidth: liveWidth,
            maxHeight: constraints.maxHeight,
          ),
          parentUsesSize: true,
        );
      }
    } else {
      detail.layout(inner, parentUsesSize: true);
      // Match macOS Control Centre detail sheets (Wi-Fi, Bluetooth, Display,
      // Sound): every detail card morphs out of its tapped tile up to y = 0.
      _targetRect = Offset.zero & detail.size;
      final height = lerpDouble(home.size.height, detail.size.height, t)!;
      size = constraints.constrain(Size(width, height < 0 ? 0 : height));
      _frame = Rect.lerp(
        _from ?? Offset.zero & home.size,
        _targetRect,
        t,
      )!;
    }
    (detail.parentData! as _MorphParentData).offset = !_fadeChildren
        ? _targetRect.topLeft
        : _frame.topLeft;
    final shell = _detailShell;
    if (shell != null) {
      (shell.parentData! as _MorphParentData).offset = _targetRect.topLeft;
      if (shell is _RenderMorphShellBoundary) {
        shell.updateOrigin(_targetRect.topLeft);
      }
      shell.layout(BoxConstraints.tight(_targetRect.size), parentUsesSize: false);
    }
  }

  bool get _arrived =>
      (_settled ?? true) && (_progress - 1).abs() < 0.0005;

  void _paintFloatingHome(
    PaintingContext context,
    Offset offset,
    RenderBox home,
    double t,
    double tc,
  ) {
    if (KitMorph.floatingHomeOpacity(t) <= 0.002) {
      _homeScaleLayer.layer = null;
      return;
    }
    final homeScale = lerpDouble(1.0, 0.965, tc)!;
    if ((1.0 - homeScale).abs() < 0.0005) {
      _homeScaleLayer.layer = null;
      context.paintChild(home, offset);
      return;
    }
    final pivot = Offset(home.size.width * 0.5, home.size.height * 0.5);
    _homeScaleLayer.layer = context.pushTransform(
      needsCompositing,
      offset + pivot,
      Matrix4.diagonal3Values(homeScale, homeScale, 1.0),
      (context, pivotOffset) => context.paintChild(home, pivotOffset - pivot),
      oldLayer: _homeScaleLayer.layer,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final home = _home;
    final detail = _detail;
    if (detail == null) {
      _detailClipLayer.layer = null;
      _homeScaleLayer.layer = null;
      _detailScaleLayer.layer = null;
      context.paintChild(home, offset);
      return;
    }
    final shell = _detailShell;
    if (!_fadeChildren && shell != null) {
      // Single continuous paint path from t = 0 through settled t = 1.0 with
      // retained clip/transform layers so Stagecraft never drops `detail` on an
      // `_arrived` branch swap or fresh ClipRRectLayer allocation.
      final t = _progress;
      final tc = Curves.easeOutCubic.transform(t.clamp(0.0, 1.0));
      _paintFloatingHome(context, offset, home, t, tc);
      if (KitMorph.floatingDetailShellOpacity(t) > 0.002) {
        context.paintChild(
          shell,
          offset + (shell.parentData! as _MorphParentData).offset,
        );
      }
      final arriving = KitMorph.floatingDetailOpacity(t);
      if (arriving <= 0.002) {
        _detailClipLayer.layer = null;
        _detailScaleLayer.layer = null;
        return;
      }
      final frame = _computeMorphFrame(_from, _targetRect, t);
      final maxR = math.min(frame.width, frame.height) * 0.5;
      final radius = math.min(
        lerpDouble(_fromRadius, _toRadius, t.clamp(0.0, 1.0))!,
        maxR,
      );
      final clipRRect = RRect.fromRectAndRadius(
        frame,
        Radius.circular(radius),
      );
      final contentScale = detail.size.width > frame.width + 0.5
          ? (frame.width / detail.size.width).clamp(0.5, 1.0)
          : 1.0;
      _detailClipLayer.layer = context.pushClipRRect(
        needsCompositing,
        offset,
        frame,
        clipRRect,
        (context, offset) {
          final at = offset + frame.topLeft;
          if ((1.0 - contentScale).abs() < 0.0005) {
            _detailScaleLayer.layer = null;
            context.paintChild(detail, at);
          } else {
            _detailScaleLayer.layer = context.pushTransform(
              needsCompositing,
              at,
              Matrix4.diagonal3Values(contentScale, contentScale, 1.0),
              (context, origin) => context.paintChild(detail, origin),
              oldLayer: _detailScaleLayer.layer,
            );
          }
        },
        oldLayer: _detailClipLayer.layer,
      );
      return;
    }
    _detailScaleLayer.layer = null;
    if (_arrived) {
      _homeScaleLayer.layer = null;
      if (shell != null) {
        context.paintChild(
          shell,
          offset + (shell.parentData! as _MorphParentData).offset,
        );
        final maxR = math.min(_targetRect.width, _targetRect.height) * 0.5;
        final radius = math.min(_toRadius, maxR);
        final clipRRect = RRect.fromRectAndRadius(
          _targetRect,
          Radius.circular(radius),
        );
        _detailClipLayer.layer = context.pushClipRRect(
          needsCompositing,
          offset,
          _targetRect,
          clipRRect,
          (context, offset) => context.paintChild(
            detail,
            offset + (detail.parentData! as _MorphParentData).offset,
          ),
          oldLayer: _detailClipLayer.layer,
        );
        return;
      }
      _detailClipLayer.layer = null;
      final at = offset + (detail.parentData! as _MorphParentData).offset;
      context.paintChild(detail, at);
      return;
    }
    final t = _progress;
    if (!_fadeChildren) {
      _detailClipLayer.layer = null;
      final tc = Curves.easeOutCubic.transform(t.clamp(0.0, 1.0));
      _paintFloatingHome(context, offset, home, t, tc);
      final arriving = KitMorph.floatingDetailOpacity(t);
      if (arriving <= 0.002) return;
      final maxUp = math.min(4.0, _targetRect.top);
      context.paintChild(
        detail,
        offset + _targetRect.topLeft + Offset(0, -maxUp * (1.0 - tc)),
      );
      return;
    }
    _detailClipLayer.layer = null;
    _homeScaleLayer.layer = null;
    context.pushClipRect(needsCompositing, offset, Offset.zero & size, (
      context,
      offset,
    ) {
      final leaving = 1 - kitPhase(t, 0, 0.35);
      if (leaving >= 1) {
        context.paintChild(home, offset);
      } else if (leaving > 0) {
        context.pushOpacity(
          offset,
          (leaving * 255).round(),
          (context, offset) => context.paintChild(home, offset),
        );
      }
      final frame = _frame.shift(offset);
      final radius = lerpDouble(_fromRadius, _toRadius, t.clamp(0.0, 1.0))!;
      final shape = RRect.fromRectAndRadius(frame, Radius.circular(radius));
      // The frame takes over from the tile as the tile fades, then dissolves
      // into the surface it has grown to fill.
      final body = kitPhase(t, 0, 0.3) * (1 - kitPhase(t, 0.6, 1));
      if (body > 0) {
        context.canvas
          ..drawRRect(
            shape,
            Paint()..color = _plate.withValues(alpha: _plate.a * body),
          )
          ..drawRRect(
            shape.deflate(0.5),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1
              ..color = _rim.withValues(alpha: _rim.a * body),
          );
      }
      final arriving = kitPhase(t, 0.3, 0.8);
      if (arriving <= 0) return;
      context.pushClipRRect(
        needsCompositing,
        offset,
        _frame,
        shape.shift(-offset),
        (context, offset) {
          final at = offset + _frame.topLeft;
          if (arriving >= 1) {
            context.paintChild(detail, at);
          } else {
            context.pushOpacity(
              at,
              (arriving * 255).round(),
              (context, at) => context.paintChild(detail, at),
            );
          }
        },
      );
    });
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final detail = _detail;
    // Whichever face is the more visible one takes the pointer.
    if (detail != null && _progress >= 0.5) {
      final hitRect = !_fadeChildren ? _targetRect : _frame;
      if (!hitRect.contains(position)) return false;
      return result.addWithPaintOffset(
        offset: hitRect.topLeft,
        position: position,
        hitTest: (result, position) =>
            detail.hitTest(result, position: position),
      );
    }
    return _home.hitTest(result, position: position);
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    final detail = _detail;
    visitor(detail != null && _progress >= 0.5 ? detail : _home);
  }
}

/// Horizontal slide-and-fade pager between [home] and [detail] matching
/// Cutefish's `ControlCenterPager` (`±90px` horizontal glide + cross-fade),
/// selectable alongside [KitMorph] so both transition styles remain available.
class KitSlidePager extends StatelessWidget {
  const KitSlidePager({
    required this.progress,
    required this.home,
    this.detail,
    this.slideDistance = 90.0,
    super.key,
  });

  final double progress;
  final Widget home;
  final Widget? detail;
  final double slideDistance;

  @override
  Widget build(BuildContext context) {
    final t = progress.clamp(0.0, 1.0);
    final detailWidget = detail;
    if (detailWidget == null || t <= 0.0005) return home;
    if (t >= 0.9995) return detailWidget;
    return ClipRect(
      child: Stack(
        alignment: Alignment.topCenter,
        children: <Widget>[
          IgnorePointer(
            ignoring: t >= 0.5,
            child: Opacity(
              opacity: (1.0 - t).clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(-slideDistance * t, 0),
                child: home,
              ),
            ),
          ),
          IgnorePointer(
            ignoring: t < 0.5,
            child: Opacity(
              opacity: t,
              child: Transform.translate(
                offset: Offset(slideDistance * (1.0 - t), 0),
                child: detailWidget,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
