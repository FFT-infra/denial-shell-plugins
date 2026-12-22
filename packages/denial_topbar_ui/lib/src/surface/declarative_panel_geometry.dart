import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/widgets.dart';

import 'declarative_panel_geometry_model.dart';

export 'declarative_panel_geometry_model.dart';

/// Static work-area metrics supplied by [DeclarativePanelHost] to
/// [DeclarativePanelGeometryController] so drag and resize clamping stays
/// exact without triggering parent rebuilds.
class DeclarativePanelStageMetrics {
  const DeclarativePanelStageMetrics({
    required this.sceneWidth,
    required this.sceneHeight,
    required this.leftPad,
    required this.rightPad,
    required this.minTop,
    required this.defaultTop,
    required this.bottomPad,
  });

  static const DeclarativePanelStageMetrics empty =
      DeclarativePanelStageMetrics(
        sceneWidth: 1280,
        sceneHeight: 800,
        leftPad: 16,
        rightPad: 16,
        minTop: 40,
        defaultTop: 160,
        bottomPad: 16,
      );

  final double sceneWidth;
  final double sceneHeight;
  final double leftPad;
  final double rightPad;
  final double minTop;
  final double defaultTop;
  final double bottomPad;

  double get availWidth => math.max(240.0, sceneWidth - leftPad - rightPad);
  double get stageCenterX => leftPad + availWidth * 0.5;
}

/// Inherited geometry handle supplied by [DeclarativePanelHost] to floating
/// surfaces whose `surface.config` opts into `draggable` or `resizable`.
///
/// The controller itself exposes split [DeclarativePanelGeometryController.positionListenable]
/// (updated on drag and horizontal resize) and
/// [DeclarativePanelGeometryController.layoutListenable] (updated on resize,
/// split ratio, or reset) so dragging Spotlight around the screen causes
/// **zero** widget rebuilds of the panel content.
class DeclarativePanelGeometryScope extends InheritedWidget {
  const DeclarativePanelGeometryScope({
    required this.controller,
    required this.config,
    required super.child,
    super.key,
  });

  final DeclarativePanelGeometryController controller;
  final DeclarativePanelGeometryConfig config;

  bool get draggable => config.draggable;
  bool get resizable => config.resizable;
  DeclarativePanelGeometry get geometry => controller.current;
  ResolvedDeclarativePanelBounds get bounds => controller.resolveBounds();
  double? get userWidth => controller.current.width;
  double? get userBodyHeight => controller.current.height;
  double? get splitRatio => controller.current.splitRatio;
  bool get isResizing => controller.isResizing;
  double get availWidth => controller.metrics.availWidth;
  double get availHeight => bounds.availHeight;

  static DeclarativePanelGeometryScope? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<DeclarativePanelGeometryScope>();

  @override
  bool updateShouldNotify(DeclarativePanelGeometryScope oldWidget) =>
      oldWidget.controller != controller ||
      oldWidget.config.draggable != config.draggable ||
      oldWidget.config.resizable != config.resizable ||
      oldWidget.config.minWidth != config.minWidth ||
      oldWidget.config.maxWidth != config.maxWidth ||
      oldWidget.config.minHeight != config.minHeight ||
      oldWidget.config.maxHeight != config.maxHeight;
}

/// Manages zero-rebuild 120fps drag and 1:1 anchored resize geometry for one
/// mounted [DeclarativePanelHost].
class DeclarativePanelGeometryController {
  DeclarativePanelGeometryController({
    required this.surfaceId,
    required this.outputName,
  });

  final String surfaceId;
  final String outputName;

  final ValueNotifier<int> _positionTick = ValueNotifier<int>(0);
  final ValueNotifier<int> _layoutTick = ValueNotifier<int>(0);

  DeclarativePanelGeometry _live = DeclarativePanelGeometry.initial;
  DeclarativePanelGeometryConfig _config = DeclarativePanelGeometryConfig.none;
  DeclarativePanelStageMetrics _metrics = DeclarativePanelStageMetrics.empty;

  bool _attached = false;
  bool _dragging = false;
  bool _resizing = false;
  double _liveCardWidth = 640.0;
  double _liveCardTotalHeight = 56.0;

  /// Fires whenever the panel's outer screen translation (`dx`, `topY`) changes.
  ValueNotifier<int> get positionListenable => _positionTick;

  /// Fires whenever width, body height, resize mode, split ratio, or reset
  /// changes (never fires during pure drag-to-move).
  ValueNotifier<int> get layoutListenable => _layoutTick;

  DeclarativePanelGeometry get current => _live;
  DeclarativePanelGeometryConfig get config => _config;
  DeclarativePanelStageMetrics get metrics => _metrics;
  bool get isDragging => _dragging;
  bool get isResizing => _resizing;
  bool get isInteracting => _dragging || _resizing;

  void attach() {
    if (_attached) return;
    _attached = true;
    _live = declarativePanelGeometryStore.read(surfaceId, outputName);
    declarativePanelGeometryStore.addListener(_onStoreChanged);
  }

  void dispose() {
    if (_attached) {
      _attached = false;
      declarativePanelGeometryStore.removeListener(_onStoreChanged);
    }
    _positionTick.dispose();
    _layoutTick.dispose();
  }

  void _onStoreChanged() {
    if (_dragging || _resizing) return;
    final stored = declarativePanelGeometryStore.read(surfaceId, outputName);
    if (stored != _live) {
      _live = stored;
      _positionTick.value++;
      _layoutTick.value++;
    }
  }

  void syncStage({
    required DeclarativePanelGeometryConfig config,
    required DeclarativePanelStageMetrics metrics,
  }) {
    _config = config;
    _metrics = metrics;
  }

  /// Records the currently visible card size so drag clamping keeps the entire
  /// card comfortably inside the screen work-area without triggering rebuilds.
  void reportLiveCardSize({
    required double width,
    required double totalHeight,
  }) {
    _liveCardWidth = width;
    _liveCardTotalHeight = totalHeight;
  }

  ResolvedDeclarativePanelBounds resolveBounds({
    double? cardWidth,
    double? cardHeight,
  }) {
    final w = cardWidth ?? _live.width ?? _liveCardWidth;
    final minVisH = cardHeight ?? 140.0;
    return clampDeclarativePanelGeometry(
      geometry: _live,
      sceneWidth: _metrics.sceneWidth,
      sceneHeight: _metrics.sceneHeight,
      leftPad: _metrics.leftPad,
      rightPad: _metrics.rightPad,
      minTop: _metrics.minTop,
      defaultTop: _metrics.defaultTop,
      bottomPad: _metrics.bottomPad,
      visibleCardWidth: w,
      minVisibleHeight: minVisH,
    );
  }

  /// Resolves exact screen-space translation for `Align(Alignment.topCenter)`
  /// inside `Positioned.fill`.
  Offset resolveStageTranslation() {
    final b = resolveBounds();
    final baseDx = _metrics.stageCenterX - _metrics.sceneWidth * 0.5;
    return Offset(baseDx + b.dx, b.topY);
  }

  void beginDrag() {
    final b = resolveBounds();
    _live = _live.copyWith(dx: b.dx, dy: b.dy);
    _dragging = true;
  }

  /// Applies a screen-space pointer drag delta, clamping immediately in-place
  /// so edges never accumulate dead-zone overhang or feel sticky.
  void updateDrag(Offset globalDelta) {
    if (!_dragging) beginDrag();
    final candidate = _live.copyWith(
      dx: _live.dx + globalDelta.dx,
      dy: _live.dy + globalDelta.dy,
    );
    final clamped = clampDeclarativePanelGeometry(
      geometry: candidate,
      sceneWidth: _metrics.sceneWidth,
      sceneHeight: _metrics.sceneHeight,
      leftPad: _metrics.leftPad,
      rightPad: _metrics.rightPad,
      minTop: _metrics.minTop,
      defaultTop: _metrics.defaultTop,
      bottomPad: _metrics.bottomPad,
      visibleCardWidth: _liveCardWidth,
      minVisibleHeight: math.max(56.0, _liveCardTotalHeight),
    );
    if ((clamped.dx - _live.dx).abs() < 0.01 &&
        (clamped.dy - _live.dy).abs() < 0.01) {
      return;
    }
    _live = _live.copyWith(dx: clamped.dx, dy: clamped.dy);
    _positionTick.value++;
  }

  void endDrag() {
    if (!_dragging) return;
    _dragging = false;
    final b = resolveBounds();
    _live = _live.copyWith(dx: b.dx, dy: b.dy);
    if (_config.rememberGeometry) {
      declarativePanelGeometryStore.save(surfaceId, outputName, _live);
    }
    _positionTick.value++;
  }

  /// Captures an exact screen-space snapshot of the card edges at the start of
  /// a resize gesture and switches the stage to zero-lag 1:1 tracking.
  AnchoredResizeSnapshot beginResize({
    required double currentWidth,
    required double currentBodyHeight,
    required double headerHeight,
  }) {
    _resizing = true;
    final b = resolveBounds(
      cardWidth: currentWidth,
      cardHeight: headerHeight + currentBodyHeight,
    );
    _live = _live.copyWith(dx: b.dx, dy: b.dy);
    final centerX = _metrics.stageCenterX + b.dx;
    _layoutTick.value++;
    return AnchoredResizeSnapshot(
      startLeft: centerX - currentWidth * 0.5,
      startRight: centerX + currentWidth * 0.5,
      startTop: b.topY,
      startBodyHeight: currentBodyHeight,
      stageCenterX: _metrics.stageCenterX,
      leftPad: _metrics.leftPad,
      rightPad: _metrics.rightPad,
      sceneWidth: _metrics.sceneWidth,
      sceneHeight: _metrics.sceneHeight,
      bottomPad: _metrics.bottomPad,
      headerHeight: headerHeight,
    );
  }

  /// Applies exact anchored resize coordinates on every 120Hz pointer tick.
  void applyAnchoredResize({
    required double dx,
    double? width,
    double? height,
  }) {
    final prev = _live;
    _live = _live.copyWith(
      dx: dx,
      width: width != null
          ? () => width.clamp(_config.minWidth, _config.maxWidth).toDouble()
          : null,
      height: height != null
          ? () => height.clamp(_config.minHeight, _config.maxHeight).toDouble()
          : null,
    );
    if (_live.width != null) _liveCardWidth = _live.width!;
    if ((_live.dx - prev.dx).abs() > 0.01) {
      _positionTick.value++;
    }
    if (_live.width != prev.width || _live.height != prev.height) {
      _layoutTick.value++;
    }
  }

  void endResize() {
    if (!_resizing) return;
    _resizing = false;
    final b = resolveBounds();
    _live = _live.copyWith(dx: b.dx, dy: b.dy);
    if (_config.rememberGeometry) {
      declarativePanelGeometryStore.save(surfaceId, outputName, _live);
    }
    _positionTick.value++;
    _layoutTick.value++;
  }

  void setSplitRatio(double ratio) {
    final clamped = ratio.clamp(0.35, 0.68).toDouble();
    if (_live.splitRatio != null && (_live.splitRatio! - clamped).abs() < 0.002) {
      return;
    }
    _live = _live.copyWith(splitRatio: () => clamped);
    if (_config.rememberGeometry) {
      declarativePanelGeometryStore.save(surfaceId, outputName, _live);
    }
    _layoutTick.value++;
  }

  void reset() {
    _dragging = false;
    _resizing = false;
    _live = DeclarativePanelGeometry.initial;
    declarativePanelGeometryStore.reset(surfaceId, outputName);
    _positionTick.value++;
    _layoutTick.value++;
  }
}

/// Global-coordinate drag wrapper immune to self-translation jitter.
class DeclarativePanelDragZone extends StatefulWidget {
  const DeclarativePanelDragZone({
    required this.child,
    this.controller,
    this.onResetPosition,
    this.cursor,
    this.onTap,
    super.key,
  });

  final Widget child;
  final DeclarativePanelGeometryController? controller;
  final VoidCallback? onResetPosition;
  final MouseCursor? cursor;
  final VoidCallback? onTap;

  @override
  State<DeclarativePanelDragZone> createState() =>
      _DeclarativePanelDragZoneState();
}

class _DeclarativePanelDragZoneState extends State<DeclarativePanelDragZone> {
  Offset? _lastGlobal;
  bool _dragging = false;

  void _onPanStart(DragStartDetails d) {
    final ctrl = widget.controller;
    if (ctrl == null) return;
    _lastGlobal = d.globalPosition;
    ctrl.beginDrag();
    if (!_dragging) setState(() => _dragging = true);
  }

  void _onPanUpdate(DragUpdateDetails d) {
    final ctrl = widget.controller;
    if (ctrl == null) return;
    final prev = _lastGlobal;
    _lastGlobal = d.globalPosition;
    if (prev == null) {
      ctrl.beginDrag();
      return;
    }
    ctrl.updateDrag(d.globalPosition - prev);
  }

  void _onPanEnd() {
    _lastGlobal = null;
    widget.controller?.endDrag();
    if (_dragging && mounted) setState(() => _dragging = false);
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    if (ctrl == null) return widget.child;
    final effectiveCursor = _dragging
        ? SystemMouseCursors.grabbing
        : (widget.cursor ?? SystemMouseCursors.grab);
    return MouseRegion(
      cursor: effectiveCursor,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: widget.onTap,
        onDoubleTap: widget.onResetPosition,
        onPanStart: _onPanStart,
        onPanUpdate: _onPanUpdate,
        onPanEnd: (_) => _onPanEnd(),
        onPanCancel: _onPanEnd,
        child: widget.child,
      ),
    );
  }
}

/// Zero-slop raw-pointer edge & corner resize overlay for rounded floating
/// glass panels (left, right, bottom, bottom-left, bottom-right).
///
/// Uses raw [Listener] events and anchored start-rect screen coordinates so
/// resizing starts on the very first pixel of mouse movement with 0.0px
/// opposite-edge drift and never leaks clicks to outside-tap dismissal.
class DeclarativePanelResizeOverlay extends StatefulWidget {
  const DeclarativePanelResizeOverlay({
    required this.child,
    required this.controller,
    required this.enabled,
    required this.headerHeight,
    required this.currentWidth,
    required this.currentBodyHeight,
    required this.minWidth,
    required this.maxWidth,
    required this.minBodyHeight,
    required this.maxBodyHeight,
    required this.dark,
    super.key,
  });

  final Widget child;
  final DeclarativePanelGeometryController controller;
  final bool enabled;
  final double headerHeight;
  final double currentWidth;
  final double currentBodyHeight;
  final double minWidth;
  final double maxWidth;
  final double minBodyHeight;
  final double maxBodyHeight;
  final bool dark;

  @override
  State<DeclarativePanelResizeOverlay> createState() =>
      _DeclarativePanelResizeOverlayState();
}

class _DeclarativePanelResizeOverlayState
    extends State<DeclarativePanelResizeOverlay> {
  static const double _outset = 6.0;
  static const double _edgeThickness = 14.0;
  static const double _cornerSize = 28.0;

  int? _activePointer;
  Offset? _startGlobal;
  AnchoredResizeSnapshot? _snapshot;
  int _edgeX = 0;
  int _edgeY = 0;
  int _hoveredCorner = 0; // -1 bottom-left, 1 bottom-right, 0 none

  void _onDown(PointerDownEvent e, {required int edgeX, required int edgeY}) {
    if ((e.buttons & kPrimaryButton) == 0) return;
    if (_activePointer != null) return;
    _activePointer = e.pointer;
    _startGlobal = e.position;
    _edgeX = edgeX;
    _edgeY = edgeY;
    _snapshot = widget.controller.beginResize(
      currentWidth: widget.currentWidth,
      currentBodyHeight: widget.currentBodyHeight,
      headerHeight: widget.headerHeight,
    );
    if (edgeX != 0 && edgeY != 0) {
      setState(() => _hoveredCorner = edgeX);
    }
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _activePointer) return;
    final start = _startGlobal;
    final snap = _snapshot;
    if (start == null || snap == null) return;
    final total = e.position - start;
    final next = computeAnchoredPanelResize(
      snapshot: snap,
      totalDeltaDx: total.dx,
      totalDeltaDy: total.dy,
      edgeX: _edgeX,
      edgeY: _edgeY,
      minWidth: widget.minWidth,
      maxWidth: widget.maxWidth,
      minBodyHeight: widget.minBodyHeight,
      maxBodyHeight: widget.maxBodyHeight,
    );
    widget.controller.applyAnchoredResize(
      dx: next.dx,
      width: next.width,
      height: next.height,
    );
  }

  void _onEnd(PointerEvent e) {
    if (e.pointer != _activePointer) return;
    _activePointer = null;
    _startGlobal = null;
    _snapshot = null;
    _edgeX = 0;
    _edgeY = 0;
    widget.controller.endResize();
    if (_hoveredCorner != 0 && mounted) {
      setState(() => _hoveredCorner = 0);
    }
  }

  Widget _edgeZone({
    required MouseCursor cursor,
    required int edgeX,
    required int edgeY,
    Widget? child,
  }) {
    return MouseRegion(
      cursor: cursor,
      onEnter: edgeX != 0 && edgeY != 0
          ? (_) => setState(() => _hoveredCorner = edgeX)
          : null,
      onExit: edgeX != 0 && edgeY != 0
          ? (_) {
              if (_activePointer == null && _hoveredCorner == edgeX) {
                setState(() => _hoveredCorner = 0);
              }
            }
          : null,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) => _onDown(e, edgeX: edgeX, edgeY: edgeY),
        onPointerMove: _onMove,
        onPointerUp: _onEnd,
        onPointerCancel: _onEnd,
        child: child ?? const SizedBox.expand(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final arcColor = (widget.dark
            ? const Color(0xFFFFFFFF)
            : const Color(0xFF000000))
        .withValues(alpha: widget.dark ? 0.34 : 0.24);
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        widget.child,
        // Left edge
        Positioned(
          left: -_outset,
          top: 22,
          bottom: _cornerSize - _outset,
          width: _edgeThickness,
          child: _edgeZone(
            cursor: SystemMouseCursors.resizeLeftRight,
            edgeX: -1,
            edgeY: 0,
          ),
        ),
        // Right edge
        Positioned(
          right: -_outset,
          top: 22,
          bottom: _cornerSize - _outset,
          width: _edgeThickness,
          child: _edgeZone(
            cursor: SystemMouseCursors.resizeLeftRight,
            edgeX: 1,
            edgeY: 0,
          ),
        ),
        // Bottom edge
        Positioned(
          left: _cornerSize - _outset,
          right: _cornerSize - _outset,
          bottom: -_outset,
          height: _edgeThickness,
          child: _edgeZone(
            cursor: SystemMouseCursors.resizeUpDown,
            edgeX: 0,
            edgeY: 1,
          ),
        ),
        // Bottom-left corner
        Positioned(
          left: -_outset,
          bottom: -_outset,
          width: _cornerSize,
          height: _cornerSize,
          child: _edgeZone(
            cursor: SystemMouseCursors.resizeUpRightDownLeft,
            edgeX: -1,
            edgeY: 1,
            child: _hoveredCorner == -1
                ? CustomPaint(
                    painter: _CornerResizeArcPainter(
                      color: arcColor,
                      isLeft: true,
                    ),
                  )
                : null,
          ),
        ),
        // Bottom-right corner
        Positioned(
          right: -_outset,
          bottom: -_outset,
          width: _cornerSize,
          height: _cornerSize,
          child: _edgeZone(
            cursor: SystemMouseCursors.resizeUpLeftDownRight,
            edgeX: 1,
            edgeY: 1,
            child: _hoveredCorner == 1
                ? CustomPaint(
                    painter: _CornerResizeArcPainter(
                      color: arcColor,
                      isLeft: false,
                    ),
                  )
                : null,
          ),
        ),
      ],
    );
  }
}

class _CornerResizeArcPainter extends CustomPainter {
  const _CornerResizeArcPainter({required this.color, required this.isLeft});

  final Color color;
  final bool isLeft;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    const r = 21.0;
    final center = isLeft
        ? Offset(r + 10.0, size.height - r - 10.0)
        : Offset(size.width - r - 10.0, size.height - r - 10.0);
    final rect = Rect.fromCircle(center: center, radius: r);
    final startAngle = isLeft ? math.pi * 0.62 : math.pi * 0.12;
    canvas.drawArc(rect, startAngle, math.pi * 0.26, false, p);
  }

  @override
  bool shouldRepaint(_CornerResizeArcPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.isLeft != isLeft;
}
