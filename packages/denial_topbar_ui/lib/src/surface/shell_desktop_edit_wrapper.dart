import 'dart:math' as math;

import 'package:denial_design/desktop_resize_math.dart';
import 'package:denial_design/desktop_snap_engine.dart';
import 'package:denial_design/kit_desktop_widgets.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/input.dart' show ShellInputRegion;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'desktop_edit_selection_chrome.dart';
import 'desktop_widget_inline_editor.dart';
import 'shell_desktop_widgets_store.dart';

export 'shell_desktop_widgets_store.dart'
    show
        DesktopSurfaceGeo,
        clearDesktopSurfaceGeo,
        readDesktopSurfaceGeo,
        saveDesktopSurfaceGeo;

/// Wraps a `desktopLayer` surface during `kitDesktopEditMode` with:
/// - `Transform.rotate` (`0..360` deg)
/// - `Ctrl+Click` multi-select & live group drag across selected widgets
/// - Cross-display drag transfer across output boundaries
/// - `DesktopSnapEngine` smart guides (`Alt` for free micro-move)
/// - `15°`-snap Free Rotation Ring handle (`Shift` for free `1°`, double-tap reset)
/// - Floating selection toolbar (`S/M/L`, Z-order, Inline Config, Duplicate, Delete)
class ShellDesktopEditWrapper extends ConsumerStatefulWidget {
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
    this.widgetItemId,
    this.rotationDeg = 0.0,
    this.sizePreset = 'M',
    this.outputWidgetBounds = const <String, DesktopRect>{},
    this.outputScreenRect = Rect.zero,
    this.allOutputs = const <({String name, Rect logicalRect})>[],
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
  final String? widgetItemId;
  final double rotationDeg;
  final String sizePreset;
  final Map<String, DesktopRect> outputWidgetBounds;
  final Rect outputScreenRect;
  final List<({String name, Rect logicalRect})> allOutputs;

  @override
  ConsumerState<ShellDesktopEditWrapper> createState() =>
      _ShellDesktopEditWrapperState();
}

class _ShellDesktopEditWrapperState
    extends ConsumerState<ShellDesktopEditWrapper> {
  static const double _rotatePadding = 14.0;
  static const double _toolbarHeight = 36.0;
  static const double _rotHandleGap = 36.0;
  static const double _handlePad = 6.0;

  final GlobalKey _contentKey = GlobalKey();
  late double _left = widget.initialRect.left;
  late double _top = widget.initialRect.top;
  late double _width = widget.initialRect.width;
  late double? _height = widget.autoHeight ? null : widget.initialRect.height;
  late double _rotationDeg = widget.rotationDeg;
  bool _resizedByUser = false;

  double _dragStartLeft = 0.0;
  double _dragStartTop = 0.0;
  double _accumDx = 0.0;
  double _accumDy = 0.0;
  String? _targetCrossOutput;

  bool _rotating = false;
  bool _freeRotating = false;
  double _rotStartDeg = 0.0;
  double _rotStartPointerRad = 0.0;
  Offset _rotCenterGlobal = Offset.zero;
  Rect _resizeStartRect = Rect.zero;
  Offset _resizeStartGlobal = Offset.zero;

  String get _itemId =>
      widget.widgetItemId ?? normalizeDesktopWidgetId(widget.surfaceId);

  @override
  void initState() {
    super.initState();
    selectedDesktopWidgetIds.addListener(_onExternal);
    activeDesktopGroupDrag.addListener(_onExternal);
    _scheduleReportBounds();
  }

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
    if (old.rotationDeg != widget.rotationDeg && !_rotating) {
      _rotationDeg = widget.rotationDeg;
    }
    _scheduleReportBounds();
  }

  @override
  void dispose() {
    selectedDesktopWidgetIds.removeListener(_onExternal);
    activeDesktopGroupDrag.removeListener(_onExternal);
    clearDesktopWidgetEditBounds(widget.outputName, _itemId);
    super.dispose();
  }

  void _onExternal() {
    if (mounted) {
      setState(() {});
      _scheduleReportBounds();
    }
  }

  double? _measuredContentHeight() {
    final render = _contentKey.currentContext?.findRenderObject();
    if (render is RenderBox && render.hasSize && render.size.height > 0) {
      return render.size.height;
    }
    return null;
  }

  double _clampingHeight() =>
      _height ?? _measuredContentHeight() ?? widget.initialRect.height;

  void _scheduleReportBounds() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final h = _clampingHeight();
      final bounds = computeRotatedWidgetBounds(
        cx: _left + _width * 0.5,
        cy: _top + h * 0.5,
        width: _width,
        height: h,
        rotationDeg: _rotationDeg,
      );
      final canvasRect = bounds.toRect();
      final sel = selectedDesktopWidgetIds.value;
      final selected = sel.contains(_itemId);
      final isPrimary = selected && (sel.length == 1 || sel.last == _itemId);
      final rawW =
          canvasRect.width + (selected ? (_rotatePadding + 10) * 2 : 8);
      final interactiveRect = DesktopRect(
        left: canvasRect.left - (selected ? _rotatePadding + 10 : 4),
        top:
            canvasRect.top -
            (selected ? _rotHandleGap + _toolbarHeight : 8),
        width: isPrimary ? math.max(rawW, 300.0) : rawW,
        height:
            canvasRect.height +
            (selected ? _rotHandleGap + _toolbarHeight + _rotatePadding + 16 : 16),
      );
      setDesktopWidgetEditBounds(
        widget.outputName,
        _itemId,
        interactiveRect: interactiveRect,
        canvasRect: canvasRect,
      );
    });
  }

  void _commitSingle() {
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
    final clamped = DesktopSnapEngine.clampRotatedCenterToOutput(
      cx: _left + w * 0.5,
      cy: _top + layoutH * 0.5,
      width: w,
      height: layoutH,
      rotationDeg: _rotationDeg,
      outputWidth: widget.baseRect.width,
      outputHeight: widget.baseRect.height,
      minVisibleFraction: 0.75,
    );
    final l = clamped.cx - w * 0.5 - widget.baseRect.left;
    final t = clamped.cy - layoutH * 0.5 - widget.baseRect.top;
    final baseW = math.max(1.0, widget.baseRect.width);
    final baseH = math.max(1.0, widget.baseRect.height);
    final xNorm = ((l + w * widget.pivotX) / baseW).clamp(0.0, 1.0).toDouble();
    final yNorm = ((t + layoutH * widget.pivotY) / baseH)
        .clamp(0.0, 1.0)
        .toDouble();

    saveDesktopSurfaceGeo(
      widget.outputName,
      widget.surfaceId,
      xNorm: xNorm,
      yNorm: yNorm,
      width: w,
      height: committedHeight,
      rotationDeg: _rotationDeg,
    );
    updateUserDesktopWidget(
      _itemId,
      (cur) => cur.copyWith(rotationDeg: _rotationDeg),
    );
    widget.onChanged();
  }

  void _commitGroupMove(double dx, double dy) {
    final sel = selectedDesktopWidgetIds.value;
    _commitSingle();
    if (sel.length <= 1 || (dx.abs() < 0.1 && dy.abs() < 0.1)) return;
    for (final siblingId in sel) {
      if (siblingId == _itemId) continue;
      final bounds = widget.outputWidgetBounds[siblingId];
      if (bounds == null) continue;
      final item = userDesktopWidgets.value
          .where((w) => w.id == siblingId)
          .firstOrNull;
      if (item == null) continue;
      final dims = desktopWidgetDefaultDimensions(item);
      final geo = readDesktopSurfaceGeo(widget.outputName, item.surfaceId);
      final w = geo?.width ?? dims.width;
      final h = geo?.height ?? bounds.height;
      final clamped = DesktopSnapEngine.clampRotatedCenterToOutput(
        cx: bounds.centerX + dx,
        cy: bounds.centerY + dy,
        width: w,
        height: h,
        rotationDeg: item.normalizedRotationDeg,
        outputWidth: widget.baseRect.width,
        outputHeight: widget.baseRect.height,
        minVisibleFraction: 0.75,
      );
      final nx = ((clamped.cx - w * 0.5 - widget.baseRect.left) /
              math.max(1.0, widget.baseRect.width))
          .clamp(0.0, 1.0)
          .toDouble();
      final ny = ((clamped.cy - h * 0.5 - widget.baseRect.top) /
              math.max(1.0, widget.baseRect.height))
          .clamp(0.0, 1.0)
          .toDouble();
      saveDesktopSurfaceGeo(
        widget.outputName,
        item.surfaceId,
        xNorm: nx,
        yNorm: ny,
        width: w,
        height: geo?.height ?? dims.height,
        rotationDeg: item.normalizedRotationDeg,
        zOrder: item.zOrder,
        notify: false,
      );
    }
    notifyDesktopSurfaceGeoChanged();
  }

  String? _findCrossOutputAt(Offset globalPos) {
    if (widget.outputScreenRect == Rect.zero ||
        widget.outputScreenRect.inflate(10.0).contains(globalPos)) {
      return null;
    }
    for (final out in widget.allOutputs) {
      if (out.name != widget.outputName && out.logicalRect.contains(globalPos)) {
        return out.name;
      }
    }
    return null;
  }

  void _commitCrossDisplayTransfer(
    String targetOutput,
    Offset globalDropPos,
  ) {
    final target = widget.allOutputs
        .where((o) => o.name == targetOutput)
        .firstOrNull;
    if (target == null) {
      _commitSingle();
      return;
    }
    final localX = globalDropPos.dx - target.logicalRect.left;
    final localY = globalDropPos.dy - target.logicalRect.top;
    final xNorm = ((localX - _width * 0.5) / math.max(1.0, target.logicalRect.width))
        .clamp(0.0, 0.86)
        .toDouble();
    final yNorm = ((localY - _clampingHeight() * 0.5) /
            math.max(1.0, target.logicalRect.height))
        .clamp(0.0, 0.86)
        .toDouble();
    final sel = selectedDesktopWidgetIds.value;
    final idsToMove = sel.contains(_itemId) ? sel : <String>{_itemId};
    for (final id in idsToMove) {
      moveDesktopWidgetToOutput(
        id,
        targetOutput,
        xNorm: id == _itemId ? xNorm : null,
        yNorm: id == _itemId ? yNorm : null,
      );
    }
  }

  void _openInlineEditor() {
    selectDesktopWidget(_itemId);
    final box = _contentKey.currentContext?.findRenderObject() as RenderBox?;
    final anchor = box != null && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : Rect.fromLTWH(
            widget.outputScreenRect.left + _left,
            widget.outputScreenRect.top + _top,
            _width,
            _clampingHeight(),
          );
    showDesktopWidgetInlineEditor(
      ref: ref,
      widgetId: _itemId,
      anchorScreenRect: anchor,
      availableOutputs: <String>[for (final o in widget.allOutputs) o.name],
    );
  }

  void _applyPreset(String preset) {
    final item = userDesktopWidgets.value
        .where((w) => w.id == _itemId)
        .firstOrNull;
    if (item == null) return;
    final updated = updateUserDesktopWidget(
      _itemId,
      (cur) => cur.copyWith(sizePreset: preset),
    );
    final dims = desktopWidgetDefaultDimensions(updated ?? item);
    setState(() {
      _width = dims.width;
      _height = dims.height;
      _resizedByUser = dims.height != null;
    });
    _commitSingle();
  }

  void _handleBodyTap() {
    final ctrlHeld =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    selectDesktopWidget(_itemId, toggle: ctrlHeld);
  }

  void _onBodyPanStart(DragStartDetails d) {
    final ctrlHeld =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    if (!ctrlHeld && !selectedDesktopWidgetIds.value.contains(_itemId)) {
      selectDesktopWidget(_itemId);
    }
    _dragStartLeft = _left;
    _dragStartTop = _top;
    _accumDx = 0.0;
    _accumDy = 0.0;
    _targetCrossOutput = null;
  }

  void _onBodyPanUpdate(DragUpdateDetails d) {
    _accumDx += d.delta.dx;
    _accumDy += d.delta.dy;
    final rawLeft = _dragStartLeft + _accumDx;
    final rawTop = _dragStartTop + _accumDy;
    final h = _clampingHeight();
    final crossOut = _findCrossOutputAt(d.globalPosition);
    final altHeld = HardwareKeyboard.instance.isAltPressed;
    final sel = selectedDesktopWidgetIds.value;
    final siblings = <DesktopRect>[
      for (final entry in widget.outputWidgetBounds.entries)
        if (entry.key != _itemId && !sel.contains(entry.key)) entry.value,
    ];
    final snapped = DesktopSnapEngine.snapPosition(
      x: rawLeft,
      y: rawTop,
      width: _width,
      height: h,
      rotationDeg: _rotationDeg,
      outputWidth: widget.baseRect.width,
      outputHeight: widget.baseRect.height,
      siblingBounds: siblings,
      gridEnabled: desktopEditGridEnabled.value,
      freeMove: altHeld || crossOut != null,
    );
    var nextLeft = snapped.x;
    var nextTop = snapped.y;
    if (crossOut == null) {
      final clamped = DesktopSnapEngine.clampRotatedCenterToOutput(
        cx: nextLeft + _width * 0.5,
        cy: nextTop + h * 0.5,
        width: _width,
        height: h,
        rotationDeg: _rotationDeg,
        outputWidth: widget.baseRect.width,
        outputHeight: widget.baseRect.height,
        minVisibleFraction: 0.75,
      );
      nextLeft = clamped.cx - _width * 0.5;
      nextTop = clamped.cy - h * 0.5;
    }
    setState(() {
      _left = nextLeft;
      _top = nextTop;
      _targetCrossOutput = crossOut;
    });
    activeDesktopSnapGuides.value = crossOut == null
        ? snapped.guides
        : const <DesktopSnapGuide>[];
    if (sel.length > 1 && sel.contains(_itemId)) {
      activeDesktopGroupDrag.value = (
        outputName: widget.outputName,
        ids: sel,
        dx: nextLeft - _dragStartLeft,
        dy: nextTop - _dragStartTop,
      );
    }
  }

  void _onBodyPanEnd(DragEndDetails d) {
    activeDesktopSnapGuides.value = const <DesktopSnapGuide>[];
    activeDesktopGroupDrag.value = null;
    final crossOut = _targetCrossOutput;
    _targetCrossOutput = null;
    if (crossOut != null) {
      _commitCrossDisplayTransfer(crossOut, d.globalPosition);
    } else {
      _commitGroupMove(_left - _dragStartLeft, _top - _dragStartTop);
    }
  }

  void _onRotateStart(DragStartDetails d) {
    final box = _contentKey.currentContext?.findRenderObject() as RenderBox?;
    _rotCenterGlobal = box != null && box.hasSize
        ? box.localToGlobal(box.size.center(Offset.zero))
        : Offset(
            widget.outputScreenRect.left + _left + _width * 0.5,
            widget.outputScreenRect.top + _top + _clampingHeight() * 0.5,
          );
    _rotStartDeg = _rotationDeg;
    _rotStartPointerRad = math.atan2(
      d.globalPosition.dy - _rotCenterGlobal.dy,
      d.globalPosition.dx - _rotCenterGlobal.dx,
    );
    setState(() {
      _rotating = true;
      _freeRotating = HardwareKeyboard.instance.isShiftPressed;
    });
  }

  void _onRotateUpdate(DragUpdateDetails d) {
    final curRad = math.atan2(
      d.globalPosition.dy - _rotCenterGlobal.dy,
      d.globalPosition.dx - _rotCenterGlobal.dx,
    );
    final deltaDeg = (curRad - _rotStartPointerRad) * 180.0 / math.pi;
    final free = HardwareKeyboard.instance.isShiftPressed;
    final snapped = DesktopSnapEngine.snapRotationDegrees(
      rawDegrees: _rotStartDeg + deltaDeg,
      freeRotate: free,
    );
    setState(() {
      _rotationDeg = snapped;
      _freeRotating = free;
    });
  }

  void _onRotateEnd(DragEndDetails d) {
    setState(() {
      _rotating = false;
      _freeRotating = false;
    });
    _commitSingle();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final selectedSet = selectedDesktopWidgetIds.value;
    final isSelected = selectedSet.contains(_itemId);
    final isPrimary =
        isSelected && (selectedSet.length == 1 || selectedSet.last == _itemId);
    final groupPreview = activeDesktopGroupDrag.value;
    final groupDx =
        groupPreview != null &&
            groupPreview.outputName == widget.outputName &&
            groupPreview.ids.contains(_itemId) &&
            !_rotating &&
            _accumDx == 0.0 &&
            _accumDy == 0.0
        ? groupPreview.dx
        : 0.0;
    final groupDy =
        groupPreview != null &&
            groupPreview.outputName == widget.outputName &&
            groupPreview.ids.contains(_itemId) &&
            !_rotating &&
            _accumDx == 0.0 &&
            _accumDy == 0.0
        ? groupPreview.dy
        : 0.0;

    final framedContent = Container(
      key: _contentKey,
      width: _width,
      height: _height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(style.corner(14)),
        border: Border.all(
          color: accent.withValues(alpha: isSelected ? 0.95 : 0.45),
          width: isSelected ? 2.0 : 1.2,
        ),
      ),
      child: widget.child,
    );

    Widget buildCornerHandle(DesktopResizeCorner corner) {
      final cursor = switch (corner) {
        DesktopResizeCorner.topLeft ||
        DesktopResizeCorner.bottomRight => SystemMouseCursors.resizeUpLeftDownRight,
        DesktopResizeCorner.topRight ||
        DesktopResizeCorner.bottomLeft => SystemMouseCursors.resizeUpRightDownLeft,
      };
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (d) {
          final measured = _measuredContentHeight();
          final curH = (_height ?? measured ?? widget.initialRect.height)
              .clamp(64.0, math.max(64.0, widget.baseRect.height))
              .toDouble();
          setState(() {
            _resizedByUser = true;
            _height ??= curH;
            _resizeStartRect = Rect.fromLTWH(_left, _top, _width, curH);
            _resizeStartGlobal = d.globalPosition;
          });
        },
        onPanUpdate: (d) {
          final next = computeRotatedCornerResize(
            corner: corner,
            startLeft: _resizeStartRect.left,
            startTop: _resizeStartRect.top,
            startWidth: _resizeStartRect.width,
            startHeight: _resizeStartRect.height,
            dxGlobal: d.globalPosition.dx - _resizeStartGlobal.dx,
            dyGlobal: d.globalPosition.dy - _resizeStartGlobal.dy,
            rotationDeg: _rotationDeg,
            maxWidth: math.max(120.0, widget.baseRect.width),
            maxHeight: math.max(64.0, widget.baseRect.height),
          );
          setState(() {
            _resizedByUser = true;
            _left = next.left;
            _top = next.top;
            _width = next.width;
            _height = next.height;
          });
        },
        onPanEnd: (_) => _commitSingle(),
        child: MouseRegion(
          cursor: cursor,
          child: Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: theme.colors.panelBackground,
                width: 1.5,
              ),
            ),
          ),
        ),
      );
    }

    final rotatedBody = Transform.rotate(
      angle: _rotationDeg * math.pi / 180.0,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          if (isSelected)
            Positioned.fill(
              left: -_rotatePadding,
              top: -_rotatePadding,
              right: -_rotatePadding + _handlePad,
              bottom: -_rotatePadding + _handlePad,
              child: IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(style.corner(18)),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.36),
                      width: 1.2,
                    ),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(
              right: _handlePad,
              bottom: _handlePad,
            ),
            child: framedContent,
          ),
          if (isSelected) ...<Widget>[
            Positioned(
              left: -4,
              top: -4,
              child: buildCornerHandle(DesktopResizeCorner.topLeft),
            ),
            Positioned(
              right: 0,
              top: -4,
              child: buildCornerHandle(DesktopResizeCorner.topRight),
            ),
            Positioned(
              left: -4,
              bottom: 0,
              child: buildCornerHandle(DesktopResizeCorner.bottomLeft),
            ),
            Positioned(
              right: 0,
              bottom: 0,
              child: buildCornerHandle(DesktopResizeCorner.bottomRight),
            ),
          ],
        ],
      ),
    );

    final showToolbarAbove = _top >= _rotHandleGap + _toolbarHeight + 10;
    final outerTop = showToolbarAbove
        ? _top - _rotHandleGap - _toolbarHeight
        : _top - (isSelected ? _rotHandleGap : 26.0);

    final rawOuterWidth = _width + _handlePad + (isSelected ? 40.0 : 0.0);
    return Positioned(
      left: _left + groupDx,
      top: outerTop + groupDy,
      width: isPrimary ? math.max(rawOuterWidth, 300.0) : rawOuterWidth,
      child: ShellInputRegion(
        debugLabel: 'denial_shell.desktop.edit.${widget.surfaceId}',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (isPrimary && showToolbarAbove)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: DesktopSelectionToolbar(
                  activePreset: widget.sizePreset,
                  onSelectPreset: _applyPreset,
                  onBringToFront: () => bringDesktopWidgetToFront(_itemId),
                  onSendToBack: () => sendDesktopWidgetToBack(_itemId),
                  onOpenEditor: _openInlineEditor,
                  onDuplicate: () => duplicateDesktopWidgets(<String>[_itemId]),
                  onRemove: widget.onRemove,
                ),
              )
            else if (!isSelected)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: DesktopCoordinateBadge(
                  left: _left,
                  top: _top,
                  width: _width,
                  height: _height,
                  targetCrossOutput: _targetCrossOutput,
                  onResetGeo: () {
                    clearDesktopSurfaceGeo(widget.outputName, widget.surfaceId);
                    setState(() {
                      _height = widget.autoHeight
                          ? null
                          : widget.initialRect.height;
                      _rotationDeg = 0.0;
                      _resizedByUser = false;
                    });
                    widget.onChanged();
                  },
                ),
              ),
            if (isSelected)
              SizedBox(
                width: _width,
                child: Center(
                  child: DesktopRotationRingHandle(
                    rotationDeg: _rotationDeg,
                    rotating: _rotating,
                    freeRotate: _freeRotating,
                    onPanStart: _onRotateStart,
                    onPanUpdate: _onRotateUpdate,
                    onPanEnd: _onRotateEnd,
                    onDoubleTapReset: () {
                      setState(() => _rotationDeg = 0.0);
                      _commitSingle();
                    },
                  ),
                ),
              ),
            GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _handleBodyTap,
              onDoubleTap: _openInlineEditor,
              onPanStart: _onBodyPanStart,
              onPanUpdate: _onBodyPanUpdate,
              onPanEnd: _onBodyPanEnd,
              child: rotatedBody,
            ),
            if (isPrimary && !showToolbarAbove)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: DesktopSelectionToolbar(
                  activePreset: widget.sizePreset,
                  onSelectPreset: _applyPreset,
                  onBringToFront: () => bringDesktopWidgetToFront(_itemId),
                  onSendToBack: () => sendDesktopWidgetToBack(_itemId),
                  onOpenEditor: _openInlineEditor,
                  onDuplicate: () => duplicateDesktopWidgets(<String>[_itemId]),
                  onRemove: widget.onRemove,
                ),
              ),
            if (isSelected && _targetCrossOutput != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: DesktopCoordinateBadge(
                  left: _left,
                  top: _top,
                  width: _width,
                  height: _height,
                  targetCrossOutput: _targetCrossOutput,
                  onResetGeo: () {},
                ),
              ),
          ],
        ),
      ),
    );
  }
}
