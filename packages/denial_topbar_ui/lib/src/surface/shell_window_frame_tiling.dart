import 'dart:math' as math;

import 'package:denial_design/kit_window_frame_spec.dart';
import 'package:flutter/widgets.dart';

/// Quick window tiling presets offered inline in decorated titlebars.
enum WindowTilePreset { leftHalf, rightHalf, center, maximize }

/// Computes the target logical window geometry inside [outputRect] for
/// [preset], reserving [topInset] for the top bar and [bottomInset] for a dock
/// or taskbar when provided.
Rect computeWindowTileRect(
  Rect outputRect,
  WindowTilePreset preset, {
  double topInset = 32.0,
  double bottomInset = 0.0,
}) {
  final usableTop = outputRect.top + topInset;
  final usableHeight = math.max(
    180.0,
    outputRect.height - topInset - bottomInset,
  );
  final halfWidth = (outputRect.width / 2.0).floorToDouble();
  return switch (preset) {
    WindowTilePreset.leftHalf => Rect.fromLTWH(
      outputRect.left,
      usableTop,
      halfWidth,
      usableHeight,
    ),
    WindowTilePreset.rightHalf => Rect.fromLTWH(
      outputRect.left + halfWidth,
      usableTop,
      math.max(180.0, outputRect.width - halfWidth),
      usableHeight,
    ),
    WindowTilePreset.center => () {
      final w = math.max(320.0, (outputRect.width * 0.68).roundToDouble());
      final h = math.max(220.0, (usableHeight * 0.74).roundToDouble());
      return Rect.fromLTWH(
        outputRect.left + (outputRect.width - w) / 2.0,
        usableTop + (usableHeight - h) / 2.0,
        w,
        h,
      );
    }(),
    WindowTilePreset.maximize => Rect.fromLTWH(
      outputRect.left,
      usableTop,
      outputRect.width,
      usableHeight,
    ),
  };
}

/// Compact inline tiling strip designed to fit strictly inside a decorated
/// window's titlebar margin (20px tall), so it stays 100% painted and
/// clickable without being occluded by the Wayland client surface.
class WindowFrameQuickTileStrip extends StatelessWidget {
  const WindowFrameQuickTileStrip({
    required this.palette,
    required this.accent,
    required this.maximized,
    required this.onSelect,
    required this.onHoverChanged,
    super.key,
  });

  final KitWindowFramePalette palette;
  final Color accent;
  final bool maximized;
  final ValueChanged<WindowTilePreset> onSelect;
  final ValueChanged<bool> onHoverChanged;

  @override
  Widget build(BuildContext context) {
    final borderColor = Color(palette.borderArgb);
    final bgColor = Color(palette.barArgb);
    final fgColor = Color(palette.textArgb);
    return MouseRegion(
      onEnter: (_) => onHoverChanged(true),
      onExit: (_) => onHoverChanged(false),
      child: Container(
        height: 20,
        padding: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: borderColor, width: 0.8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _TileMiniButton(
              preset: WindowTilePreset.leftHalf,
              semanticLabel: 'Tile Left',
              fg: fgColor,
              accent: accent,
              hoverBg: Color(palette.buttonHoverArgb),
              onTap: () => onSelect(WindowTilePreset.leftHalf),
            ),
            _TileMiniButton(
              preset: WindowTilePreset.rightHalf,
              semanticLabel: 'Tile Right',
              fg: fgColor,
              accent: accent,
              hoverBg: Color(palette.buttonHoverArgb),
              onTap: () => onSelect(WindowTilePreset.rightHalf),
            ),
            _TileMiniButton(
              preset: WindowTilePreset.center,
              semanticLabel: 'Center Window',
              fg: fgColor,
              accent: accent,
              hoverBg: Color(palette.buttonHoverArgb),
              onTap: () => onSelect(WindowTilePreset.center),
            ),
            _TileMiniButton(
              preset: WindowTilePreset.maximize,
              semanticLabel: maximized ? 'Restore' : 'Fill Screen',
              fg: fgColor,
              accent: accent,
              hoverBg: Color(palette.buttonHoverArgb),
              onTap: () => onSelect(WindowTilePreset.maximize),
            ),
          ],
        ),
      ),
    );
  }
}

class _TileMiniButton extends StatefulWidget {
  const _TileMiniButton({
    required this.preset,
    required this.semanticLabel,
    required this.fg,
    required this.accent,
    required this.hoverBg,
    required this.onTap,
  });

  final WindowTilePreset preset;
  final String semanticLabel;
  final Color fg;
  final Color accent;
  final Color hoverBg;
  final VoidCallback onTap;

  @override
  State<_TileMiniButton> createState() => _TileMiniButtonState();
}

class _TileMiniButtonState extends State<_TileMiniButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            width: 20,
            height: 16,
            margin: const EdgeInsets.symmetric(horizontal: 1),
            decoration: BoxDecoration(
              color: _hovered ? widget.hoverBg : const Color(0x00000000),
              borderRadius: BorderRadius.circular(4),
            ),
            child: CustomPaint(
              painter: _TileGlyphPainter(
                preset: widget.preset,
                frameColor: widget.fg.withValues(alpha: _hovered ? 0.95 : 0.72),
                fillColor: _hovered
                    ? widget.accent
                    : widget.fg.withValues(alpha: 0.48),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TileGlyphPainter extends CustomPainter {
  const _TileGlyphPainter({
    required this.preset,
    required this.frameColor,
    required this.fillColor,
  });

  final WindowTilePreset preset;
  final Color frameColor;
  final Color fillColor;

  @override
  void paint(Canvas canvas, Size size) {
    final outer = Rect.fromLTWH(3, 3, size.width - 6, size.height - 6);
    final framePaint = Paint()
      ..color = frameColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    final fillPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;
    canvas.drawRRect(
      RRect.fromRectAndRadius(outer, const Radius.circular(1.8)),
      framePaint,
    );
    final inner = outer.deflate(1.6);
    final halfW = inner.width / 2.0;
    final fillRect = switch (preset) {
      WindowTilePreset.leftHalf => Rect.fromLTWH(
        inner.left,
        inner.top,
        math.max(1.0, halfW - 0.6),
        inner.height,
      ),
      WindowTilePreset.rightHalf => Rect.fromLTWH(
        inner.left + halfW + 0.6,
        inner.top,
        math.max(1.0, halfW - 0.6),
        inner.height,
      ),
      WindowTilePreset.center => inner.deflate(1.8),
      WindowTilePreset.maximize => inner,
    };
    canvas.drawRRect(
      RRect.fromRectAndRadius(fillRect, const Radius.circular(1.0)),
      fillPaint,
    );
  }

  @override
  bool shouldRepaint(_TileGlyphPainter old) =>
      old.preset != preset ||
      old.frameColor != frameColor ||
      old.fillColor != fillColor;
}
