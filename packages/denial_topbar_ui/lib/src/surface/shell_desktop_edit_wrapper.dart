import 'dart:math' as math;

import 'package:denial_design/kit_desktop_widgets.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/input.dart' show ShellInputRegion;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

import 'shell_desktop_widgets_store.dart' show notifyDesktopSurfaceGeoChanged;

typedef DesktopSurfaceGeo = ({
  double? xNorm,
  double? yNorm,
  double? width,
  double? height,
});

const String _kDesktopGeoStoreKey = 'desktopSurfaceGeo';

/// Reads persisted normalized placement/size override for a `desktopLayer`
/// surface on [outputName].
DesktopSurfaceGeo? readDesktopSurfaceGeo(String outputName, String surfaceId) {
  final root = kitStore.read()[_kDesktopGeoStoreKey];
  if (root is! Map) return null;
  final outBucket = root[outputName] ?? root['*'];
  if (outBucket is! Map) return null;
  final raw = outBucket[surfaceId];
  final parsed = KitDesktopSurfaceGeo.fromJson(raw);
  if (parsed == null) return null;
  return (
    xNorm: parsed.xNorm,
    yNorm: parsed.yNorm,
    width: parsed.width,
    height: parsed.height,
  );
}

/// Persists normalized drag/resize coordinates for a `desktopLayer` surface.
///
/// When [height] is null, the `'height'` key is omitted so auto-height desktop
/// widgets continue sizing intrinsically rather than being truncated.
void saveDesktopSurfaceGeo(
  String outputName,
  String surfaceId, {
  required double xNorm,
  required double yNorm,
  required double width,
  double? height,
}) {
  final curRoot = kitStore.read()[_kDesktopGeoStoreKey];
  final nextRoot = <String, Object?>{
    if (curRoot is Map)
      for (final e in curRoot.entries) e.key.toString(): e.value,
  };
  final curOut = nextRoot[outputName];
  final nextOut = <String, Object?>{
    if (curOut is Map)
      for (final e in curOut.entries) e.key.toString(): e.value,
  };
  nextOut[surfaceId] = KitDesktopSurfaceGeo(
    xNorm: xNorm,
    yNorm: yNorm,
    width: width,
    height: height,
  ).toJson();
  nextRoot[outputName] = nextOut;
  kitStore.put(_kDesktopGeoStoreKey, nextRoot);
  notifyDesktopSurfaceGeoChanged();
}

/// Clears any persisted drag/resize geometry override for [surfaceId].
void clearDesktopSurfaceGeo(String outputName, String surfaceId) {
  final curRoot = kitStore.read()[_kDesktopGeoStoreKey];
  if (curRoot is! Map) return;
  final curOut = curRoot[outputName];
  if (curOut is! Map || !curOut.containsKey(surfaceId)) return;
  final nextOut = <String, Object?>{
    for (final e in curOut.entries) e.key.toString(): e.value,
  }..remove(surfaceId);
  final nextRoot = <String, Object?>{
    for (final e in curRoot.entries) e.key.toString(): e.value,
    outputName: nextOut,
  };
  kitStore.put(_kDesktopGeoStoreKey, nextRoot);
  notifyDesktopSurfaceGeoChanged();
}

/// Wraps a `desktopLayer` surface during `kitDesktopEditMode` with drag-to-move
/// (16px grid snap), corner resize, live coordinate badge, reset button, and
/// optional remove action for user-added desktop widgets.
///
/// Preserves `height: null` when dragging auto-height widgets; only switches to
/// an explicit numeric height when the user actively drags the resize handle,
/// initializing from the widget's real measured [RenderBox.size].
class ShellDesktopEditWrapper extends StatefulWidget {
  const ShellDesktopEditWrapper({
    super.key,
    required this.surfaceId,
    required this.outputName,
    required this.baseRect,
    required this.initialRect,
    required this.pivotX,
    required this.pivotY,
    required this.onChanged,
    required this.child,
    this.autoHeight = false,
    this.onRemove,
  });

  final String surfaceId;
  final String outputName;
  final Rect baseRect;
  final Rect initialRect;
  final double pivotX;
  final double pivotY;
  final bool autoHeight;
  final VoidCallback onChanged;
  final VoidCallback? onRemove;
  final Widget child;

  @override
  State<ShellDesktopEditWrapper> createState() =>
      _ShellDesktopEditWrapperState();
}

class _ShellDesktopEditWrapperState extends State<ShellDesktopEditWrapper> {
  static const double _grid = 16.0;
  static const double _badgeBarHeight = 26.0;
  static const double _handlePad = 4.0;
  final GlobalKey _contentKey = GlobalKey();
  late double _left = widget.initialRect.left;
  late double _top = widget.initialRect.top;
  late double _width = widget.initialRect.width;
  late double? _height = widget.autoHeight ? null : widget.initialRect.height;
  bool _resizedByUser = false;

  @override
  void didUpdateWidget(ShellDesktopEditWrapper old) {
    super.didUpdateWidget(old);
    if (old.initialRect != widget.initialRect ||
        old.surfaceId != widget.surfaceId ||
        old.autoHeight != widget.autoHeight) {
      _left = widget.initialRect.left;
      _top = widget.initialRect.top;
      _width = widget.initialRect.width;
      _height = widget.autoHeight ? null : widget.initialRect.height;
      _resizedByUser = false;
    }
  }

  double _snap(double raw) => (raw / _grid).round() * _grid;

  double? _measuredContentHeight() {
    final render = _contentKey.currentContext?.findRenderObject();
    if (render is RenderBox && render.hasSize && render.size.height > 0) {
      return render.size.height;
    }
    return null;
  }

  double _clampingHeight() =>
      _height ?? _measuredContentHeight() ?? widget.initialRect.height;

  void _commit() {
    final maxW = math.max(120.0, widget.baseRect.width);
    final maxH = math.max(64.0, widget.baseRect.height);
    final w = _width.clamp(120.0, maxW).toDouble();
    final measured = _measuredContentHeight();
    final committedHeight = resolveCommittedDesktopWidgetHeight(
      currentExplicitHeight: _height,
      resizedByUser: _resizedByUser,
      measuredHeight: measured,
      maxHeight: maxH,
    );
    final layoutH = (committedHeight ?? measured ?? widget.initialRect.height)
        .clamp(64.0, maxH)
        .toDouble();
    final l = _snap(_left).clamp(
      widget.baseRect.left,
      math.max(widget.baseRect.left, widget.baseRect.right - w),
    );
    final t = _snap(_top).clamp(
      widget.baseRect.top,
      math.max(widget.baseRect.top, widget.baseRect.bottom - layoutH),
    );
    final baseW = math.max(1.0, widget.baseRect.width);
    final baseH = math.max(1.0, widget.baseRect.height);
    final xNorm =
        ((l + w * widget.pivotX - widget.baseRect.left) / baseW).clamp(0.0, 1.0);
    final yNorm =
        ((t + layoutH * widget.pivotY - widget.baseRect.top) / baseH)
            .clamp(0.0, 1.0);
    saveDesktopSurfaceGeo(
      widget.outputName,
      widget.surfaceId,
      xNorm: xNorm,
      yNorm: yNorm,
      width: w,
      height: committedHeight,
    );
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final heightBadge = _height != null ? '${_height!.round()}' : 'auto';
    final framedContent = Container(
      key: _contentKey,
      width: _width,
      height: _height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(style.corner(14)),
        border: Border.all(
          color: accent.withValues(alpha: 0.85),
          width: 1.6,
        ),
      ),
      child: widget.child,
    );

    final badgeChip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: theme.colors.panelBackground.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: accent.withValues(alpha: 0.6), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            '${_snap(_left).round()}, ${_snap(_top).round()} | ${_width.round()} x $heightBadge',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: theme.colors.textPrimary,
              decoration: TextDecoration.none,
            ),
          ),
          const SizedBox(width: 4),
          Pressable(
            onTap: () {
              clearDesktopSurfaceGeo(widget.outputName, widget.surfaceId);
              setState(() {
                _height = widget.autoHeight ? null : widget.initialRect.height;
                _resizedByUser = false;
              });
              widget.onChanged();
            },
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Icon(
                KitIcons.arrowClockwise,
                size: 10.5,
                color: theme.colors.textSecondary,
              ),
            ),
          ),
          if (widget.onRemove != null) ...<Widget>[
            const SizedBox(width: 2),
            Pressable(
              onTap: widget.onRemove,
              child: const Padding(
                padding: EdgeInsets.all(2),
                child: Icon(
                  KitIcons.xmark,
                  size: 10.5,
                  color: Color(0xffff453a),
                ),
              ),
            ),
          ],
        ],
      ),
    );

    final resizeHandle = GestureDetector(
      onPanStart: (_) {
        final measured = _measuredContentHeight();
        setState(() {
          _resizedByUser = true;
          _height ??= (measured ?? widget.initialRect.height)
              .clamp(64.0, math.max(64.0, widget.baseRect.bottom - _top))
              .toDouble();
        });
      },
      onPanUpdate: (d) {
        setState(() {
          _resizedByUser = true;
          final curH =
              _height ?? _measuredContentHeight() ?? widget.initialRect.height;
          _width = (_width + d.delta.dx).clamp(
            120.0,
            math.max(120.0, widget.baseRect.right - _left),
          );
          _height = (curH + d.delta.dy).clamp(
            64.0,
            math.max(64.0, widget.baseRect.bottom - _top),
          );
        });
      },
      onPanEnd: (_) => _commit(),
      child: Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(
          color: accent,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: theme.colors.panelBackground,
            width: 1.5,
          ),
        ),
      ),
    );

    final badgeAbove = _top >= _badgeBarHeight;
    final outerTop = badgeAbove ? _top - _badgeBarHeight : _top;
    final outerHeight = _height != null
        ? _height! + (badgeAbove ? _badgeBarHeight : 0.0) + _handlePad
        : null;

    final Widget contentArea = Stack(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(
            right: _handlePad,
            bottom: _handlePad,
          ),
          child: framedContent,
        ),
        if (!badgeAbove) Positioned(left: 6, top: 6, child: badgeChip),
        Positioned(right: 0, bottom: 0, child: resizeHandle),
      ],
    );

    return Positioned(
      left: _left,
      top: outerTop,
      width: _width + _handlePad,
      height: outerHeight,
      child: ShellInputRegion(
        debugLabel: 'denial_shell.desktop.edit.${widget.surfaceId}',
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onPanUpdate: (d) {
            final clampH = _clampingHeight();
            setState(() {
              _left = (_left + d.delta.dx).clamp(
                widget.baseRect.left,
                math.max(widget.baseRect.left, widget.baseRect.right - _width),
              );
              _top = (_top + d.delta.dy).clamp(
                widget.baseRect.top,
                math.max(widget.baseRect.top, widget.baseRect.bottom - clampH),
              );
            });
          },
          onPanEnd: (_) => _commit(),
          child: badgeAbove
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SizedBox(
                      height: _badgeBarHeight,
                      width: _width,
                      child: Align(
                        alignment: Alignment.bottomLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 4, bottom: 3),
                          child: badgeChip,
                        ),
                      ),
                    ),
                    if (_height != null)
                      Expanded(child: contentArea)
                    else
                      contentArea,
                  ],
                )
              : contentArea,
        ),
      ),
    );
  }
}
