import 'package:denial_module_engine/kit_module_runtime.dart'
    show kitCrossSurfaceDragListenable;
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellDragEndOutcome,
        ShellDragPayload,
        ShellDragPoint,
        ShellDragRect,
        shellCrossSurfaceDragBus;
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:flutter/widgets.dart';

/// Shared keyboard modifier check for Copy vs Move drag intent
/// (`Option`/`Alt` or `Ctrl`).
bool isShellDragCopyModifierPressed() {
  final kb = HardwareKeyboard.instance;
  return kb.isAltPressed || kb.isControlPressed;
}

class _ShellDragYieldInherited extends InheritedWidget {
  const _ShellDragYieldInherited({
    required this.surfaceId,
    required this.boundsOf,
    required super.child,
  });

  final String surfaceId;
  final ShellDragRect? Function() boundsOf;

  static _ShellDragYieldInherited? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ShellDragYieldInherited>();

  @override
  bool updateShouldNotify(_ShellDragYieldInherited oldWidget) =>
      surfaceId != oldWidget.surfaceId;
}

/// Wraps a transient shell overlay (Spotlight, Clipboard Popover, Widget
/// Picker, Dynamic Island shelf, Start Menu) so dragging an item outside its
/// bounds smoothly fades the panel out of the way (`sourceYielded`), closes it
/// via [onDropDismiss] when the drop succeeds (including Native Mirror external
/// drops), and restores it cleanly if the user cancels.
class ShellDragYieldScope extends StatefulWidget {
  const ShellDragYieldScope({
    required this.surfaceId,
    required this.child,
    this.onDropDismiss,
    this.yieldOpacity = 0.0,
    this.yieldScale = 0.965,
    super.key,
  });

  final String surfaceId;
  final Widget child;
  final VoidCallback? onDropDismiss;
  final double yieldOpacity;
  final double yieldScale;

  /// Measures the enclosing [ShellDragYieldScope]'s global bounds, if any.
  static ShellDragRect? boundsOf(BuildContext context) =>
      _ShellDragYieldInherited.maybeOf(context)?.boundsOf();

  @override
  State<ShellDragYieldScope> createState() => _ShellDragYieldScopeState();
}

class _ShellDragYieldScopeState extends State<ShellDragYieldScope> {
  final GlobalKey _boundsKey = GlobalKey();
  bool _yielded = false;
  int _lastSeenEndSeq = 0;

  @override
  void initState() {
    super.initState();
    _lastSeenEndSeq = shellCrossSurfaceDragBus.lastEnded?.sequence ?? 0;
    kitCrossSurfaceDragListenable.addListener(_onBusChanged);
  }

  @override
  void dispose() {
    kitCrossSurfaceDragListenable.removeListener(_onBusChanged);
    super.dispose();
  }

  ShellDragRect? _measureBounds() {
    final ro = _boundsKey.currentContext?.findRenderObject();
    if (ro is! RenderBox || !ro.hasSize) return null;
    final topLeft = ro.localToGlobal(Offset.zero);
    final bottomRight = ro.localToGlobal(ro.size.bottomRight(Offset.zero));
    return ShellDragRect(
      left: topLeft.dx,
      top: topLeft.dy,
      width: (bottomRight.dx - topLeft.dx).abs(),
      height: (bottomRight.dy - topLeft.dy).abs(),
    );
  }

  void _onBusChanged() {
    if (!mounted) return;
    final nextYielded = shellCrossSurfaceDragBus.isSourceYielded(
      widget.surfaceId,
    );
    if (nextYielded != _yielded) {
      setState(() => _yielded = nextYielded);
    }

    final ended = shellCrossSurfaceDragBus.lastEnded;
    if (ended != null && ended.sequence != _lastSeenEndSeq) {
      _lastSeenEndSeq = ended.sequence;
      if (ended.payload.sourceSurfaceId == widget.surfaceId &&
          (ended.outcome == ShellDragEndOutcome.dropped ||
              ended.outcome == ShellDragEndOutcome.absorb)) {
        widget.onDropDismiss?.call();
      }
    }
  }

  @override
  Widget build(BuildContext context) => _ShellDragYieldInherited(
    surfaceId: widget.surfaceId,
    boundsOf: _measureBounds,
    child: IgnorePointer(
      ignoring: _yielded,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 130),
        curve: Curves.easeOutCubic,
        opacity: _yielded ? widget.yieldOpacity : 1.0,
        child: AnimatedScale(
          duration: const Duration(milliseconds: 130),
          curve: Curves.easeOutCubic,
          scale: _yielded ? widget.yieldScale : 1.0,
          child: KeyedSubtree(key: _boundsKey, child: widget.child),
        ),
      ),
    ),
  );
}

/// Unified macOS-style drag initiation primitive for shell surfaces.
///
/// Guarantees:
/// - Consistent 6px drag hysteresis so minor pointer jitter on click never
///   accidentally starts a drag.
/// - Exact `origin` (press position) so cancelled drags snap back cleanly.
/// - Exact `grabOffset` + `sourceWidth`/`sourceHeight` captured from the
///   item's `RenderBox` so frame-1 lift never jumps to the cursor center.
/// - Automatic `sourceBounds` registration with enclosing [ShellDragYieldScope].
/// - Built-in `isNativeHandoffActive` cancel guard so Wayland Native Mirror
///   handoffs are never killed by Flutter gesture cancellation.
/// - Live keyboard copy-modifier tracking (`Option`/`Alt` or `Ctrl`).
class ShellDragHandle extends StatefulWidget {
  const ShellDragHandle({
    required this.payloadBuilder,
    required this.child,
    this.enabled = true,
    this.threshold = 5.0,
    this.yieldMargin = 14.0,
    this.captureGrabOffset = true,
    this.onDragStarted,
    this.onDragFinished,
    super.key,
  });

  final ShellDragPayload Function() payloadBuilder;
  final Widget child;
  final bool enabled;
  final double threshold;
  final double yieldMargin;
  final bool captureGrabOffset;
  final VoidCallback? onDragStarted;
  final void Function(bool dropped)? onDragFinished;

  @override
  State<ShellDragHandle> createState() => _ShellDragHandleState();
}

class _ShellDragHandleState extends State<ShellDragHandle> {
  Offset? _downGlobal;
  Offset? _grabOffset;
  Size? _itemSize;
  bool _started = false;

  void _reset() {
    _downGlobal = null;
    _grabOffset = null;
    _itemSize = null;
    _started = false;
  }

  void _onPanDown(DragDownDetails details) {
    if (!widget.enabled) return;
    _started = false;
    _downGlobal = details.globalPosition;
    final ro = context.findRenderObject();
    if (ro is RenderBox && ro.hasSize) {
      final topLeft = ro.localToGlobal(Offset.zero);
      final bottomRight = ro.localToGlobal(ro.size.bottomRight(Offset.zero));
      final w = (bottomRight.dx - topLeft.dx).abs();
      final h = (bottomRight.dy - topLeft.dy).abs();
      _itemSize = Size(w, h);
      _grabOffset = Offset(
        (details.globalPosition.dx - topLeft.dx).clamp(0.0, w).toDouble(),
        (details.globalPosition.dy - topLeft.dy).clamp(0.0, h).toDouble(),
      );
    } else {
      _itemSize = null;
      _grabOffset = null;
    }
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (!widget.enabled) return;
    final down = _downGlobal ?? details.globalPosition;
    final pt = ShellDragPoint(
      details.globalPosition.dx,
      details.globalPosition.dy,
    );
    if (!_started) {
      if ((details.globalPosition - down).distance < widget.threshold) {
        return;
      }
      _started = true;
      final basePayload = widget.payloadBuilder();
      final extra = Map<String, Object?>.of(basePayload.extra);
      if (widget.captureGrabOffset &&
          _grabOffset != null &&
          !extra.containsKey('grabOffsetDx')) {
        extra['grabOffsetDx'] = _grabOffset!.dx;
        extra['grabOffsetDy'] = _grabOffset!.dy;
      }
      if (_itemSize != null && !extra.containsKey('sourceWidth')) {
        extra['sourceWidth'] = _itemSize!.width;
        extra['sourceHeight'] = _itemSize!.height;
      }
      final scope = _ShellDragYieldInherited.maybeOf(context);
      final effectiveSurfaceId = basePayload.sourceSurfaceId.isNotEmpty
          ? basePayload.sourceSurfaceId
          : (scope?.surfaceId ?? '');
      final enriched = basePayload.copyWith(
        sourceSurfaceId: effectiveSurfaceId,
        extra: extra,
      );
      shellCrossSurfaceDragBus.beginDrag(
        enriched,
        pt,
        origin: ShellDragPoint(down.dx, down.dy),
        sourceBounds: scope?.boundsOf(),
        yieldMargin: widget.yieldMargin,
        copyModifierActive: isShellDragCopyModifierPressed(),
      );
      widget.onDragStarted?.call();
      return;
    }
    shellCrossSurfaceDragBus.setCopyModifierActive(
      isShellDragCopyModifierPressed(),
    );
    shellCrossSurfaceDragBus.updatePointer(pt);
  }

  void _onPanEnd(DragEndDetails _) {
    final wasStarted = _started;
    _reset();
    if (!wasStarted) return;
    if (shellCrossSurfaceDragBus.isNativeHandoffActive) return;
    final dropped = shellCrossSurfaceDragBus.endDrag(commit: true);
    widget.onDragFinished?.call(dropped);
  }

  void _onPanCancel() {
    final wasStarted = _started;
    _reset();
    if (!wasStarted) return;
    if (shellCrossSurfaceDragBus.isNativeHandoffActive) return;
    shellCrossSurfaceDragBus.cancelDrag();
    widget.onDragFinished?.call(false);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanDown: _onPanDown,
      onPanUpdate: _onPanUpdate,
      onPanEnd: _onPanEnd,
      onPanCancel: _onPanCancel,
      child: widget.child,
    );
  }
}
