import 'dart:async';
import 'dart:io' show File;
import 'dart:math' as math;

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

/// Unified data-driven decorated window frame implementing Denial's
/// `ShellWindowFrame` contract.
///
/// Renders exclusively from [KitStyle.effectiveWindowFrame] ([KitWindowFrameSpec])
/// with zero preset/archetype branching, supporting solid fills, multi-stop
/// gradients, Aero translucent gloss glass, 3D bevels, 9-slice bitmap skins,
/// and arbitrary caption button placement/styles.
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
  bool _buttonGroupHovered = false;
  bool _tileStripOpen = false;
  bool _zoomHovered = false;
  bool _tileStripHovered = false;
  Timer? _tileOpenTimer;
  Timer? _tileCloseTimer;

  @override
  void initState() {
    super.initState();
    kitStyle.addListener(_onStyleChanged);
    kitWindowFrameOverride.addListener(_onStyleChanged);
  }

  @override
  void dispose() {
    _tileOpenTimer?.cancel();
    _tileCloseTimer?.cancel();
    kitStyle.removeListener(_onStyleChanged);
    kitWindowFrameOverride.removeListener(_onStyleChanged);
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

  Rect _resolveWorkAreaRect() {
    final layout = ref.read(displayLayoutProvider);
    if (layout != null && layout.outputs.isNotEmpty) {
      for (final out in layout.outputs) {
        if (out.monitorId == _window.monitorId) return layout.workAreaOf(out);
      }
      final main = layout.mainOutput ?? layout.outputs.first;
      return layout.workAreaOf(main);
    }
    return const Rect.fromLTWH(0, 32, 1920, 1048);
  }

  void _placeTile(WindowTilePreset preset) {
    if (!widget.frame.interactive) return;
    setState(() => _tileStripOpen = false);
    if (preset == WindowTilePreset.maximize) {
      _toggleMaximized();
      return;
    }
    final rect = computeWindowTileRect(
      _resolveWorkAreaRect(),
      preset,
      topInset: 0.0,
      bottomInset: 0.0,
    );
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
    final spec = style.effectiveWindowFrame;
    final accent = style.accent(theme);
    final palette = spec.resolvePalette(
      dark: theme.brightness == Brightness.dark,
      active: frame.active,
      accentArgb: accent.toARGB32(),
    );
    final title = _window.title.trim().isEmpty
        ? _window.appId
        : _window.title.trim();
    final topBorder = frame.maximized
        ? 0.0
        : math.min(
            margins.top,
            margins.left > 0.0 ? spec.borderTop : 0.0,
          );
    final barHeight = (margins.top - topBorder).clamp(0.0, double.infinity);

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        ..._buildFrameEdges(
          margins: margins,
          topBorder: topBorder,
          spec: spec,
          palette: palette,
          maximized: frame.maximized,
        ),
        if (barHeight > 0.5)
          Positioned(
            left: margins.left,
            top: topBorder,
            right: margins.right,
            height: barHeight,
            child: _buildTitleBarShell(
              context,
              frame: frame,
              spec: spec,
              palette: palette,
              accent: accent,
              title: title,
            ),
          ),
        if (frame.interactive && !frame.maximized) ..._resizeZones(margins),
      ],
    );
  }

  List<Widget> _buildFrameEdges({
    required DenialWindowFrameMargins margins,
    required double topBorder,
    required KitWindowFrameSpec spec,
    required KitWindowFramePalette palette,
    required bool maximized,
  }) {
    final borderColor = Color(palette.borderArgb);
    final innerColor = palette.innerBorderArgb != null
        ? Color(palette.innerBorderArgb!)
        : null;
    final outerColor = palette.outerBorderArgb != null
        ? Color(palette.outerBorderArgb!)
        : null;
    final isAero = spec.material == KitWindowFrameMaterial.aeroGlass;
    final topRadius = maximized ? 0.0 : spec.cornerRadiusTop;
    final bottomRadius = maximized ? 0.0 : spec.cornerRadiusBottom;

    Widget buildEdge({
      double? left,
      double? top,
      double? right,
      double? bottom,
      double? width,
      double? height,
      BorderRadius? radius,
    }) => Positioned(
      left: left,
      top: top,
      right: right,
      bottom: bottom,
      width: width,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: borderColor,
          borderRadius: radius,
        ),
      ),
    );

    final edges = <Widget>[
      if (palette.borderGradient != null &&
          palette.borderGradient!.colors.length >= 2 &&
          !maximized)
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _GradientFrameBorderPainter(
                gradient: palette.borderGradient!,
                left: margins.left,
                top: topBorder > 0.0 ? topBorder : margins.left,
                right: margins.right,
                bottom: margins.bottom,
                topRadius: topRadius,
                bottomRadius: bottomRadius,
              ),
            ),
          ),
        )
      else ...<Widget>[
        if (topBorder > 0.0)
          buildEdge(
            left: 0.0,
            top: 0.0,
            right: 0.0,
            height: topBorder,
            radius: topRadius > 0.0
                ? BorderRadius.vertical(top: Radius.circular(topRadius))
                : null,
          ),
        if (margins.left > 0.0)
          buildEdge(left: 0.0, top: topBorder, bottom: 0.0, width: margins.left),
        if (margins.right > 0.0)
          buildEdge(
            top: topBorder,
            right: 0.0,
            bottom: 0.0,
            width: margins.right,
          ),
        if (margins.bottom > 0.0)
          buildEdge(
            left: 0.0,
            right: 0.0,
            bottom: 0.0,
            height: margins.bottom,
            radius: bottomRadius > 0.0
                ? BorderRadius.vertical(bottom: Radius.circular(bottomRadius))
                : null,
          ),
      ],
    ];

    if (!maximized && (outerColor != null || innerColor != null || isAero)) {
      final frameRadius = BorderRadius.vertical(
        top: Radius.circular(topRadius),
        bottom: Radius.circular(bottomRadius),
      );
      if (outerColor != null) {
        edges.add(
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: frameRadius,
                  border: Border.all(color: outerColor, width: 1.0),
                ),
              ),
            ),
          ),
        );
      }
      if (innerColor != null && margins.left >= 2.0) {
        edges.add(
          Positioned.fill(
            left: 1.0,
            top: 1.0,
            right: 1.0,
            bottom: 1.0,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(math.max(0.0, topRadius - 1.0)),
                    bottom: Radius.circular(math.max(0.0, bottomRadius - 1.0)),
                  ),
                  border: Border.all(color: innerColor, width: 1.0),
                ),
              ),
            ),
          ),
        );
      }
    }
    return edges;
  }

  Widget _buildTitleBarShell(
    BuildContext context, {
    required ShellWindowFrameContext frame,
    required KitWindowFrameSpec spec,
    required KitWindowFramePalette palette,
    required Color accent,
    required String title,
  }) {
    final topRadius = frame.maximized
        ? 0.0
        : math.max(0.0, spec.cornerRadiusTop - spec.borderTop);
    final decoration = _buildBarDecoration(spec, palette, topRadius);
    final content = _buildTitleBarContent(
      context,
      frame: frame,
      spec: spec,
      palette: palette,
      accent: accent,
      title: title,
    );

    final Widget? nineSliceBg = _buildNineSliceBackground(spec);
    final bool paintAeroGloss =
        spec.material == KitWindowFrameMaterial.aeroGlass &&
        palette.aeroGlossOpacity > 0.005;

    if (nineSliceBg == null && !paintAeroGloss) {
      return DecoratedBox(decoration: decoration, child: content);
    }

    return ClipRRect(
      borderRadius: BorderRadius.vertical(top: Radius.circular(topRadius)),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          DecoratedBox(decoration: decoration),
          if (nineSliceBg != null) Positioned.fill(child: nineSliceBg),
          if (paintAeroGloss)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _AeroTitleGlossPainter(
                    opacity: palette.aeroGlossOpacity,
                    active: frame.active,
                  ),
                ),
              ),
            ),
          content,
        ],
      ),
    );
  }

  Widget? _buildNineSliceBackground(KitWindowFrameSpec spec) {
    if (spec.nineSliceImage.isEmpty) return null;
    final file = File(spec.nineSliceImage);
    if (!file.existsSync()) return null;
    final insets = spec.nineSliceInsets;
    if (insets.length == 4) {
      return Image.file(
        file,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.medium,
        centerSlice: Rect.fromLTRB(insets[0], insets[1], insets[2], insets[3]),
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      );
    }
    return Image.file(
      file,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
  }

  BoxDecoration _buildBarDecoration(
    KitWindowFrameSpec spec,
    KitWindowFramePalette palette,
    double topRadius,
  ) {
    LinearGradient? gradient;
    final g = palette.barGradient;
    if (g != null && g.colors.length >= 2) {
      final rad = g.angleDeg * math.pi / 180.0;
      final dx = math.cos(rad);
      final dy = math.sin(rad);
      gradient = LinearGradient(
        begin: Alignment(-dx, -dy),
        end: Alignment(dx, dy),
        colors: <Color>[for (final c in g.colors) Color(c)],
        stops: g.stops,
      );
    }
    return BoxDecoration(
      color: gradient == null ? Color(palette.barArgb) : null,
      gradient: gradient,
      borderRadius: topRadius > 0.0
          ? BorderRadius.vertical(top: Radius.circular(topRadius))
          : null,
    );
  }

  Widget _buildTitleBarContent(
    BuildContext context, {
    required ShellWindowFrameContext frame,
    required KitWindowFrameSpec spec,
    required KitWindowFramePalette palette,
    required Color accent,
    required String title,
  }) {
    final buttons = _buildCaptionButtonCluster(
      frame: frame,
      spec: spec,
      palette: palette,
      accent: accent,
    );
    final titleTextStyle = _resolveTitleTextStyle(spec, palette, frame.active);
    final titleWidget = Text(
      title,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: titleTextStyle,
    );

    if (spec.titleAlign == KitWindowTitleAlign.center) {
      final clusterSpan = _estimateButtonClusterWidth(spec) + 18.0;
      return Stack(
        alignment: Alignment.center,
        children: <Widget>[
          if (frame.active && spec.activeAccentStripWidth > 0.0)
            Align(
              alignment: Alignment.centerLeft,
              child: ColoredBox(
                color: accent,
                child: SizedBox(
                  width: spec.activeAccentStripWidth,
                  height: double.infinity,
                ),
              ),
            ),
          Positioned.fill(
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onTitlePointerDown,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: clusterSpan),
                child: Center(
                  child: spec.showAppIcon
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            SizedBox.square(
                              dimension: spec.appIconSize,
                              child: frame.services.buildApplicationIcon(
                                context,
                                _window.appId,
                              ),
                            ),
                            const SizedBox(width: 7),
                            Flexible(child: titleWidget),
                          ],
                        )
                      : titleWidget,
                ),
              ),
            ),
          ),
          Align(
            alignment: spec.buttonSide == KitWindowCaptionSide.left
                ? (spec.buttonTopAnchored
                      ? Alignment.topLeft
                      : Alignment.centerLeft)
                : (spec.buttonTopAnchored
                      ? Alignment.topRight
                      : Alignment.centerRight),
            child: buttons,
          ),
        ],
      );
    }

    final dragTitle = Expanded(
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _onTitlePointerDown,
        child: Row(
          mainAxisAlignment: spec.titleAlign == KitWindowTitleAlign.right
              ? MainAxisAlignment.end
              : MainAxisAlignment.start,
          children: <Widget>[
            const SizedBox(width: 10),
            if (spec.showAppIcon) ...<Widget>[
              SizedBox.square(
                dimension: spec.appIconSize,
                child: frame.services.buildApplicationIcon(
                  context,
                  _window.appId,
                ),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Align(
                alignment: spec.titleAlign == KitWindowTitleAlign.right
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: titleWidget,
              ),
            ),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );

    final quickTile = frame.interactive && _tileStripOpen
        ? Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: WindowFrameQuickTileStrip(
                palette: palette,
                accent: accent,
                maximized: frame.maximized,
                onSelect: _placeTile,
                onHoverChanged: _onTileStripHoverChanged,
              ),
            ),
          )
        : null;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (frame.active && spec.activeAccentStripWidth > 0.0)
          ColoredBox(
            color: accent,
            child: SizedBox(width: spec.activeAccentStripWidth),
          ),
        if (spec.buttonSide == KitWindowCaptionSide.left) ...<Widget>[
          buttons,
          if (quickTile != null) quickTile,
          dragTitle,
        ] else ...<Widget>[
          dragTitle,
          if (quickTile != null) quickTile,
          buttons,
        ],
      ],
    );
  }

  TextStyle _resolveTitleTextStyle(
    KitWindowFrameSpec spec,
    KitWindowFramePalette palette,
    bool active,
  ) {
    final weightIndex = ((spec.titleFontWeight ~/ 100) - 1).clamp(0, 8);
    final weight = active
        ? FontWeight.values[weightIndex]
        : FontWeight.values[math.max(3, weightIndex - 1)];
    final shadows = <Shadow>[];
    if (palette.textGlowArgb != null) {
      final glowColor = Color(palette.textGlowArgb!);
      final blur = spec.titleShadowBlur > 0 ? spec.titleShadowBlur : 8.0;
      shadows
        ..add(Shadow(color: glowColor, blurRadius: blur))
        ..add(Shadow(color: glowColor, blurRadius: blur * 0.5));
    }
    if (palette.textShadowArgb != null) {
      shadows.add(
        Shadow(
          color: Color(palette.textShadowArgb!),
          offset: Offset(0, spec.titleShadowOffsetY == 0 ? 1.0 : spec.titleShadowOffsetY),
          blurRadius: spec.titleShadowBlur,
        ),
      );
    }
    return KitTypography.caption.copyWith(
      fontFamily: spec.titleFontFamily,
      fontSize: spec.titleFontSize,
      fontWeight: weight,
      color: Color(palette.textArgb),
      decoration: TextDecoration.none,
      shadows: shadows.isEmpty ? null : shadows,
    );
  }

  double _estimateButtonClusterWidth(KitWindowFrameSpec spec) {
    var total = spec.buttonEdgePadding * 2;
    for (var i = 0; i < spec.buttonOrder.length; i++) {
      final k = spec.buttonOrder[i];
      total += k == KitWindowButtonKind.close
          ? (spec.closeButtonWidth ?? spec.buttonWidth)
          : spec.buttonWidth;
      if (i > 0) total += spec.buttonGap;
    }
    return math.max(84.0, total);
  }

  Widget _buildCaptionButtonCluster({
    required ShellWindowFrameContext frame,
    required KitWindowFrameSpec spec,
    required KitWindowFramePalette palette,
    required Color accent,
  }) {
    final showGroupGlyphs =
        !spec.showGlyphsOnGroupHoverOnly ||
        (frame.interactive && _buttonGroupHovered);
    final children = <Widget>[];
    for (var i = 0; i < spec.buttonOrder.length; i++) {
      if (i > 0 && spec.buttonGap > 0.0) {
        children.add(SizedBox(width: spec.buttonGap));
      }
      final kind = spec.buttonOrder[i];
      children.add(
        _buildSingleCaptionButton(
          kind: kind,
          frame: frame,
          spec: spec,
          palette: palette,
          showGlyph: showGroupGlyphs,
        ),
      );
    }

    if (spec.titleAlign == KitWindowTitleAlign.center &&
        frame.interactive &&
        _tileStripOpen) {
      final tileWidget = WindowFrameQuickTileStrip(
        palette: palette,
        accent: accent,
        maximized: frame.maximized,
        onSelect: _placeTile,
        onHoverChanged: _onTileStripHoverChanged,
      );
      if (spec.buttonSide == KitWindowCaptionSide.left) {
        children
          ..add(const SizedBox(width: 8))
          ..add(tileWidget);
      } else {
        children
          ..insert(0, const SizedBox(width: 8))
          ..insert(0, tileWidget);
      }
    }

    final pad = spec.buttonSide == KitWindowCaptionSide.left
        ? EdgeInsets.only(left: spec.buttonEdgePadding, right: 8)
        : EdgeInsets.only(left: 0, right: spec.buttonEdgePadding);

    Widget cluster = Padding(
      padding: pad,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: spec.buttonHeight == null
            ? CrossAxisAlignment.stretch
            : (spec.buttonTopAnchored
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center),
        children: children,
      ),
    );

    if (spec.showGlyphsOnGroupHoverOnly && frame.interactive) {
      cluster = MouseRegion(
        onEnter: (_) => setState(() => _buttonGroupHovered = true),
        onExit: (_) => setState(() => _buttonGroupHovered = false),
        child: cluster,
      );
    }
    return cluster;
  }

  Widget _buildSingleCaptionButton({
    required KitWindowButtonKind kind,
    required ShellWindowFrameContext frame,
    required KitWindowFrameSpec spec,
    required KitWindowFramePalette palette,
    required bool showGlyph,
  }) {
    final glyph = switch (kind) {
      KitWindowButtonKind.close => _CaptionGlyph.close,
      KitWindowButtonKind.minimize => _CaptionGlyph.minimize,
      KitWindowButtonKind.maximize =>
        frame.maximized ? _CaptionGlyph.restore : _CaptionGlyph.maximize,
    };
    final semanticLabel = switch (kind) {
      KitWindowButtonKind.close => 'Close',
      KitWindowButtonKind.minimize => 'Minimize',
      KitWindowButtonKind.maximize =>
        frame.maximized
            ? 'Restore'
            : (spec.buttonStyle == KitWindowButtonStyle.trafficLights
                  ? 'Zoom'
                  : 'Maximize'),
    };
    final onPressed = switch (kind) {
      KitWindowButtonKind.close => () => _bridge.closeWindow(_window),
      KitWindowButtonKind.minimize => () => _bridge.minimizeWindow(_window),
      KitWindowButtonKind.maximize => _toggleMaximized,
    };
    final isZoom = kind == KitWindowButtonKind.maximize;
    final enableTile = isZoom && spec.enableQuickTileOnZoom && frame.interactive;

    if (spec.buttonStyle == KitWindowButtonStyle.trafficLights) {
      final discColor = switch (kind) {
        KitWindowButtonKind.close => Color(palette.trafficCloseArgb),
        KitWindowButtonKind.minimize => Color(palette.trafficMinimizeArgb),
        KitWindowButtonKind.maximize => Color(palette.trafficZoomArgb),
      };
      return _TrafficLightButton(
        color: discColor,
        glyphColor: Color(palette.trafficGlyphArgb),
        glyph: glyph,
        showGlyph: showGlyph,
        interactive: frame.interactive,
        semanticLabel: semanticLabel,
        onPressed: onPressed,
        onHoverChanged: enableTile ? _onZoomHoverChanged : null,
        onSecondaryPressed: enableTile ? _toggleTileStripImmediate : null,
      );
    }

    final width = kind == KitWindowButtonKind.close
        ? (spec.closeButtonWidth ?? spec.buttonWidth)
        : spec.buttonWidth;
    return _UnifiedCaptionButton(
      glyph: glyph,
      style: spec.buttonStyle,
      palette: palette,
      width: width,
      height: spec.buttonHeight,
      radius: spec.buttonRadius,
      topAnchored: spec.buttonTopAnchored,
      isClose: kind == KitWindowButtonKind.close,
      interactive: frame.interactive,
      semanticLabel: semanticLabel,
      onPressed: onPressed,
      onHoverChanged: enableTile ? _onZoomHoverChanged : null,
      onSecondaryPressed: enableTile ? _toggleTileStripImmediate : null,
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

/// Diagonal specular gloss streaks painted over `aeroGlass` title bars.
class _GradientFrameBorderPainter extends CustomPainter {
  const _GradientFrameBorderPainter({
    required this.gradient,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    required this.topRadius,
    required this.bottomRadius,
  });

  final KitWindowFrameGradient gradient;
  final double left;
  final double top;
  final double right;
  final double bottom;
  final double topRadius;
  final double bottomRadius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || gradient.colors.length < 2) return;
    final rect = Offset.zero & size;
    final rad = gradient.angleDeg * math.pi / 180.0;
    final dx = math.cos(rad);
    final dy = math.sin(rad);
    final shader = LinearGradient(
      begin: Alignment(-dx, -dy),
      end: Alignment(dx, dy),
      colors: <Color>[for (final c in gradient.colors) Color(c)],
      stops: gradient.stops != null &&
              gradient.stops!.length == gradient.colors.length
          ? gradient.stops
          : null,
    ).createShader(rect);

    final outer = RRect.fromRectAndCorners(
      rect,
      topLeft: Radius.circular(topRadius),
      topRight: Radius.circular(topRadius),
      bottomLeft: Radius.circular(bottomRadius),
      bottomRight: Radius.circular(bottomRadius),
    );
    final innerRect = Rect.fromLTRB(
      left.clamp(0.0, size.width * 0.45),
      top.clamp(0.0, size.height * 0.45),
      (size.width - right).clamp(size.width * 0.55, size.width),
      (size.height - bottom).clamp(size.height * 0.55, size.height),
    );
    final innerTopR = math.max(0.0, topRadius - math.max(left, top));
    final innerBotR = math.max(0.0, bottomRadius - math.max(left, bottom));
    final inner = RRect.fromRectAndCorners(
      innerRect,
      topLeft: Radius.circular(innerTopR),
      topRight: Radius.circular(innerTopR),
      bottomLeft: Radius.circular(innerBotR),
      bottomRight: Radius.circular(innerBotR),
    );
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRRect(outer)
      ..addRRect(inner);
    canvas.drawPath(path, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(covariant _GradientFrameBorderPainter old) =>
      old.gradient != gradient ||
      old.left != left ||
      old.top != top ||
      old.right != right ||
      old.bottom != bottom ||
      old.topRadius != topRadius ||
      old.bottomRadius != bottomRadius;
}

class _AeroTitleGlossPainter extends CustomPainter {
  const _AeroTitleGlossPainter({required this.opacity, required this.active});

  final double opacity;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final alpha = (opacity * (active ? 1.0 : 0.45)).clamp(0.0, 0.7);
    if (alpha <= 0.0) return;

    final topSheen = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Color.fromRGBO(255, 255, 255, alpha * 0.75),
          Color.fromRGBO(255, 255, 255, alpha * 0.12),
          const Color(0x00FFFFFF),
        ],
        stops: const <double>[0.0, 0.48, 0.52],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, topSheen);

    final streakPaint = Paint()
      ..color = Color.fromRGBO(255, 255, 255, alpha * 0.42)
      ..style = PaintingStyle.fill;
    for (final ratio in const <double>[0.18, 0.34, 0.62]) {
      final x = size.width * ratio;
      final w = ratio == 0.34 ? 26.0 : 14.0;
      final path = Path()
        ..moveTo(x, 0)
        ..lineTo(x + w, 0)
        ..lineTo(x + w - size.height * 0.85, size.height)
        ..lineTo(x - size.height * 0.85, size.height)
        ..close();
      canvas.drawPath(path, streakPaint);
    }

    final innerRim = Paint()
      ..color = Color.fromRGBO(255, 255, 255, alpha * 0.9)
      ..strokeWidth = 1.0;
    canvas.drawLine(const Offset(0, 0.5), Offset(size.width, 0.5), innerRim);
  }

  @override
  bool shouldRepaint(_AeroTitleGlossPainter old) =>
      old.opacity != opacity || old.active != active;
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

class _UnifiedCaptionButton extends StatefulWidget {
  const _UnifiedCaptionButton({
    required this.glyph,
    required this.style,
    required this.palette,
    required this.width,
    required this.radius,
    required this.topAnchored,
    required this.interactive,
    required this.semanticLabel,
    required this.onPressed,
    this.height,
    this.onHoverChanged,
    this.onSecondaryPressed,
    this.isClose = false,
  });

  final _CaptionGlyph glyph;
  final KitWindowButtonStyle style;
  final KitWindowFramePalette palette;
  final double width;
  final double? height;
  final double radius;
  final bool topAnchored;
  final bool interactive;
  final String semanticLabel;
  final VoidCallback onPressed;
  final ValueChanged<bool>? onHoverChanged;
  final VoidCallback? onSecondaryPressed;
  final bool isClose;

  @override
  State<_UnifiedCaptionButton> createState() => _UnifiedCaptionButtonState();
}

class _UnifiedCaptionButtonState extends State<_UnifiedCaptionButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final activeHover = widget.interactive && _hovered;
    final activePress = widget.interactive && _pressed;
    final pal = widget.palette;

    final Color restingBg = widget.isClose && pal.closeBgArgb != null
        ? Color(pal.closeBgArgb!)
        : (pal.buttonBgArgb != null
              ? Color(pal.buttonBgArgb!)
              : const Color(0x00000000));
    final Color bg = activePress && pal.buttonPressedArgb != null
        ? Color(pal.buttonPressedArgb!)
        : (activeHover
              ? Color(
                  widget.isClose ? pal.closeHoverBgArgb : pal.buttonHoverArgb,
                )
              : restingBg);
    final Color fg = (activeHover && widget.isClose) ||
            (widget.isClose && pal.closeBgArgb != null)
        ? Color(pal.closeHoverFgArgb)
        : Color(pal.textArgb);

    final borderRadius = widget.topAnchored && widget.radius > 0.0
        ? BorderRadius.vertical(bottom: Radius.circular(widget.radius))
        : BorderRadius.circular(widget.radius);

    final isBevel = widget.style == KitWindowButtonStyle.bevel;
    final isAero = widget.style == KitWindowButtonStyle.aero;

    BoxDecoration deco;
    if (isBevel || isAero) {
      final rimColor = pal.buttonBorderArgb != null
          ? Color(pal.buttonBorderArgb!)
          : const Color(0x88FFFFFF);
      final glow = activeHover && widget.isClose && pal.closeGlowArgb != null
          ? <BoxShadow>[
              BoxShadow(
                color: Color(pal.closeGlowArgb!),
                blurRadius: 10.0,
                spreadRadius: 1.0,
              ),
            ]
          : null;
      deco = BoxDecoration(
        borderRadius: borderRadius,
        border: Border.all(color: rimColor, width: 1.0),
        boxShadow: glow,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            Color.lerp(bg, const Color(0xFFFFFFFF), activePress ? 0.08 : 0.34)!,
            bg,
            Color.lerp(bg, const Color(0xFF000000), isAero ? 0.14 : 0.20)!,
          ],
          stops: const <double>[0.0, 0.48, 1.0],
        ),
      );
    } else {
      deco = BoxDecoration(
        color: bg,
        borderRadius: borderRadius,
        border: pal.buttonBorderArgb != null
            ? Border.all(color: Color(pal.buttonBorderArgb!), width: 0.75)
            : null,
      );
    }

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
                setState(() {
                  _hovered = false;
                  _pressed = false;
                });
                widget.onHoverChanged?.call(false);
              }
            : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: widget.interactive
              ? (_) => setState(() => _pressed = true)
              : null,
          onTapUp: widget.interactive
              ? (_) => setState(() => _pressed = false)
              : null,
          onTapCancel: widget.interactive
              ? () => setState(() => _pressed = false)
              : null,
          onTap: widget.interactive ? widget.onPressed : null,
          onSecondaryTap: widget.interactive ? widget.onSecondaryPressed : null,
          child: Container(
            width: widget.width,
            height: widget.height,
            decoration: deco,
            child: Center(
              child: Transform.translate(
                offset: activePress && isBevel
                    ? const Offset(0.5, 0.5)
                    : Offset.zero,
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
