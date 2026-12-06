import 'dart:math' as math;

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/input.dart' show ShellInputRegion;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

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
  if (raw is! Map) return null;
  double? d(Object? v) => v is num && v.isFinite ? v.toDouble() : null;
  return (
    xNorm: d(raw['xNorm']),
    yNorm: d(raw['yNorm']),
    width: d(raw['width']),
    height: d(raw['height']),
  );
}

/// Persists normalized drag/resize coordinates for a `desktopLayer` surface.
void saveDesktopSurfaceGeo(
  String outputName,
  String surfaceId, {
  required double xNorm,
  required double yNorm,
  required double width,
  required double height,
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
  nextOut[surfaceId] = <String, Object?>{
    'xNorm': xNorm.clamp(0.0, 1.0),
    'yNorm': yNorm.clamp(0.0, 1.0),
    'width': width.clamp(120.0, 4096.0),
    'height': height.clamp(64.0, 4096.0),
  };
  nextRoot[outputName] = nextOut;
  kitStore.put(_kDesktopGeoStoreKey, nextRoot);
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
}

/// Wraps a `desktopLayer` surface during `kitDesktopEditMode` with drag-to-move
/// (16px grid snap), corner resize, live coordinate badge, and reset button.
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
  });

  final String surfaceId;
  final String outputName;
  final Rect baseRect;
  final Rect initialRect;
  final double pivotX;
  final double pivotY;
  final VoidCallback onChanged;
  final Widget child;

  @override
  State<ShellDesktopEditWrapper> createState() =>
      _ShellDesktopEditWrapperState();
}

class _ShellDesktopEditWrapperState extends State<ShellDesktopEditWrapper> {
  static const double _grid = 16.0;
  late double _left = widget.initialRect.left;
  late double _top = widget.initialRect.top;
  late double _width = widget.initialRect.width;
  late double _height = widget.initialRect.height;

  @override
  void didUpdateWidget(ShellDesktopEditWrapper old) {
    super.didUpdateWidget(old);
    if (old.initialRect != widget.initialRect ||
        old.surfaceId != widget.surfaceId) {
      _left = widget.initialRect.left;
      _top = widget.initialRect.top;
      _width = widget.initialRect.width;
      _height = widget.initialRect.height;
    }
  }

  double _snap(double raw) => (raw / _grid).round() * _grid;

  void _commit() {
    final maxW = math.max(120.0, widget.baseRect.width);
    final maxH = math.max(64.0, widget.baseRect.height);
    final w = _width.clamp(120.0, maxW).toDouble();
    final h = _height.clamp(64.0, maxH).toDouble();
    final l = _snap(_left).clamp(
      widget.baseRect.left,
      math.max(widget.baseRect.left, widget.baseRect.right - w),
    );
    final t = _snap(_top).clamp(
      widget.baseRect.top,
      math.max(widget.baseRect.top, widget.baseRect.bottom - h),
    );
    final baseW = math.max(1.0, widget.baseRect.width);
    final baseH = math.max(1.0, widget.baseRect.height);
    final xNorm =
        ((l + w * widget.pivotX - widget.baseRect.left) / baseW).clamp(0.0, 1.0);
    final yNorm =
        ((t + h * widget.pivotY - widget.baseRect.top) / baseH).clamp(0.0, 1.0);
    saveDesktopSurfaceGeo(
      widget.outputName,
      widget.surfaceId,
      xNorm: xNorm,
      yNorm: yNorm,
      width: w,
      height: h,
    );
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    return Positioned(
      left: _left,
      top: _top,
      width: _width,
      height: _height,
      child: ShellInputRegion(
        debugLabel: 'denial_shell.desktop.edit.${widget.surfaceId}',
        child: GestureDetector(
        onPanUpdate: (d) {
          setState(() {
            _left = (_left + d.delta.dx).clamp(
              widget.baseRect.left,
              math.max(widget.baseRect.left, widget.baseRect.right - _width),
            );
            _top = (_top + d.delta.dy).clamp(
              widget.baseRect.top,
              math.max(widget.baseRect.top, widget.baseRect.bottom - _height),
            );
          });
        },
        onPanEnd: (_) => _commit(),
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(style.corner(14)),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.85),
                    width: 1.6,
                  ),
                ),
                child: widget.child,
              ),
            ),
            Positioned(
              left: 6,
              top: -24,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: theme.colors.panelBackground.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.6),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      '${_snap(_left).round()}, ${_snap(_top).round()} | ${_width.round()} x ${_height.round()}',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: theme.colors.textPrimary,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Pressable(
                      onTap: () {
                        clearDesktopSurfaceGeo(
                          widget.outputName,
                          widget.surfaceId,
                        );
                        widget.onChanged();
                      },
                      child: Icon(
                        KitIcons.xmark,
                        size: 10,
                        color: theme.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              right: -4,
              bottom: -4,
              child: GestureDetector(
                onPanUpdate: (d) {
                  setState(() {
                    _width = (_width + d.delta.dx).clamp(
                      120.0,
                      math.max(120.0, widget.baseRect.right - _left),
                    );
                    _height = (_height + d.delta.dy).clamp(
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
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
