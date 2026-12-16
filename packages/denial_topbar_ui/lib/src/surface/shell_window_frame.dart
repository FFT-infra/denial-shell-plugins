import 'dart:async';

import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/kit_window_frame_spec.dart';
import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/rendering.dart' show ShellMouseCursors;
import 'package:denial_flutter_sdk/state.dart'
    show denialBridgeProvider, displayLayoutProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_flutter_sdk/window_frames.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'shell_window_frame_tiling.dart';

/// Persona-adaptive decorated window frame implementing Denial's
/// `ShellWindowFrame` contract.
///
/// Reacts live to [kitStyle] changes so switching between macOS, Windows 11,
/// and Omarchy transforms every decorated window's titlebar, button placement,
/// and border accent without restarting the compositor.
class ShellPersonaWindowFrame extends ConsumerStatefulWidget {
  const ShellPersonaWindowFrame({required this.frame, super.key});

  final ShellWindowFrameContext frame;

  @override
  ConsumerState<ShellPersonaWindowFrame> createState() =>
      _ShellPersonaWindowFrameState();
}

class _ShellPersonaWindowFrameState
    extends ConsumerState<ShellPersonaWindowFrame> {
  static const double _resizeBand = 4.0;
  static const double _resizeCorner = 10.0;

  final KitDoubleClickTracker _clicks = KitDoubleClickTracker();
  bool _trafficGroupHovered = false;
  bool _tileStripOpen = false;
  bool _zoomHovered = false;
  bool _tileStripHovered = false;
  Timer? _tileOpenTimer;
  Timer? _tileCloseTimer;

  @override
  void initState() {
    super.initState();
    kitStyle.addListener(_onStyleChanged);
  }

  @override
  void dispose() {
    _tileOpenTimer?.cancel();
    _tileCloseTimer?.cancel();
    kitStyle.removeListener(_onStyleChanged);
    super.dispose();
  }

  void _onStyleChanged() {
    if (mounted) setState(() {});
  }

  void _onZoomHoverChanged(bool hovered) {
    _zoomHovered = hovered;
    if (hovered) {
      _tileCloseTimer?.cancel();
      if (_tileStripOpen) return;
      _tileOpenTimer?.cancel();
      _tileOpenTimer = Timer(const Duration(milliseconds: 320), () {
        if (!mounted || !_zoomHovered) return;
        setState(() => _tileStripOpen = true);
      });
    } else {
      _tileOpenTimer?.cancel();
      _scheduleTileStripClose();
    }
  }

  void _onTileStripHoverChanged(bool hovered) {
    _tileStripHovered = hovered;
    if (hovered) {
      _tileCloseTimer?.cancel();
    } else {
      _scheduleTileStripClose();
    }
  }

  void _scheduleTileStripClose() {
    _tileCloseTimer?.cancel();
    _tileCloseTimer = Timer(const Duration(milliseconds: 240), () {
      if (!mounted || _zoomHovered || _tileStripHovered) return;
      if (_tileStripOpen) setState(() => _tileStripOpen = false);
    });
  }

  void _toggleTileStripImmediate() {
    _tileOpenTimer?.cancel();
    _tileCloseTimer?.cancel();
    setState(() => _tileStripOpen = !_tileStripOpen);
  }

  Rect _resolveOutputRect() {
    final layout = ref.read(displayLayoutProvider);
    if (layout != null && layout.outputs.isNotEmpty) {
      for (final out in layout.outputs) {
        if (out.monitorId == _window.monitorId) return out.logicalRect;
      }
      return layout.mainOutput?.logicalRect ?? layout.outputs.first.logicalRect;
    }
    return const Rect.fromLTWH(0, 0, 1920, 1080);
  }

  void _placeTile(WindowTilePreset preset) {
    if (!widget.frame.interactive) return;
    setState(() => _tileStripOpen = false);
    if (preset == WindowTilePreset.maximize) {
      _toggleMaximized();
      return;
    }
    final rect = computeWindowTileRect(_resolveOutputRect(), preset);
    unawaited(_bridge.placeWindow(_window, DenialWindowPlace.free(rect)));
  }

  DenialBridge get _bridge => ref.read(denialBridgeProvider);
  DenialWindow get _window => widget.frame.window;

  void _toggleMaximized() {
    if (!widget.frame.interactive) return;
    unawaited(
      _bridge.placeWindow(
        _window,
        widget.frame.maximized
            ? const DenialWindowPlace.restore()
            : const DenialWindowPlace.maximized(),
      ),
    );
  }

  void _onTitlePointerDown(PointerDownEvent event) {
    if (!widget.frame.interactive) return;
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons != kPrimaryMouseButton) {
      return;
    }
    if (_clicks.press(event.timeStamp, event.position.dx, event.position.dy)) {
      _toggleMaximized();
      return;
    }
    _bridge.beginWindowMove(_window);
  }

  @override
  Widget build(BuildContext context) {
    final frame = widget.frame;
    final margins = frame.margins;
    final theme = context.shellTheme;
    final style = kitStyle.value;
    final frameStyle = resolveKitWindowFrameStyle(style.archetype);
    final accent = style.accent(theme);
    final palette = KitWindowFramePalette.resolve(
      style: frameStyle,
      dark: theme.brightness == Brightness.dark,
      active: frame.active,
      accentArgb: accent.toARGB32(),
    );
    final title = _window.title.trim().isEmpty
        ? _window.appId
        : _window.title.trim();
    final topBorder = margins.left;
    final barHeight = (margins.top - topBorder).clamp(0.0, double.infinity);
    final borderColor = Color(palette.borderArgb);

    Widget edge({
      double? left,
      double? top,
      double? right,
      double? bottom,
      double? width,
      double? height,
    }) => Positioned(
      left: left,
      top: top,
      right: right,
      bottom: bottom,
      width: width,
      height: height,
      child: ColoredBox(color: borderColor),
    );

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        if (topBorder > 0.0)
          edge(left: 0.0, top: 0.0, right: 0.0, height: topBorder),
        if (margins.left > 0.0)
          edge(left: 0.0, top: 0.0, bottom: 0.0, width: margins.left),
        if (margins.right > 0.0)
          edge(top: 0.0, right: 0.0, bottom: 0.0, width: margins.right),
        if (margins.bottom > 0.0)
          edge(left: 0.0, right: 0.0, bottom: 0.0, height: margins.bottom),
        Positioned(
          left: margins.left,
          top: topBorder,
          right: margins.right,
          height: barHeight,
          child: ColoredBox(
            color: Color(palette.barArgb),
            child: switch (frameStyle) {
              KitWindowFrameStyle.macos => _buildMacTitleBar(
                context,
                frame: frame,
                title: title,
                palette: palette,
                accent: accent,
              ),
              KitWindowFrameStyle.windows => _buildWindowsTitleBar(
                context,
                frame: frame,
                title: title,
                palette: palette,
                accent: accent,
              ),
              KitWindowFrameStyle.omarchy => _buildOmarchyTitleBar(
                context,
                frame: frame,
                title: title,
                palette: palette,
                accent: accent,
              ),
            },
          ),
        ),
        if (frame.interactive && !frame.maximized) ..._resizeZones(margins),
      ],
    );
  }

  Widget _buildMacTitleBar(
    BuildContext context, {
    required ShellWindowFrameContext frame,
    required String title,
    required KitWindowFramePalette palette,
    required Color accent,
  }) {
    final showGlyphs = frame.interactive && _trafficGroupHovered;
    final trafficRow = MouseRegion(
      onEnter: frame.interactive
          ? (_) => setState(() => _trafficGroupHovered = true)
          : null,
      onExit: frame.interactive
          ? (_) => setState(() => _trafficGroupHovered = false)
          : null,
      child: Padding(
        padding: const EdgeInsets.only(left: 12, right: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _TrafficLightButton(
              color: Color(palette.trafficCloseArgb),
              glyphColor: Color(palette.trafficGlyphArgb),
              glyph: _CaptionGlyph.close,
              showGlyph: showGlyphs,
              interactive: frame.interactive,
              semanticLabel: 'Close',
              onPressed: () => _bridge.closeWindow(_window),
            ),
            const SizedBox(width: 8),
            _TrafficLightButton(
              color: Color(palette.trafficMinimizeArgb),
              glyphColor: Color(palette.trafficGlyphArgb),
              glyph: _CaptionGlyph.minimize,
              showGlyph: showGlyphs,
              interactive: frame.interactive,
              semanticLabel: 'Minimize',
              onPressed: () => _bridge.minimizeWindow(_window),
            ),
            const SizedBox(width: 8),
            _TrafficLightButton(
              color: Color(palette.trafficZoomArgb),
              glyphColor: Color(palette.trafficGlyphArgb),
              glyph: frame.maximized
                  ? _CaptionGlyph.restore
                  : _CaptionGlyph.maximize,
              showGlyph: showGlyphs,
              interactive: frame.interactive,
              semanticLabel: frame.maximized ? 'Restore' : 'Zoom',
              onPressed: _toggleMaximized,
              onHoverChanged: frame.interactive ? _onZoomHoverChanged : null,
              onSecondaryPressed:
                  frame.interactive ? _toggleTileStripImmediate : null,
            ),
            if (frame.interactive && _tileStripOpen) ...<Widget>[
              const SizedBox(width: 8),
              WindowFrameQuickTileStrip(
                palette: palette,
                accent: accent,
                maximized: frame.maximized,
                onSelect: _placeTile,
                onHoverChanged: _onTileStripHoverChanged,
              ),
            ],
          ],
        ),
      ),
    );

    return Stack(
      alignment: Alignment.center,
      children: <Widget>[
        Positioned.fill(
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onTitlePointerDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 84),
              child: Center(
                child: Text(
                  title,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: KitTypography.caption.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: Color(palette.textArgb),
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ),
          ),
        ),
        Align(alignment: Alignment.centerLeft, child: trafficRow),
      ],
    );
  }

  Widget _buildWindowsTitleBar(
    BuildContext context, {
    required ShellWindowFrameContext frame,
    required String title,
    required KitWindowFramePalette palette,
    required Color accent,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onTitlePointerDown,
            child: Row(
              children: <Widget>[
                const SizedBox(width: 11),
                SizedBox.square(
                  dimension: 16,
                  child: frame.services.buildApplicationIcon(
                    context,
                    _window.appId,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: KitTypography.caption.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w400,
                      color: Color(palette.textArgb),
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ),
        ),
        if (frame.interactive && _tileStripOpen)
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 6),
              child: WindowFrameQuickTileStrip(
                palette: palette,
                accent: accent,
                maximized: frame.maximized,
                onSelect: _placeTile,
                onHoverChanged: _onTileStripHoverChanged,
              ),
            ),
          ),
        _CaptionButton(
          glyph: _CaptionGlyph.minimize,
          palette: palette,
          width: 46,
          interactive: frame.interactive,
          semanticLabel: 'Minimize',
          onPressed: () => _bridge.minimizeWindow(_window),
        ),
        _CaptionButton(
          glyph: frame.maximized
              ? _CaptionGlyph.restore
              : _CaptionGlyph.maximize,
          palette: palette,
          width: 46,
          interactive: frame.interactive,
          semanticLabel: frame.maximized ? 'Restore' : 'Maximize',
          onPressed: _toggleMaximized,
          onHoverChanged: frame.interactive ? _onZoomHoverChanged : null,
          onSecondaryPressed:
              frame.interactive ? _toggleTileStripImmediate : null,
        ),
        _CaptionButton(
          glyph: _CaptionGlyph.close,
          palette: palette,
          width: 46,
          isClose: true,
          interactive: frame.interactive,
          semanticLabel: 'Close',
          onPressed: () => _bridge.closeWindow(_window),
        ),
      ],
    );
  }

  Widget _buildOmarchyTitleBar(
    BuildContext context, {
    required ShellWindowFrameContext frame,
    required String title,
    required KitWindowFramePalette palette,
    required Color accent,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (frame.active)
          ColoredBox(color: accent, child: const SizedBox(width: 3)),
        Expanded(
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onTitlePointerDown,
            child: Row(
              children: <Widget>[
                const SizedBox(width: 10),
                SizedBox.square(
                  dimension: 15,
                  child: frame.services.buildApplicationIcon(
                    context,
                    _window.appId,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: KitTypography.caption.copyWith(
                      fontSize: 12,
                      fontWeight: frame.active
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: Color(palette.textArgb),
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ),
        ),
        _CaptionButton(
          glyph: _CaptionGlyph.minimize,
          palette: palette,
          width: 34,
          interactive: frame.interactive,
          semanticLabel: 'Minimize',
          onPressed: () => _bridge.minimizeWindow(_window),
        ),
        _CaptionButton(
          glyph: frame.maximized
              ? _CaptionGlyph.restore
              : _CaptionGlyph.maximize,
          palette: palette,
          width: 34,
          interactive: frame.interactive,
          semanticLabel: frame.maximized ? 'Restore' : 'Maximize',
          onPressed: _toggleMaximized,
        ),
        _CaptionButton(
          glyph: _CaptionGlyph.close,
          palette: palette,
          width: 34,
          isClose: true,
          interactive: frame.interactive,
          semanticLabel: 'Close',
          onPressed: () => _bridge.closeWindow(_window),
        ),
      ],
    );
  }

  List<Widget> _resizeZones(DenialWindowFrameMargins margins) => <Widget>[
    _FrameResizeZone(
      window: _window,
      edge: DenialWindowResizeEdge.top,
      left: 0.0,
      top: 0.0,
      right: 0.0,
      height: _resizeBand,
    ),
    if (margins.bottom > 0.0)
      _FrameResizeZone(
        window: _window,
        edge: DenialWindowResizeEdge.bottom,
        left: 0.0,
        right: 0.0,
        bottom: 0.0,
        height: margins.bottom,
      ),
    if (margins.left > 0.0)
      _FrameResizeZone(
        window: _window,
        edge: DenialWindowResizeEdge.left,
        left: 0.0,
        top: 0.0,
        bottom: 0.0,
        width: margins.left,
      ),
    if (margins.right > 0.0)
      _FrameResizeZone(
        window: _window,
        edge: DenialWindowResizeEdge.right,
        top: 0.0,
        right: 0.0,
        bottom: 0.0,
        width: margins.right,
      ),
    _FrameResizeZone(
      window: _window,
      edge: DenialWindowResizeEdge.topLeft,
      left: 0.0,
      top: 0.0,
      width: _resizeCorner,
      height: _resizeCorner,
    ),
    _FrameResizeZone(
      window: _window,
      edge: DenialWindowResizeEdge.topRight,
      top: 0.0,
      right: 0.0,
      width: _resizeCorner,
      height: _resizeCorner,
    ),
    if (margins.bottom > 0.0 && margins.left > 0.0)
      _FrameResizeZone(
        window: _window,
        edge: DenialWindowResizeEdge.bottomLeft,
        left: 0.0,
        bottom: 0.0,
        width: _resizeCorner,
        height: _resizeCorner,
      ),
    if (margins.bottom > 0.0 && margins.right > 0.0)
      _FrameResizeZone(
        window: _window,
        edge: DenialWindowResizeEdge.bottomRight,
        right: 0.0,
        bottom: 0.0,
        width: _resizeCorner,
        height: _resizeCorner,
      ),
  ];
}

/// Invisible resize band surrounding a decorated window, built only when the
/// window rests with non-zero reach.
class ShellPersonaFrameReach extends StatelessWidget {
  const ShellPersonaFrameReach({required this.frame, super.key});

  static const double _corner = 20.0;
  final ShellWindowFrameContext frame;

  @override
  Widget build(BuildContext context) {
    final window = frame.window;
    final reach = frame.reach;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        if (reach.top > 0.0)
          _FrameResizeZone(
            window: window,
            edge: DenialWindowResizeEdge.top,
            left: 0.0,
            top: 0.0,
            right: 0.0,
            height: reach.top,
          ),
        if (reach.bottom > 0.0)
          _FrameResizeZone(
            window: window,
            edge: DenialWindowResizeEdge.bottom,
            left: 0.0,
            right: 0.0,
            bottom: 0.0,
            height: reach.bottom,
          ),
        if (reach.left > 0.0)
          _FrameResizeZone(
            window: window,
            edge: DenialWindowResizeEdge.left,
            left: 0.0,
            top: 0.0,
            bottom: 0.0,
            width: reach.left,
          ),
        if (reach.right > 0.0)
          _FrameResizeZone(
            window: window,
            edge: DenialWindowResizeEdge.right,
            top: 0.0,
            right: 0.0,
            bottom: 0.0,
            width: reach.right,
          ),
        _FrameResizeZone(
          window: window,
          edge: DenialWindowResizeEdge.topLeft,
          left: 0.0,
          top: 0.0,
          width: reach.left + _corner,
          height: reach.top + _corner,
        ),
        _FrameResizeZone(
          window: window,
          edge: DenialWindowResizeEdge.topRight,
          top: 0.0,
          right: 0.0,
          width: reach.right + _corner,
          height: reach.top + _corner,
        ),
        _FrameResizeZone(
          window: window,
          edge: DenialWindowResizeEdge.bottomLeft,
          left: 0.0,
          bottom: 0.0,
          width: reach.left + _corner,
          height: reach.bottom + _corner,
        ),
        _FrameResizeZone(
          window: window,
          edge: DenialWindowResizeEdge.bottomRight,
          right: 0.0,
          bottom: 0.0,
          width: reach.right + _corner,
          height: reach.bottom + _corner,
        ),
      ],
    );
  }
}

class _FrameResizeZone extends ConsumerWidget {
  const _FrameResizeZone({
    required this.window,
    required this.edge,
    this.left,
    this.top,
    this.right,
    this.bottom,
    this.width,
    this.height,
  });

  final DenialWindow window;
  final DenialWindowResizeEdge edge;
  final double? left;
  final double? top;
  final double? right;
  final double? bottom;
  final double? width;
  final double? height;

  MouseCursor get _cursor => switch (edge) {
    DenialWindowResizeEdge.top ||
    DenialWindowResizeEdge.bottom => ShellMouseCursors.verticalResize,
    DenialWindowResizeEdge.left ||
    DenialWindowResizeEdge.right => ShellMouseCursors.horizontalResize,
    DenialWindowResizeEdge.topLeft ||
    DenialWindowResizeEdge.bottomRight => ShellMouseCursors.diagonalNwSeResize,
    DenialWindowResizeEdge.topRight ||
    DenialWindowResizeEdge.bottomLeft => ShellMouseCursors.diagonalNeSwResize,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Positioned(
      left: left,
      top: top,
      right: right,
      bottom: bottom,
      width: width,
      height: height,
      child: MouseRegion(
        cursor: _cursor,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (event) {
            if (event.kind == PointerDeviceKind.mouse &&
                event.buttons != kPrimaryMouseButton) {
              return;
            }
            ref.read(denialBridgeProvider).beginWindowResize(window, edge);
          },
        ),
      ),
    );
  }
}

enum _CaptionGlyph { minimize, maximize, restore, close }

class _TrafficLightButton extends StatelessWidget {
  const _TrafficLightButton({
    required this.color,
    required this.glyphColor,
    required this.glyph,
    required this.showGlyph,
    required this.interactive,
    required this.semanticLabel,
    required this.onPressed,
    this.onHoverChanged,
    this.onSecondaryPressed,
  });

  final Color color;
  final Color glyphColor;
  final _CaptionGlyph glyph;
  final bool showGlyph;
  final bool interactive;
  final String semanticLabel;
  final VoidCallback onPressed;
  final ValueChanged<bool>? onHoverChanged;
  final VoidCallback? onSecondaryPressed;

  @override
  Widget build(BuildContext context) {
    Widget btn = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: interactive ? onPressed : null,
      onSecondaryTap: interactive ? onSecondaryPressed : null,
      child: SizedBox(
        width: 14,
        height: 22,
        child: Center(
          child: Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(
                color: const Color(0x26000000),
                width: 0.5,
              ),
            ),
            child: showGlyph
                ? CustomPaint(
                    painter: _CaptionGlyphPainter(
                      glyph: glyph,
                      color: glyphColor,
                      compact: true,
                    ),
                  )
                : null,
          ),
        ),
      ),
    );
    if (onHoverChanged != null) {
      btn = MouseRegion(
        onEnter: (_) => onHoverChanged!(true),
        onExit: (_) => onHoverChanged!(false),
        child: btn,
      );
    }
    return Semantics(button: true, label: semanticLabel, child: btn);
  }
}

class _CaptionButton extends StatefulWidget {
  const _CaptionButton({
    required this.glyph,
    required this.palette,
    required this.width,
    required this.interactive,
    required this.semanticLabel,
    required this.onPressed,
    this.onHoverChanged,
    this.onSecondaryPressed,
    this.isClose = false,
  });

  final _CaptionGlyph glyph;
  final KitWindowFramePalette palette;
  final double width;
  final bool interactive;
  final String semanticLabel;
  final VoidCallback onPressed;
  final ValueChanged<bool>? onHoverChanged;
  final VoidCallback? onSecondaryPressed;
  final bool isClose;

  @override
  State<_CaptionButton> createState() => _CaptionButtonState();
}

class _CaptionButtonState extends State<_CaptionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final activeHover = widget.interactive && _hovered;
    final bg = activeHover
        ? Color(
            widget.isClose
                ? widget.palette.closeHoverBgArgb
                : widget.palette.buttonHoverArgb,
          )
        : const Color(0x00000000);
    final fg = activeHover && widget.isClose
        ? Color(widget.palette.closeHoverFgArgb)
        : Color(widget.palette.textArgb);

    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: MouseRegion(
        onEnter: widget.interactive
            ? (_) {
                setState(() => _hovered = true);
                widget.onHoverChanged?.call(true);
              }
            : null,
        onExit: widget.interactive
            ? (_) {
                setState(() => _hovered = false);
                widget.onHoverChanged?.call(false);
              }
            : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.interactive ? widget.onPressed : null,
          onSecondaryTap: widget.interactive ? widget.onSecondaryPressed : null,
          child: ColoredBox(
            color: bg,
            child: SizedBox(
              width: widget.width,
              child: Center(
                child: SizedBox.square(
                  dimension: 11,
                  child: CustomPaint(
                    painter: _CaptionGlyphPainter(
                      glyph: widget.glyph,
                      color: fg,
                      compact: false,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CaptionGlyphPainter extends CustomPainter {
  const _CaptionGlyphPainter({
    required this.glyph,
    required this.color,
    required this.compact,
  });

  final _CaptionGlyph glyph;
  final Color color;
  final bool compact;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = compact ? 1.15 : 1.1
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final pad = compact ? 3.2 : 0.8;
    final rect = Rect.fromLTRB(pad, pad, size.width - pad, size.height - pad);
    switch (glyph) {
      case _CaptionGlyph.minimize:
        final y = size.height / 2;
        canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), paint);
      case _CaptionGlyph.maximize:
        if (compact) {
          final cx = size.width / 2;
          final cy = size.height / 2;
          canvas.drawLine(Offset(rect.left, cy), Offset(rect.right, cy), paint);
          canvas.drawLine(Offset(cx, rect.top), Offset(cx, rect.bottom), paint);
        } else {
          canvas.drawRect(rect, paint);
        }
      case _CaptionGlyph.restore:
        final front = Rect.fromLTRB(
          rect.left,
          rect.top + 2,
          rect.right - 2,
          rect.bottom,
        );
        canvas.drawRect(front, paint);
        final path = Path()
          ..moveTo(rect.left + 2, rect.top + 2)
          ..lineTo(rect.left + 2, rect.top)
          ..lineTo(rect.right, rect.top)
          ..lineTo(rect.right, rect.bottom - 2)
          ..lineTo(rect.right - 2, rect.bottom - 2);
        canvas.drawPath(path, paint);
      case _CaptionGlyph.close:
        canvas.drawLine(rect.topLeft, rect.bottomRight, paint);
        canvas.drawLine(rect.topRight, rect.bottomLeft, paint);
    }
  }

  @override
  bool shouldRepaint(_CaptionGlyphPainter oldDelegate) =>
      oldDelegate.glyph != glyph ||
      oldDelegate.color != color ||
      oldDelegate.compact != compact;
}
