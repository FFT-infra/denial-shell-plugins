import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_layer.dart'
    show KitLayerSpace, kitSceneRect, showKitLayer;
import 'package:denial_design/kit_window_frame_spec.dart';
import 'package:denial_flutter_sdk/input.dart' show ShellInputRegion;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;

import 'shell_window_frame_traffic_orb.dart';

/// Actions offered inside the macOS touch-expanded traffic light capsule.
enum TrafficLightTouchAction { close, minimize, zoom, tileMenu }

/// Presents [WindowFrameTouchTrafficCapsule] inside Denial's passthrough
/// overlay scene anchored over [anchor].
void showWindowTouchTrafficCapsuleLayer({
  required WidgetRef ref,
  required String keyName,
  required int? monitorId,
  required Rect anchor,
  required bool dark,
  required Color accent,
  required KitWindowFramePalette palette,
  required bool maximized,
  required bool enableTile,
  required TrafficLightTouchScrubController scrubController,
  required ValueChanged<VoidCallback> onCloseHandle,
  required ValueChanged<TrafficLightTouchAction> onAction,
  required VoidCallback onDisposed,
}) {
  showKitLayer(
    ref: ref,
    keyName: keyName,
    debugLabel: 'Touch Traffic Lights Capsule',
    monitorId: monitorId,
    near: anchor.center,
    passthrough: true,
    dismissOnOutsideTap: true,
    builder: (layerCtx, close) {
      onCloseHandle(close);
      final localAnchor = KitLayerSpace.rectIn(layerCtx, anchor);
      final size = MediaQuery.sizeOf(layerCtx);
      final capsuleW = enableTile ? 196.0 : 146.0;
      final left = (localAnchor.left - 4.0)
          .clamp(8.0, math.max(8.0, size.width - capsuleW - 8.0))
          .toDouble();
      final top = (localAnchor.center.dy - 24.0)
          .clamp(8.0, math.max(8.0, size.height - 86.0))
          .toDouble();
      return Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Positioned(
            left: left,
            top: top,
            child: ShellInputRegion(
              debugLabel: 'Touch Traffic Lights Capsule',
              child: WindowFrameTouchTrafficCapsule(
                dark: dark,
                accent: accent,
                palette: palette,
                maximized: maximized,
                enableTile: enableTile,
                scrubController: scrubController,
                onDisposed: onDisposed,
                onAction: (action) {
                  close();
                  onAction(action);
                },
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// Bridges continuous finger movement from the titlebar's compact traffic-light
/// cluster into the expanded floating touch capsule so both tap-then-tap and
/// single-stroke press-and-slide (scrub) gestures work smoothly.
class TrafficLightTouchScrubController {
  final ValueNotifier<Offset?> pointerScenePos = ValueNotifier<Offset?>(null);
  TrafficLightTouchAction? Function(Offset scenePos)? _hitResolver;

  void attachHitResolver(
    TrafficLightTouchAction? Function(Offset scenePos)? resolver,
  ) {
    _hitResolver = resolver;
  }

  void updatePointer(Offset? scenePos) {
    pointerScenePos.value = scenePos;
  }

  TrafficLightTouchAction? hitTest(Offset scenePos) =>
      _hitResolver?.call(scenePos);

  void dispose() {
    _hitResolver = null;
    pointerScenePos.dispose();
  }
}

/// Floating Liquid Glass touch-expansion capsule modeled after macOS's
/// `ExpansionInteraction` / `ExpansionChildWindow` for compact traffic lights.
///
/// Opens on direct touch (`PointerDeviceKind.touch` / `stylus`) over the 12px
/// traffic-light cluster, enlarging the 3 window controls to 30px touch targets
/// with always-visible glyphs plus a dedicated window-tiling button.
class WindowFrameTouchTrafficCapsule extends StatefulWidget {
  const WindowFrameTouchTrafficCapsule({
    required this.dark,
    required this.accent,
    required this.palette,
    required this.maximized,
    required this.enableTile,
    required this.scrubController,
    required this.onAction,
    this.onDisposed,
    super.key,
  });

  final bool dark;
  final Color accent;
  final KitWindowFramePalette palette;
  final bool maximized;
  final bool enableTile;
  final TrafficLightTouchScrubController scrubController;
  final ValueChanged<TrafficLightTouchAction> onAction;
  final VoidCallback? onDisposed;

  static const double discSize = 30.0;

  @override
  State<WindowFrameTouchTrafficCapsule> createState() =>
      _WindowFrameTouchTrafficCapsuleState();
}

class _WindowFrameTouchTrafficCapsuleState
    extends State<WindowFrameTouchTrafficCapsule>
    with SingleTickerProviderStateMixin {
  late final AnimationController _enter;
  final Map<TrafficLightTouchAction, GlobalKey> _keys =
      <TrafficLightTouchAction, GlobalKey>{
        TrafficLightTouchAction.close: GlobalKey(debugLabel: 'touch-tl-close'),
        TrafficLightTouchAction.minimize: GlobalKey(debugLabel: 'touch-tl-min'),
        TrafficLightTouchAction.zoom: GlobalKey(debugLabel: 'touch-tl-zoom'),
        TrafficLightTouchAction.tileMenu: GlobalKey(
          debugLabel: 'touch-tl-tile',
        ),
      };

  TrafficLightTouchAction? _scrubbedAction;

  @override
  void initState() {
    super.initState();
    _enter = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 190),
    )..forward();
    widget.scrubController.attachHitResolver(_resolveHit);
    widget.scrubController.pointerScenePos.addListener(_onScrubMoved);
  }

  @override
  void dispose() {
    widget.scrubController.pointerScenePos.removeListener(_onScrubMoved);
    widget.scrubController.attachHitResolver(null);
    _enter.dispose();
    widget.onDisposed?.call();
    super.dispose();
  }

  TrafficLightTouchAction? _resolveHit(Offset scenePos) {
    TrafficLightTouchAction? best;
    var bestDist = double.infinity;
    for (final entry in _keys.entries) {
      if (entry.key == TrafficLightTouchAction.tileMenu && !widget.enableTile) {
        continue;
      }
      final rect = kitSceneRect(entry.value);
      if (rect == null || rect.isEmpty) continue;
      // Inflate hit rect by 8px to mimic macOS NSHitTestContext touch radius.
      final padded = rect.inflate(8.0);
      if (!padded.contains(scenePos)) continue;
      final dist = (rect.center - scenePos).distance;
      if (dist < bestDist) {
        bestDist = dist;
        best = entry.key;
      }
    }
    return best;
  }

  void _onScrubMoved() {
    final pos = widget.scrubController.pointerScenePos.value;
    final next = pos == null ? null : _resolveHit(pos);
    if (next != _scrubbedAction && mounted) {
      setState(() => _scrubbedAction = next);
    }
  }

  String _labelFor(TrafficLightTouchAction action, bool zh) => switch (action) {
    TrafficLightTouchAction.close => zh ? '关闭' : 'Close',
    TrafficLightTouchAction.minimize => zh ? '最小化' : 'Minimize',
    TrafficLightTouchAction.zoom =>
      widget.maximized ? (zh ? '退出全屏' : 'Exit Full Screen') : (zh ? '全屏幕' : 'Full Screen'),
    TrafficLightTouchAction.tileMenu => zh ? '窗口布局' : 'Tile & Arrange',
  };

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final glassColors = widget.dark
        ? const <Color>[Color(0xC82B303C), Color(0xBA1E222B)]
        : const <Color>[Color(0xD2F8FAFE), Color(0xBFEAF0F8)];
    final innerRim =
        widget.dark ? const Color(0x32FFFFFF) : const Color(0xCCFFFFFF);
    final outerStroke =
        widget.dark ? const Color(0x46000000) : const Color(0x20000000);
    final captionBg =
        widget.dark ? const Color(0xD4242832) : const Color(0xDCFAFBFD);
    final divider =
        widget.dark ? const Color(0x24FFFFFF) : const Color(0x18000000);
    final fg = widget.dark ? const Color(0xEEFFFFFF) : const Color(0xE01A1D24);

    final closeColor = Color(widget.palette.trafficCloseArgb);
    final minColor = Color(widget.palette.trafficMinimizeArgb);
    final zoomColor = Color(widget.palette.trafficZoomArgb);
    final glyphColor = Color(widget.palette.trafficGlyphArgb);

    final activeCaption = _scrubbedAction == null
        ? null
        : _labelFor(_scrubbedAction!, zh);

    return ScaleTransition(
      scale: Tween<double>(begin: 0.72, end: 1.0).animate(
        CurvedAnimation(parent: _enter, curve: Curves.easeOutBack),
      ),
      alignment: Alignment.centerLeft,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: widget.dark
                      ? const Color(0x56000000)
                      : const Color(0x26000000),
                  blurRadius: 26,
                  offset: const Offset(0, 10),
                ),
                BoxShadow(
                  color: widget.dark
                      ? const Color(0x28000000)
                      : const Color(0x12000000),
                  blurRadius: 5,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: glassColors,
                    ),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: outerStroke, width: 0.75),
                  ),
                  foregroundDecoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: innerRim, width: 1.0),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      _ExpandedTrafficDot(
                        key: _keys[TrafficLightTouchAction.close],
                        color: closeColor,
                        glyphColor: glyphColor,
                        kind: TrafficLightTouchAction.close,
                        maximized: widget.maximized,
                        selected:
                            _scrubbedAction == TrafficLightTouchAction.close,
                        semanticLabel: _labelFor(
                          TrafficLightTouchAction.close,
                          zh,
                        ),
                        onTap: () =>
                            widget.onAction(TrafficLightTouchAction.close),
                      ),
                      const SizedBox(width: 12),
                      _ExpandedTrafficDot(
                        key: _keys[TrafficLightTouchAction.minimize],
                        color: minColor,
                        glyphColor: glyphColor,
                        kind: TrafficLightTouchAction.minimize,
                        maximized: widget.maximized,
                        selected:
                            _scrubbedAction ==
                            TrafficLightTouchAction.minimize,
                        semanticLabel: _labelFor(
                          TrafficLightTouchAction.minimize,
                          zh,
                        ),
                        onTap: () =>
                            widget.onAction(TrafficLightTouchAction.minimize),
                      ),
                      const SizedBox(width: 12),
                      _ExpandedTrafficDot(
                        key: _keys[TrafficLightTouchAction.zoom],
                        color: zoomColor,
                        glyphColor: glyphColor,
                        kind: TrafficLightTouchAction.zoom,
                        maximized: widget.maximized,
                        selected:
                            _scrubbedAction == TrafficLightTouchAction.zoom,
                        semanticLabel: _labelFor(
                          TrafficLightTouchAction.zoom,
                          zh,
                        ),
                        onTap: () =>
                            widget.onAction(TrafficLightTouchAction.zoom),
                      ),
                      if (widget.enableTile) ...<Widget>[
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: SizedBox(
                            width: 1.0,
                            height: 20,
                            child: ColoredBox(color: divider),
                          ),
                        ),
                        _ExpandedTileDot(
                          key: _keys[TrafficLightTouchAction.tileMenu],
                          dark: widget.dark,
                          fg: fg,
                          accent: widget.accent,
                          selected:
                              _scrubbedAction ==
                              TrafficLightTouchAction.tileMenu,
                          semanticLabel: _labelFor(
                            TrafficLightTouchAction.tileMenu,
                            zh,
                          ),
                          onTap: () => widget.onAction(
                            TrafficLightTouchAction.tileMenu,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (activeCaption != null)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 10),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 3.5,
                ),
                decoration: BoxDecoration(
                  color: captionBg,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: outerStroke, width: 0.8),
                ),
                child: Text(
                  activeCaption,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: fg,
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

class _ExpandedTrafficDot extends StatelessWidget {
  const _ExpandedTrafficDot({
    required this.color,
    required this.glyphColor,
    required this.kind,
    required this.maximized,
    required this.selected,
    required this.semanticLabel,
    required this.onTap,
    super.key,
  });

  final Color color;
  final Color glyphColor;
  final TrafficLightTouchAction kind;
  final bool maximized;
  final bool selected;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final role = switch (kind) {
      TrafficLightTouchAction.close => MacTrafficLightRole.close,
      TrafficLightTouchAction.minimize => MacTrafficLightRole.minimize,
      TrafficLightTouchAction.zoom ||
      TrafficLightTouchAction.tileMenu => MacTrafficLightRole.zoom,
    };
    final glyph = switch (kind) {
      TrafficLightTouchAction.close => MacTrafficLightGlyph.close,
      TrafficLightTouchAction.minimize => MacTrafficLightGlyph.minimize,
      TrafficLightTouchAction.zoom || TrafficLightTouchAction.tileMenu =>
        maximized
            ? MacTrafficLightGlyph.exitFullscreen
            : MacTrafficLightGlyph.fullscreen,
    };
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedScale(
          scale: selected ? 1.16 : 1.0,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOutBack,
          child: MacTrafficLightOrb(
            role: role,
            glyph: glyph,
            baseColor: color,
            fallbackGlyphColor: glyphColor,
            diameter: WindowFrameTouchTrafficCapsule.discSize,
            active: true,
            pressed: false,
            selected: selected,
            showGlyph: true,
          ),
        ),
      ),
    );
  }
}

class _ExpandedTileDot extends StatelessWidget {
  const _ExpandedTileDot({
    required this.dark,
    required this.fg,
    required this.accent,
    required this.selected,
    required this.semanticLabel,
    required this.onTap,
    super.key,
  });

  final bool dark;
  final Color fg;
  final Color accent;
  final bool selected;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = selected
        ? accent
        : (dark ? const Color(0x22FFFFFF) : const Color(0x14000000));
    final iconColor = selected ? const Color(0xFFFFFFFF) : fg;
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedScale(
          scale: selected ? 1.16 : 1.0,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOutBack,
          child: Container(
            width: WindowFrameTouchTrafficCapsule.discSize,
            height: WindowFrameTouchTrafficCapsule.discSize,
            decoration: BoxDecoration(
              color: bg,
              shape: BoxShape.circle,
              border: Border.all(
                color: selected
                    ? const Color(0x88FFFFFF)
                    : (dark
                          ? const Color(0x26FFFFFF)
                          : const Color(0x18000000)),
                width: 0.8,
              ),
            ),
            child: CustomPaint(
              painter: _TileButtonIconPainter(color: iconColor),
            ),
          ),
        ),
      ),
    );
  }
}

class _TileButtonIconPainter extends CustomPainter {
  const _TileButtonIconPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final outer = Rect.fromLTWH(7.5, 9.0, size.width - 15.0, size.height - 18.0);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final fill = Paint()
      ..color = color.withValues(alpha: 0.85)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(
      RRect.fromRectAndRadius(outer, const Radius.circular(2.5)),
      stroke,
    );
    final inner = outer.deflate(2.0);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(inner.left, inner.top, inner.width * 0.45, inner.height),
        const Radius.circular(1.2),
      ),
      fill,
    );
  }

  @override
  bool shouldRepaint(_TileButtonIconPainter old) => old.color != color;
}
