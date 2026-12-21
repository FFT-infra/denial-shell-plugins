import 'dart:async';
import 'dart:io' show File;
import 'dart:math' as math;

import 'package:denial_design/kit_layer.dart' show kitSceneRect;
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/kit_window_app_rules.dart';
import 'package:denial_design/kit_window_frame_spec.dart';
import 'package:denial_flutter_sdk/platform.dart';
import 'package:denial_flutter_sdk/rendering.dart'
    show ShellMouseCursors, WindowPlane;
import 'package:denial_flutter_sdk/shell.dart' show userAppWindowsProvider;
import 'package:denial_flutter_sdk/state.dart'
    show denialBridgeProvider, displayLayoutProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_flutter_sdk/window_frames.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart' show HardwareKeyboard, KeyEvent;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'shell_window_color_probe.dart'
    show kitWindowAppRules, kitWindowSampledColors, lookupWindowSampledColor;
import 'shell_window_frame_tiling.dart';
import 'shell_window_frame_touch.dart';
import 'shell_window_frame_traffic_orb.dart';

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
  static const String _tilePopoverKey = 'denial_shell.window_tile_popover';
  static const String _touchCapsuleKey = 'denial_shell.window_touch_capsule';

  final GlobalKey _zoomKey = GlobalKey(debugLabel: 'window-frame-zoom');
  final GlobalKey _clusterKey = GlobalKey(debugLabel: 'window-frame-cluster');
  final KitDoubleClickTracker _clicks = KitDoubleClickTracker();
  final TrafficLightTouchScrubController _touchScrub =
      TrafficLightTouchScrubController();
  bool _buttonGroupHovered = false;
  bool _tileStripOpen = false;
  int _tilePopoverEpoch = 0;
  VoidCallback? _closeTilePopover;
  bool _zoomHovered = false;
  bool _popupAnchorHovered = false;
  bool _tileStripHovered = false;
  Timer? _tileOpenTimer;
  Timer? _tileCloseTimer;

  bool _touchCapsuleOpen = false;
  int _touchCapsuleEpoch = 0;
  VoidCallback? _closeTouchCapsule;
  Offset? _touchDownOrigin;
  bool _touchScrubbed = false;

  bool _lastAltPressed = false;

  bool _onHardwareKey(KeyEvent _) {
    if (!mounted || !_buttonGroupHovered) return false;
    final alt = HardwareKeyboard.instance.isAltPressed;
    if (alt != _lastAltPressed) {
      _lastAltPressed = alt;
      setState(() {});
    }
    return false;
  }

  int? _lastSampledArgb;

  @override
  void initState() {
    super.initState();
    _lastSampledArgb = lookupWindowSampledColor(_window);
    kitStyle.addListener(_onStyleChanged);
    kitWindowFrameOverride.addListener(_onStyleChanged);
    kitWindowAppRules.addListener(_onStyleChanged);
    kitWindowSampledColors.addListener(_onSampledColorsChanged);
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
  }

  @override
  void dispose() {
    _tileOpenTimer?.cancel();
    _tileCloseTimer?.cancel();
    _closeFloatingTilePopover();
    _closeTouchTrafficCapsule();
    _touchScrub.dispose();
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    kitStyle.removeListener(_onStyleChanged);
    kitWindowFrameOverride.removeListener(_onStyleChanged);
    kitWindowAppRules.removeListener(_onStyleChanged);
    kitWindowSampledColors.removeListener(_onSampledColorsChanged);
    super.dispose();
  }

  void _onStyleChanged() {
    if (mounted) setState(() {});
  }

  void _onSampledColorsChanged() {
    final next = lookupWindowSampledColor(_window);
    if (next == _lastSampledArgb) return;
    _lastSampledArgb = next;
    if (mounted) setState(() {});
  }

  void _openFloatingTilePopover() {
    if (!mounted || !widget.frame.interactive) return;
    final anchor = kitSceneRect(_zoomKey);
    if (anchor == null || anchor.isEmpty) return;
    _closeTouchTrafficCapsule();
    final theme = context.shellTheme;
    final epoch = ++_tilePopoverEpoch;
    _tileStripOpen = true;
    showWindowTilePopoverLayer(
      ref: ref,
      keyName: _tilePopoverKey,
      monitorId: _window.monitorId,
      anchor: anchor,
      dark: theme.brightness == Brightness.dark,
      accent: kitStyle.value.accent(theme),
      maximized: widget.frame.maximized,
      onCloseHandle: (close) => _closeTilePopover = close,
      onAnchorHoverChanged: _onPopupAnchorHoverChanged,
      onPopoverHoverChanged: _onTileStripHoverChanged,
      onAnchorTap: () {
        if (_tilePopoverEpoch == epoch) {
          _tileStripOpen = false;
          _popupAnchorHovered = false;
          _tileStripHovered = false;
          _closeTilePopover = null;
        }
        _onTrafficZoomPressed();
      },
      onDisposed: () {
        if (_tilePopoverEpoch == epoch) {
          _tileStripOpen = false;
          _popupAnchorHovered = false;
          _tileStripHovered = false;
          _closeTilePopover = null;
          if (mounted) setState(() {});
        }
      },
      onSelect: (preset) {
        if (_tilePopoverEpoch == epoch) {
          _tileStripOpen = false;
          _popupAnchorHovered = false;
          _tileStripHovered = false;
          _closeTilePopover = null;
        }
        _placeTile(preset);
      },
    );
  }

  void _closeFloatingTilePopover() {
    if (!_tileStripOpen && _closeTilePopover == null) return;
    _tileStripOpen = false;
    _popupAnchorHovered = false;
    _tileStripHovered = false;
    final close = _closeTilePopover;
    _closeTilePopover = null;
    close?.call();
  }

  void _openTouchTrafficCapsule({
    required KitWindowFrameSpec spec,
    required bool enableTile,
  }) {
    if (!mounted || !widget.frame.interactive) return;
    final anchor = kitSceneRect(_clusterKey);
    if (anchor == null || anchor.isEmpty) return;
    _closeFloatingTilePopover();
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final accent = kitStyle.value.accent(theme);
    final activePalette = spec.resolvePalette(
      dark: dark,
      active: true,
      accentArgb: accent.toARGB32(),
    );
    final epoch = ++_touchCapsuleEpoch;
    _touchCapsuleOpen = true;
    showWindowTouchTrafficCapsuleLayer(
      ref: ref,
      keyName: _touchCapsuleKey,
      monitorId: _window.monitorId,
      anchor: anchor,
      dark: dark,
      accent: accent,
      palette: activePalette,
      maximized: _window.fullscreen,
      enableTile: enableTile,
      scrubController: _touchScrub,
      onCloseHandle: (close) => _closeTouchCapsule = close,
      onDisposed: () {
        if (_touchCapsuleEpoch == epoch) {
          _touchCapsuleOpen = false;
          _closeTouchCapsule = null;
          _touchScrub.updatePointer(null);
        }
      },
      onAction: (action) {
        if (_touchCapsuleEpoch == epoch) {
          _touchCapsuleOpen = false;
          _closeTouchCapsule = null;
        }
        _executeTouchAction(action);
      },
    );
  }

  void _closeTouchTrafficCapsule() {
    if (!_touchCapsuleOpen && _closeTouchCapsule == null) return;
    _touchCapsuleOpen = false;
    _touchScrub.updatePointer(null);
    final close = _closeTouchCapsule;
    _closeTouchCapsule = null;
    close?.call();
  }

  void _executeTouchAction(TrafficLightTouchAction action) {
    if (!widget.frame.interactive) return;
    switch (action) {
      case TrafficLightTouchAction.close:
        _bridge.closeWindow(_window);
      case TrafficLightTouchAction.minimize:
        _bridge.minimizeWindow(_window);
      case TrafficLightTouchAction.zoom:
        _toggleFullScreen();
      case TrafficLightTouchAction.tileMenu:
        _openFloatingTilePopover();
    }
  }

  void _onTrafficClusterPointerDown(
    PointerDownEvent event, {
    required KitWindowFrameSpec spec,
    required bool enableTile,
  }) {
    if (event.kind != PointerDeviceKind.touch &&
        event.kind != PointerDeviceKind.stylus) {
      return;
    }
    _touchDownOrigin = event.position;
    _touchScrubbed = false;
    _touchScrub.updatePointer(event.position);
    if (!_touchCapsuleOpen) {
      // Defer opening by a microtask so ShellOutsidePressScope registers AFTER
      // this PointerDownEvent finishes global route dispatch (otherwise the
      // opening tap itself would immediately dismiss the newly mounted layer).
      scheduleMicrotask(() {
        if (!mounted || _touchCapsuleOpen) return;
        _openTouchTrafficCapsule(spec: spec, enableTile: enableTile);
      });
    }
  }

  void _onTrafficClusterPointerMove(PointerMoveEvent event) {
    if (!_touchCapsuleOpen) return;
    if (event.kind != PointerDeviceKind.touch &&
        event.kind != PointerDeviceKind.stylus) {
      return;
    }
    final origin = _touchDownOrigin;
    if (origin != null && (event.position - origin).distance > 10.0) {
      _touchScrubbed = true;
    }
    _touchScrub.updatePointer(event.position);
  }

  void _onTrafficClusterPointerUp(PointerUpEvent event) {
    if (event.kind != PointerDeviceKind.touch &&
        event.kind != PointerDeviceKind.stylus) {
      return;
    }
    final wasScrub = _touchScrubbed;
    _touchDownOrigin = null;
    _touchScrubbed = false;
    if (!_touchCapsuleOpen) return;
    if (wasScrub) {
      final target = _touchScrub.hitTest(event.position);
      _closeTouchTrafficCapsule();
      if (target != null) _executeTouchAction(target);
    } else {
      // Quick tap keeps the enlarged touch capsule open for an accurate second
      // tap (macOS tap-to-expand UX).
      _touchScrub.updatePointer(null);
    }
  }

  void _onTrafficClusterPointerCancel(PointerCancelEvent event) {
    _touchDownOrigin = null;
    _touchScrubbed = false;
    _touchScrub.updatePointer(null);
  }

  void _onZoomHoverChanged(bool hovered) {
    _zoomHovered = hovered;
    if (hovered) {
      _tileCloseTimer?.cancel();
      if (_tileStripOpen) return;
      _tileOpenTimer?.cancel();
      _tileOpenTimer = Timer(const Duration(milliseconds: 300), () {
        if (!mounted || !_zoomHovered) return;
        _openFloatingTilePopover();
      });
    } else {
      _tileOpenTimer?.cancel();
      _scheduleTileStripClose();
    }
  }

  void _onPopupAnchorHoverChanged(bool hovered) {
    _popupAnchorHovered = hovered;
    if (hovered) {
      _tileCloseTimer?.cancel();
    } else {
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
    _tileCloseTimer = Timer(const Duration(milliseconds: 280), () {
      if (!mounted ||
          _zoomHovered ||
          _popupAnchorHovered ||
          _tileStripHovered) {
        return;
      }
      _closeFloatingTilePopover();
    });
  }

  void _toggleTileStripImmediate() {
    _tileOpenTimer?.cancel();
    _tileCloseTimer?.cancel();
    if (_tileStripOpen) {
      _closeFloatingTilePopover();
    } else {
      _openFloatingTilePopover();
    }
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

  Rect _resolveOutputRect() {
    final layout = ref.read(displayLayoutProvider);
    if (layout != null && layout.outputs.isNotEmpty) {
      for (final out in layout.outputs) {
        if (out.monitorId == _window.monitorId) return out.logicalRect;
      }
      final main = layout.mainOutput ?? layout.outputs.first;
      return main.logicalRect;
    }
    return const Rect.fromLTWH(0, 0, 1920, 1080);
  }

  void _placeTile(WindowTilePreset preset) {
    if (!widget.frame.interactive) return;
    if (preset == WindowTilePreset.maximize) {
      _toggleMaximized();
      return;
    }
    if (preset == WindowTilePreset.fullscreen) {
      unawaited(
        _bridge.placeWindow(
          _window,
          _window.fullscreen
              ? const DenialWindowPlace.restore()
              : const DenialWindowPlace.fullscreen(),
        ),
      );
      return;
    }
    if (preset == WindowTilePreset.fullscreenLeft ||
        preset == WindowTilePreset.fullscreenRight) {
      final rect = computeWindowTileRect(
        _resolveOutputRect(),
        preset,
        topInset: 0.0,
        bottomInset: 0.0,
      );
      unawaited(_bridge.placeWindow(_window, DenialWindowPlace.free(rect)));
      return;
    }
    if (preset == WindowTilePreset.arrangeLeftRight ||
        preset == WindowTilePreset.arrangeThreePane ||
        preset == WindowTilePreset.arrangeQuarters) {
      final slots = computeWindowArrangeRects(_resolveWorkAreaRect(), preset);
      final peers = <DenialWindow>[
        _window,
        for (final w in ref.read(userAppWindowsProvider))
          if (w.objectId != _window.objectId &&
              !w.minimized &&
              w.monitorId == _window.monitorId)
            w,
      ];
      final count = math.min(slots.length, peers.length);
      for (var i = 0; i < count; i++) {
        unawaited(_bridge.placeWindow(peers[i], DenialWindowPlace.free(slots[i])));
      }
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

  void _toggleFullScreen() {
    if (!widget.frame.interactive) return;
    unawaited(
      _bridge.placeWindow(
        _window,
        _window.fullscreen
            ? const DenialWindowPlace.restore()
            : const DenialWindowPlace.fullscreen(),
      ),
    );
  }

  /// Authentic macOS green traffic-light behavior: plain click toggles
  /// full screen; Option (`Alt`) + click toggles fill/maximize zoom.
  void _onTrafficZoomPressed() {
    if (HardwareKeyboard.instance.isAltPressed) {
      _toggleMaximized();
    } else {
      _toggleFullScreen();
    }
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
    final sampledArgb = lookupWindowSampledColor(_window);
    _lastSampledArgb = sampledArgb;
    final resolved = resolveAppWindowFramePalette(
      spec: spec,
      systemDark: theme.brightness == Brightness.dark,
      active: frame.active,
      accentArgb: accent.toARGB32(),
      appId: _window.appId,
      sampledColorArgb: sampledArgb,
      state: kitWindowAppRules.value,
    );
    final palette = resolved.palette;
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
    // Match Denial's native compositor window rounding (theme.windowRadius) so
    // SSD titlebar top corners, hairline border, client lower corners, and drop
    // shadow share one seamless radius without poke-through. Maximized/zoomed
    // windows sit below the Menu Bar and above the Dock, so rounded themes keep
    // their corners when maximized (only true fullscreen becomes square).
    final keepMaximizedCorners = spec.cornerRadiusTop > 0.0;
    final compositorRadius = theme.windowRadius;
    final topRadius = (frame.maximized && !keepMaximizedCorners)
        ? 0.0
        : (spec.cornerRadiusTop > 0.0 && compositorRadius > 0.0
              ? compositorRadius
              : spec.cornerRadiusTop);
    final bottomRadius = (frame.maximized && !keepMaximizedCorners)
        ? 0.0
        : (spec.cornerRadiusBottom > 0.0 && compositorRadius > 0.0
              ? compositorRadius
              : spec.cornerRadiusBottom);

    final bool useSmoothVectorFrame =
        (!frame.maximized || keepMaximizedCorners) &&
        margins.left <= 2.0 &&
        spec.nineSliceImage.isEmpty &&
        spec.material != KitWindowFrameMaterial.aeroGlass &&
        palette.outerBorderArgb == null &&
        palette.innerBorderArgb == null &&
        (topRadius - bottomRadius).abs() < 0.5;

    if (useSmoothVectorFrame) {
      // Best-practice Denial 0.7.5 path: delegate all 4 outer corners and the
      // 1px outer border to Denial's engine-native GPU SDF `WindowPlane.child`
      // primitive so top and bottom corners share identical 8-bit subpixel
      // anti-aliasing even on 1x DPR displays (zero MSAA/stencil jaggies).
      final innerBarHeight = (margins.top - margins.left).clamp(
        0.0,
        double.infinity,
      );
      return Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Positioned.fill(
            child: WindowPlane.child(
              radius: topRadius,
              frameWidth: margins.left,
              frameColor: Color(palette.borderArgb),
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  Positioned(
                    left: 0.0,
                    top: 0.0,
                    right: 0.0,
                    height: innerBarHeight,
                    child: _buildTitleBarShell(
                      context,
                      frame: frame,
                      spec: spec,
                      palette: palette,
                      accent: accent,
                      title: title,
                      frameTopRadius: math.max(0.0, topRadius - margins.left),
                      smoothVectorFrame: true,
                      isDark: resolved.isDark,
                      unifiedSeam: resolved.unifiedSeam,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (frame.interactive && !frame.maximized)
            ..._buildWindowResizeZones(_window, margins),
        ],
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        ..._buildWindowFrameEdges(
          margins: margins,
          topBorder: topBorder,
          spec: spec,
          palette: palette,
          maximized: frame.maximized,
          topRadiusOverride: topRadius,
          bottomRadiusOverride: bottomRadius,
        ),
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
            frameTopRadius: topRadius,
            smoothVectorFrame: false,
            isDark: resolved.isDark,
            unifiedSeam: resolved.unifiedSeam,
          ),
        ),
        if (frame.interactive && !frame.maximized)
          ..._buildWindowResizeZones(_window, margins),
      ],
    );
  }

  Widget _buildTitleBarShell(
    BuildContext context, {
    required ShellWindowFrameContext frame,
    required KitWindowFrameSpec spec,
    required KitWindowFramePalette palette,
    required Color accent,
    required String title,
    required double frameTopRadius,
    required bool smoothVectorFrame,
    required bool isDark,
    required bool unifiedSeam,
  }) {
    final keepMaximizedCorners = spec.cornerRadiusTop > 0.0;
    final topRadius = (frame.maximized && !keepMaximizedCorners)
        ? 0.0
        : (smoothVectorFrame
              ? frameTopRadius
              : math.max(0.0, frameTopRadius - spec.borderTop));
    final content = _buildTitleBarContent(
      context,
      frame: frame,
      spec: spec,
      palette: palette,
      accent: accent,
      title: title,
    );

    final bool paintTrafficRim =
        spec.buttonStyle == KitWindowButtonStyle.trafficLights;

    if (smoothVectorFrame) {
      // Full-bleed titlebar fill clipped cleanly by the parent GPU-SDF
      // WindowPlane.child (zero polygon RRect or stencil ClipRRect aliasing).
      return Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: RoundedTitlebarSurfacePainter(
                  palette: palette,
                  topRadius: 0.0,
                  inset: 0.0,
                  paintTopRim: paintTrafficRim,
                  paintBottomHairline: paintTrafficRim && !unifiedSeam,
                  dark: isDark,
                ),
              ),
            ),
          ),
          content,
        ],
      );
    }

    return _buildLegacyDecoratedTitleBar(
      spec: spec,
      palette: palette,
      topRadius: topRadius,
      active: frame.active,
      paintTrafficRim: paintTrafficRim && !unifiedSeam,
      isDark: isDark,
      content: content,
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
    final titleTextStyle = _resolveWindowTitleTextStyle(
      spec,
      palette,
      frame.active,
    );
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
          dragTitle,
        ] else ...<Widget>[
          dragTitle,
          buttons,
        ],
      ],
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
    final isTraffic = spec.buttonStyle == KitWindowButtonStyle.trafficLights;
    final showGroupGlyphs =
        !spec.showGlyphsOnGroupHoverOnly ||
        (frame.interactive && (_buttonGroupHovered || _tileStripOpen));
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

    final pad = spec.buttonSide == KitWindowCaptionSide.left
        ? EdgeInsets.only(left: spec.buttonEdgePadding, right: 8)
        : EdgeInsets.only(left: 0, right: spec.buttonEdgePadding);

    Widget cluster = Padding(
      key: isTraffic ? _clusterKey : null,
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

    if (isTraffic && frame.interactive) {
      cluster = Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) => _onTrafficClusterPointerDown(
          e,
          spec: spec,
          enableTile: spec.enableQuickTileOnZoom,
        ),
        onPointerMove: _onTrafficClusterPointerMove,
        onPointerUp: _onTrafficClusterPointerUp,
        onPointerCancel: _onTrafficClusterPointerCancel,
        child: cluster,
      );
    }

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
      // Authentic macOS feel: hovering the button cluster on an INACTIVE window
      // immediately re-illuminates all 3 traffic lights in their active colors!
      final reilluminated =
          !frame.active && frame.interactive && _buttonGroupHovered;
      final activeColors = reilluminated
          ? spec.resolvePalette(
              dark: context.shellTheme.brightness == Brightness.dark,
              active: true,
              accentArgb: kitStyle.value.accent(context.shellTheme).toARGB32(),
            )
          : palette;
      final discColor = switch (kind) {
        KitWindowButtonKind.close => Color(activeColors.trafficCloseArgb),
        KitWindowButtonKind.minimize => Color(activeColors.trafficMinimizeArgb),
        KitWindowButtonKind.maximize => Color(activeColors.trafficZoomArgb),
      };
      final altPlus =
          isZoom &&
          showGlyph &&
          HardwareKeyboard.instance.isAltPressed;
      final orbRole = switch (kind) {
        KitWindowButtonKind.close => MacTrafficLightRole.close,
        KitWindowButtonKind.minimize => MacTrafficLightRole.minimize,
        KitWindowButtonKind.maximize => MacTrafficLightRole.zoom,
      };
      final orbGlyph = switch (kind) {
        KitWindowButtonKind.close => MacTrafficLightGlyph.close,
        KitWindowButtonKind.minimize => MacTrafficLightGlyph.minimize,
        KitWindowButtonKind.maximize =>
          altPlus
              ? MacTrafficLightGlyph.zoomPlus
              : (_window.fullscreen
                    ? MacTrafficLightGlyph.exitFullscreen
                    : MacTrafficLightGlyph.fullscreen),
      };
      final trafficAction = isZoom ? _onTrafficZoomPressed : onPressed;
      final diameter = spec.buttonWidth.clamp(12.0, 18.0);
      return _TrafficLightButton(
        key: enableTile ? _zoomKey : null,
        role: orbRole,
        glyph: orbGlyph,
        color: discColor,
        glyphColor: Color(activeColors.trafficGlyphArgb),
        diameter: diameter,
        active: frame.active || reilluminated,
        showGlyph: showGlyph,
        interactive: frame.interactive,
        semanticLabel: semanticLabel,
        onPressed: trafficAction,
        onHoverChanged: enableTile ? _onZoomHoverChanged : null,
        onSecondaryPressed: enableTile ? _toggleTileStripImmediate : null,
      );
    }

    final width = kind == KitWindowButtonKind.close
        ? (spec.closeButtonWidth ?? spec.buttonWidth)
        : spec.buttonWidth;
    return _UnifiedCaptionButton(
      key: enableTile ? _zoomKey : null,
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

}

Widget? _buildWindowNineSliceBackground(KitWindowFrameSpec spec) {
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

Widget _buildLegacyDecoratedTitleBar({
  required KitWindowFrameSpec spec,
  required KitWindowFramePalette palette,
  required double topRadius,
  required bool active,
  required bool paintTrafficRim,
  required bool isDark,
  required Widget content,
}) {
  final decoration = _buildWindowBarDecoration(spec, palette, topRadius);
  final Widget? nineSliceBg = _buildWindowNineSliceBackground(spec);
  final bool paintAeroGloss =
      spec.material == KitWindowFrameMaterial.aeroGlass &&
      palette.aeroGlossOpacity > 0.005;

  if (nineSliceBg == null && !paintAeroGloss && !paintTrafficRim) {
    return DecoratedBox(decoration: decoration, child: content);
  }

  return Stack(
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
                active: active,
              ),
            ),
          ),
        ),
      if (paintTrafficRim)
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 0.75,
          child: IgnorePointer(
            child: ColoredBox(
              color: isDark ? const Color(0x4A000000) : const Color(0x1A000000),
            ),
          ),
        ),
      content,
    ],
  );
}

List<Widget> _buildWindowResizeZones(
  DenialWindow window,
  DenialWindowFrameMargins margins,
) {
  const resizeBand = 4.0;
  const resizeCorner = 10.0;
  return <Widget>[
    _FrameResizeZone(
      window: window,
      edge: DenialWindowResizeEdge.top,
      left: 0.0,
      top: 0.0,
      right: 0.0,
      height: resizeBand,
    ),
    if (margins.bottom > 0.0)
      _FrameResizeZone(
        window: window,
        edge: DenialWindowResizeEdge.bottom,
        left: 0.0,
        right: 0.0,
        bottom: 0.0,
        height: margins.bottom,
      ),
    if (margins.left > 0.0)
      _FrameResizeZone(
        window: window,
        edge: DenialWindowResizeEdge.left,
        left: 0.0,
        top: 0.0,
        bottom: 0.0,
        width: margins.left,
      ),
    if (margins.right > 0.0)
      _FrameResizeZone(
        window: window,
        edge: DenialWindowResizeEdge.right,
        top: 0.0,
        right: 0.0,
        bottom: 0.0,
        width: margins.right,
      ),
    _FrameResizeZone(
      window: window,
      edge: DenialWindowResizeEdge.topLeft,
      left: 0.0,
      top: 0.0,
      width: resizeCorner,
      height: resizeCorner,
    ),
    _FrameResizeZone(
      window: window,
      edge: DenialWindowResizeEdge.topRight,
      top: 0.0,
      right: 0.0,
      width: resizeCorner,
      height: resizeCorner,
    ),
    if (margins.bottom > 0.0 && margins.left > 0.0)
      _FrameResizeZone(
        window: window,
        edge: DenialWindowResizeEdge.bottomLeft,
        left: 0.0,
        bottom: 0.0,
        width: resizeCorner,
        height: resizeCorner,
      ),
    if (margins.bottom > 0.0 && margins.right > 0.0)
      _FrameResizeZone(
        window: window,
        edge: DenialWindowResizeEdge.bottomRight,
        right: 0.0,
        bottom: 0.0,
        width: resizeCorner,
        height: resizeCorner,
      ),
  ];
}

BoxDecoration _buildWindowBarDecoration(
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

TextStyle _resolveWindowTitleTextStyle(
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
        offset: Offset(
          0,
          spec.titleShadowOffsetY == 0 ? 1.0 : spec.titleShadowOffsetY,
        ),
        blurRadius: spec.titleShadowBlur,
      ),
    );
  }
  return KitTypography.caption.copyWith(
    fontFamily: spec.titleFontFamily,
    fontSize: spec.titleFontSize,
    fontWeight: weight,
    letterSpacing: spec.buttonStyle == KitWindowButtonStyle.trafficLights
        ? -0.1
        : null,
    color: Color(palette.textArgb),
    decoration: TextDecoration.none,
    shadows: shadows.isEmpty ? null : shadows,
  );
}

/// Builds the outer border strips and bevel lines surrounding a decorated window.
List<Widget> _buildWindowFrameEdges({
  required DenialWindowFrameMargins margins,
  required double topBorder,
  required KitWindowFrameSpec spec,
  required KitWindowFramePalette palette,
  required bool maximized,
  double? topRadiusOverride,
  double? bottomRadiusOverride,
}) {
  final borderColor = Color(palette.borderArgb);
  final innerColor = palette.innerBorderArgb != null
      ? Color(palette.innerBorderArgb!)
      : null;
  final outerColor = palette.outerBorderArgb != null
      ? Color(palette.outerBorderArgb!)
      : null;
  final isAero = spec.material == KitWindowFrameMaterial.aeroGlass;
  final keepMaximizedCorners = spec.cornerRadiusTop > 0.0;
  final topRadius = (maximized && !keepMaximizedCorners)
      ? 0.0
      : (topRadiusOverride ?? spec.cornerRadiusTop);
  final bottomRadius = (maximized && !keepMaximizedCorners)
      ? 0.0
      : (bottomRadiusOverride ?? spec.cornerRadiusBottom);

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

/// Gradient frame border ring painted for Niri/Material borderGradient specs.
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

/// Diagonal specular gloss streaks painted over `aeroGlass` title bars.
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

enum _CaptionGlyph { minimize, maximize, restore, zoomPlus, close }

class _TrafficLightButton extends StatefulWidget {
  const _TrafficLightButton({
    required this.role,
    required this.glyph,
    required this.color,
    required this.glyphColor,
    required this.diameter,
    required this.active,
    required this.showGlyph,
    required this.interactive,
    required this.semanticLabel,
    required this.onPressed,
    this.onHoverChanged,
    this.onSecondaryPressed,
    super.key,
  });

  final MacTrafficLightRole role;
  final MacTrafficLightGlyph glyph;
  final Color color;
  final Color glyphColor;
  final double diameter;
  final bool active;
  final bool showGlyph;
  final bool interactive;
  final String semanticLabel;
  final VoidCallback onPressed;
  final ValueChanged<bool>? onHoverChanged;
  final VoidCallback? onSecondaryPressed;

  @override
  State<_TrafficLightButton> createState() => _TrafficLightButtonState();
}

class _TrafficLightButtonState extends State<_TrafficLightButton> {
  bool _pressed = false;
  PointerDeviceKind _lastPointerKind = PointerDeviceKind.mouse;

  bool get _isDirectTouch =>
      _lastPointerKind == PointerDeviceKind.touch ||
      _lastPointerKind == PointerDeviceKind.stylus;

  @override
  Widget build(BuildContext context) {
    Widget btn = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) => _lastPointerKind = e.kind,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.interactive
            ? (details) {
                _lastPointerKind = details.kind ?? _lastPointerKind;
                if (!_isDirectTouch) setState(() => _pressed = true);
              }
            : null,
        onTapUp: widget.interactive
            ? (_) => setState(() => _pressed = false)
            : null,
        onTapCancel: widget.interactive
            ? () => setState(() => _pressed = false)
            : null,
        onTap: widget.interactive
            ? () {
                // Direct touch opens the enlarged macOS glass capsule on
                // the cluster instead of blind-firing a compact dot.
                if (_isDirectTouch) return;
                widget.onPressed();
              }
            : null,
        onSecondaryTap: widget.interactive ? widget.onSecondaryPressed : null,
        child: SizedBox(
          width: widget.diameter,
          height: 32,
          child: Center(
            child: MacTrafficLightOrb(
              role: widget.role,
              glyph: widget.glyph,
              baseColor: widget.color,
              fallbackGlyphColor: widget.glyphColor,
              diameter: widget.diameter,
              active: widget.active,
              pressed: _pressed && widget.interactive,
              showGlyph: widget.showGlyph,
            ),
          ),
        ),
      ),
    );
    if (widget.onHoverChanged != null) {
      btn = MouseRegion(
        onEnter: (_) => widget.onHoverChanged!(true),
        onExit: (_) => widget.onHoverChanged!(false),
        child: btn,
      );
    }
    return Semantics(button: true, label: widget.semanticLabel, child: btn);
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
    super.key,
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
          // Authentic macOS opposed diagonal arrows inside the green zoom disc.
          final fillPaint = Paint()
            ..color = color
            ..style = PaintingStyle.fill;
          final tl = Path()
            ..moveTo(rect.left, rect.top)
            ..lineTo(rect.left + rect.width * 0.62, rect.top)
            ..lineTo(rect.left, rect.top + rect.height * 0.62)
            ..close();
          final br = Path()
            ..moveTo(rect.right, rect.bottom)
            ..lineTo(rect.right - rect.width * 0.62, rect.bottom)
            ..lineTo(rect.right, rect.bottom - rect.height * 0.62)
            ..close();
          canvas.drawPath(tl, fillPaint);
          canvas.drawPath(br, fillPaint);
        } else {
          canvas.drawRect(rect, paint);
        }
      case _CaptionGlyph.restore:
        if (compact) {
          final cx = size.width / 2;
          final cy = size.height / 2;
          final fillPaint = Paint()
            ..color = color
            ..style = PaintingStyle.fill;
          final inwardTl = Path()
            ..moveTo(cx - 0.3, cy - 0.3)
            ..lineTo(rect.left, cy - 0.3)
            ..lineTo(cx - 0.3, rect.top)
            ..close();
          final inwardBr = Path()
            ..moveTo(cx + 0.3, cy + 0.3)
            ..lineTo(rect.right, cy + 0.3)
            ..lineTo(cx + 0.3, rect.bottom)
            ..close();
          canvas.drawPath(inwardTl, fillPaint);
          canvas.drawPath(inwardBr, fillPaint);
        } else {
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
        }
      case _CaptionGlyph.zoomPlus:
        final cx = size.width / 2;
        final cy = size.height / 2;
        canvas.drawLine(Offset(rect.left, cy), Offset(rect.right, cy), paint);
        canvas.drawLine(Offset(cx, rect.top), Offset(cx, rect.bottom), paint);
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
