import 'dart:math' as math;

import 'package:denial_design/desktop_snap_engine.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart' show closeKitDialog;
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/input.dart' show ShellInputRegion;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'desktop_widget_inline_editor.dart'
    show desktopWidgetInlineEditorLayerKey;
import 'shell_desktop_widgets_store.dart';

/// Shared live Lasso marquee rectangle drawn by [DesktopCanvasGuidesOverlay]
/// while [DesktopCanvasLassoBackdrop] tracks pointer drags on blank wallpaper.
final ValueNotifier<({String outputName, Rect? rect})?>
activeDesktopLassoState = ValueNotifier<({String outputName, Rect? rect})?>(
  null,
);

/// Interactive blank-wallpaper Lasso backdrop mounted at the bottom of the
/// `ShellSurfaceLayerSpec.desktop` [Stack] during `kitDesktopEditMode`.
///
/// Sitting behind all [ShellDesktopEditWrapper] widgets inside the same
/// Wayland `desktop` surface guarantees Flutter's hit-testing reaches widgets,
/// rotation handles, and floating selection toolbars first, while blank
/// wallpaper drags cleanly start a Lasso selection without cross-surface
/// `ShellInputRegion` stealing.
class DesktopCanvasLassoBackdrop extends StatefulWidget {
  const DesktopCanvasLassoBackdrop({
    required this.outputName,
    super.key,
  });

  final String outputName;

  @override
  State<DesktopCanvasLassoBackdrop> createState() =>
      _DesktopCanvasLassoBackdropState();
}

class _DesktopCanvasLassoBackdropState
    extends State<DesktopCanvasLassoBackdrop> {
  static const double _lassoClickSlop = 4.0;

  int? _pointerId;
  Offset _startPos = Offset.zero;
  Offset _curPos = Offset.zero;
  bool _lassoDragging = false;

  void _publishLasso(Rect? rect) {
    activeDesktopLassoState.value = rect == null
        ? null
        : (outputName: widget.outputName, rect: rect);
  }

  @override
  void dispose() {
    if (activeDesktopLassoState.value?.outputName == widget.outputName) {
      activeDesktopLassoState.value = null;
    }
    super.dispose();
  }

  void _onPointerDown(PointerDownEvent event) {
    if (_pointerId != null || event.buttons != 1) return;
    _pointerId = event.pointer;
    _startPos = event.localPosition;
    _curPos = event.localPosition;
    _lassoDragging = false;
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointerId) return;
    _curPos = event.localPosition;
    if (!_lassoDragging && (_curPos - _startPos).distance >= _lassoClickSlop) {
      _lassoDragging = true;
    }
    if (_lassoDragging) {
      _publishLasso(Rect.fromPoints(_startPos, _curPos));
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    if (event.pointer != _pointerId) return;
    final wasDragging = _lassoDragging;
    final start = _startPos;
    final end = event.localPosition;
    _pointerId = null;
    _lassoDragging = false;
    _publishLasso(null);

    final ctrlHeld =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    closeKitDialog(desktopWidgetInlineEditorLayerKey);
    activeDesktopInlineEditorId.value = null;

    if (!wasDragging) {
      if (!ctrlHeld) {
        clearDesktopWidgetSelection();
      }
      return;
    }

    final left = math.min(start.dx, end.dx);
    final top = math.min(start.dy, end.dy);
    final width = (end.dx - start.dx).abs();
    final height = (end.dy - start.dy).abs();
    final lasso = DesktopRect(
      left: left,
      top: top,
      width: width,
      height: height,
    );
    final boundsMap = desktopWidgetCanvasBoundsForOutput(widget.outputName);
    final hits = DesktopSnapEngine.hitTestLasso(
      lasso: lasso,
      itemBounds: boundsMap,
    );
    if (ctrlHeld) {
      setSelectedDesktopWidgets(<String>{
        ...selectedDesktopWidgetIds.value,
        ...hits,
      });
    } else {
      setSelectedDesktopWidgets(hits);
    }
  }

  void _onPointerCancel(PointerCancelEvent event) {
    if (event.pointer != _pointerId) return;
    _pointerId = null;
    _lassoDragging = false;
    _publishLasso(null);
  }

  @override
  Widget build(BuildContext context) {
    return ShellInputRegion(
      debugLabel: 'denial_shell.desktop.lasso.${widget.outputName}',
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _onPointerDown,
        onPointerMove: _onPointerMove,
        onPointerUp: _onPointerUp,
        onPointerCancel: _onPointerCancel,
        child: const SizedBox.expand(),
      ),
    );
  }
}

/// Pure click-through visual overlay mounted on
/// `ShellSurfaceLayerSpec.desktopControls` during `kitDesktopEditMode` to
/// paint the optional 16px alignment grid, glowing Smart Guides, and live
/// Lasso marquee rectangle with zero `ShellInputRegion` interception.
class DesktopCanvasGuidesOverlay extends StatefulWidget {
  const DesktopCanvasGuidesOverlay({
    required this.outputName,
    required this.outputSize,
    super.key,
  });

  final String outputName;
  final Size outputSize;

  @override
  State<DesktopCanvasGuidesOverlay> createState() =>
      _DesktopCanvasGuidesOverlayState();
}

class _DesktopCanvasGuidesOverlayState
    extends State<DesktopCanvasGuidesOverlay> {
  void _onExternal() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    desktopEditGridEnabled.addListener(_onExternal);
    activeDesktopSnapGuides.addListener(_onExternal);
    activeDesktopLassoState.addListener(_onExternal);
  }

  @override
  void dispose() {
    desktopEditGridEnabled.removeListener(_onExternal);
    activeDesktopSnapGuides.removeListener(_onExternal);
    activeDesktopLassoState.removeListener(_onExternal);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final zh = kitIsChinese(context);
    final gridOn = desktopEditGridEnabled.value;
    final guides = activeDesktopSnapGuides.value;
    final lassoState = activeDesktopLassoState.value;
    final lassoRect = lassoState?.outputName == widget.outputName
        ? lassoState!.rect
        : null;

    if (!gridOn && guides.isEmpty && lassoRect == null) {
      return const SizedBox.shrink();
    }

    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          CustomPaint(
            size: widget.outputSize,
            painter: _CanvasGuidesPainter(
              showGrid: gridOn,
              gridColor: theme.colors.textPrimary,
              guides: guides,
              accent: accent,
              lassoRect: lassoRect,
            ),
          ),
          if (lassoRect != null && lassoRect.width >= 36)
            Positioned(
              left: lassoRect.left + 8,
              top: math.max(8.0, lassoRect.top - 22),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 7,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: theme.colors.panelBackground.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.7),
                    width: 0.8,
                  ),
                ),
                child: Text(
                  zh ? '框选桌面小组件' : 'Lasso Select',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: accent,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CanvasGuidesPainter extends CustomPainter {
  const _CanvasGuidesPainter({
    required this.showGrid,
    required this.gridColor,
    required this.guides,
    required this.accent,
    required this.lassoRect,
  });

  final bool showGrid;
  final Color gridColor;
  final List<DesktopSnapGuide> guides;
  final Color accent;
  final Rect? lassoRect;

  @override
  void paint(Canvas canvas, Size size) {
    if (showGrid) {
      _paintGrid(canvas, size);
    }
    for (final guide in guides) {
      _paintGuide(canvas, size, guide);
    }
    if (lassoRect != null) {
      final r = RRect.fromRectAndRadius(lassoRect!, const Radius.circular(6));
      canvas.drawRRect(
        r,
        Paint()
          ..color = accent.withValues(alpha: 0.14)
          ..style = PaintingStyle.fill,
      );
      canvas.drawRRect(
        r,
        Paint()
          ..color = accent.withValues(alpha: 0.88)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  void _paintGrid(Canvas canvas, Size size) {
    const step = 16.0;
    final minorPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.055)
      ..strokeWidth = 0.7;
    final majorPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.11)
      ..strokeWidth = 0.9;
    for (var x = step, i = 1; x < size.width; x += step, i++) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        i % 4 == 0 ? majorPaint : minorPaint,
      );
    }
    for (var y = step, i = 1; y < size.height; y += step, i++) {
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        i % 4 == 0 ? majorPaint : minorPaint,
      );
    }
  }

  void _paintGuide(Canvas canvas, Size size, DesktopSnapGuide guide) {
    final p1 = guide.vertical
        ? Offset(guide.position, guide.spanStart)
        : Offset(guide.spanStart, guide.position);
    final p2 = guide.vertical
        ? Offset(guide.position, guide.spanEnd)
        : Offset(guide.spanEnd, guide.position);
    final glow = Paint()
      ..color = accent.withValues(alpha: guide.isCenterLine ? 0.30 : 0.22)
      ..strokeWidth = guide.isCenterLine ? 5.0 : 3.6
      ..strokeCap = StrokeCap.round;
    final line = Paint()
      ..color = accent.withValues(alpha: 0.96)
      ..strokeWidth = guide.isCenterLine ? 2.0 : 1.3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(p1, p2, glow);
    canvas.drawLine(p1, p2, line);

    const tick = 4.0;
    if (guide.vertical) {
      canvas.drawLine(
        Offset(guide.position - tick, guide.spanStart),
        Offset(guide.position + tick, guide.spanStart),
        line,
      );
      canvas.drawLine(
        Offset(guide.position - tick, guide.spanEnd),
        Offset(guide.position + tick, guide.spanEnd),
        line,
      );
    } else {
      canvas.drawLine(
        Offset(guide.spanStart, guide.position - tick),
        Offset(guide.spanStart, guide.position + tick),
        line,
      );
      canvas.drawLine(
        Offset(guide.spanEnd, guide.position - tick),
        Offset(guide.spanEnd, guide.position + tick),
        line,
      );
    }
  }

  @override
  bool shouldRepaint(_CanvasGuidesPainter old) =>
      old.showGrid != showGrid ||
      old.gridColor != gridColor ||
      old.accent != accent ||
      old.lassoRect != lassoRect ||
      old.guides != guides;
}
