import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:denial_design/kit_layer.dart'
    show forceCloseKitLayer, kitOpenPanel, kitSceneRect;
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/kit_window_app_rules.dart';
import 'package:denial_flutter_sdk/input.dart'
    show
        ShellInputRegion,
        ShellPointerPolicy,
        shellClientPointerPressesProvider;
import 'package:denial_flutter_sdk/models.dart'
    show DenialWindow, DenialWindowPlace, PanelEdge;
import 'package:denial_flutter_sdk/shell.dart' show userAppWindowsProvider;
import 'package:denial_flutter_sdk/state.dart'
    show denialBridgeProvider, displayLayoutProvider, shellControllerProvider;
import 'package:denial_flutter_sdk/surfaces.dart'
    show ShellServices, ShellSurfaceEnvironment;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart' show HardwareKeyboard, KeyEvent;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_settings.dart' show BarSettings, BarSide;
import 'shell_manifest_work_area.dart' show resolveBarStripPanelEdge;
import 'shell_window_color_probe.dart'
    show kitWindowAppRules, kitWindowSampledColors, lookupWindowSampledColor;
import 'shell_window_frame_tiling.dart';
import 'shell_window_frame_touch.dart';
import 'shell_window_frame_traffic_orb.dart';

/// Output names currently revealing their top menu bar and fullscreen window
/// titlebar in response to top-edge pointer hover or touch swipe.
final ValueNotifier<Set<String>> kitFullscreenTopRevealedOutputs =
    ValueNotifier<Set<String>>(const <String>{});

/// Output names whose revealed fullscreen Menu Bar is currently hovered by the
/// pointer, preventing premature auto-hide while browsing menus or tray items.
final ValueNotifier<Set<String>> kitFullscreenMenuBarHoveredOutputs =
    ValueNotifier<Set<String>>(const <String>{});

/// Updates Menu Bar hover state for [outputName] during fullscreen top reveal.
void setFullscreenMenuBarHovered(String outputName, bool hovered) {
  final current = kitFullscreenMenuBarHoveredOutputs.value;
  if (current.contains(outputName) == hovered) return;
  final next = Set<String>.from(current);
  if (hovered) {
    next.add(outputName);
  } else {
    next.remove(outputName);
  }
  kitFullscreenMenuBarHoveredOutputs.value = Set<String>.unmodifiable(next);
}

/// Computes the rendered height of the top Menu Bar on [env] so the sliding
/// fullscreen window titlebar docks flush directly beneath it (0px gap).
double resolveFullscreenMenuBarHeight({
  required ShellManifest manifest,
  required ShellSurfaceEnvironment env,
  required BarSettings barSettings,
}) {
  for (final raw in manifest.surfaces) {
    final s = raw.resolvedForOutput(env.output.name);
    if (!s.enabled ||
        s.layer != ShellSurfaceLayerSpec.aboveWindows ||
        s.role != ShellSurfaceRole.bar ||
        s.placement.edge != ShellSurfaceEdge.top) {
      continue;
    }
    if (shellSurfaceRuntime.isHidden(env.output.name, s.id)) continue;
    final isPrimaryBar = s.slot == 'primaryBar';
    final inst = shellSurfaceInstances.byId(s.id);
    if (inst != null && !inst.enabled) continue;
    final monOv = isPrimaryBar
        ? kitBarMonitorOverrides.of(env.output.name)
        : KitBarMonitorOverride.empty;
    final applyMon =
        isPrimaryBar && (!kitMonitorSyncEnabled.value || monOv.hasOverrides);
    if (applyMon && monOv.hidden) continue;
    final configuredSide = applyMon && monOv.barSide != null
        ? BarSide.parse(monOv.barSide)
        : (inst != null
              ? BarSide.parse(inst.edge.name)
              : barSettings.barSide);
    final isOverride = shellManifestRegistry.activeOverrideId != null;
    final side = resolveBarStripPanelEdge(
      surface: s,
      configuredSide: configuredSide,
      layout: env.settings.layout,
      isOverrideActive: isOverride || !isPrimaryBar,
    );
    if (side != PanelEdge.top) continue;
    final lockThickness = s.config['lockThickness'] == true;
    final base = (applyMon && monOv.barHeight != null)
        ? monOv.barHeight!
        : (inst?.thickness ??
              ((!isPrimaryBar || (isOverride && lockThickness)) &&
                      s.placement.thickness > 0
                  ? s.placement.thickness
                  : (barSettings.barHeight ??
                        (s.placement.thickness > 0
                            ? s.placement.thickness
                            : env.settings.layout.systemBarThickness))));
    return math.max(24.0, base + s.placement.insets.top + 5.0);
  }
  return 0.0;
}

/// Wraps the revealed top Menu Bar during fullscreen with a continuous
/// Liquid Glass frosted backing (matching the fullscreen window titlebar
/// directly beneath it) and hover tracking so leaving the Menu Bar cleanly
/// auto-hides both bars.
Widget wrapFullscreenRevealedTopBar({
  required BuildContext context,
  required String outputName,
  required double barHeight,
  required Widget child,
}) {
  final isDark = context.shellTheme.brightness == Brightness.dark;
  final glassColors = isDark
      ? const <Color>[Color(0xCC242730), Color(0xD41E2129)]
      : const <Color>[Color(0xD6F3F5F9), Color(0xDCEEF0F5)];
  final seamColor = isDark
      ? const Color(0x2E000000)
      : const Color(0x14000000);
  return Stack(
    fit: StackFit.expand,
    children: <Widget>[
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        height: barHeight,
        child: ShellInputRegion(
          debugLabel: 'denial_shell.fullscreen_menubar_bg',
          child: ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: glassColors,
                  ),
                  border: Border(
                    bottom: BorderSide(color: seamColor, width: 0.5),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      child,
      // Non-opaque translucent MouseRegion ABOVE child so entering/leaving ANY
      // pixel of y=0..barHeight (including opaque bar buttons) always updates
      // hover state while passing all clicks and hovers through to the bar.
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        height: barHeight,
        child: MouseRegion(
          opaque: false,
          hitTestBehavior: HitTestBehavior.translucent,
          onEnter: (_) => setFullscreenMenuBarHovered(outputName, true),
          onHover: (_) => setFullscreenMenuBarHovered(outputName, true),
          onExit: (_) => setFullscreenMenuBarHovered(outputName, false),
          child: const SizedBox.expand(),
        ),
      ),
    ],
  );
}

void _setFullscreenReveal(String outputName, bool revealed) {
  final current = kitFullscreenTopRevealedOutputs.value;
  final already = current.contains(outputName);
  if (already == revealed) return;
  final next = Set<String>.from(current);
  if (revealed) {
    next.add(outputName);
  } else {
    next.remove(outputName);
  }
  kitFullscreenTopRevealedOutputs.value = Set<String>.unmodifiable(next);
}

/// Authentic macOS-style fullscreen top-edge reveal controller and sliding
/// window titlebar hosted on `ShellSurfaceLayer.aboveWindows`.
///
/// While [environment.fullscreen] is true:
/// - Places an invisible 3px top-edge hover/touch sensor along the top of the
///   output (zero visual footprint, zero workArea reservation).
/// - On top-edge dwell (~120ms) or touch, reveals both the live top Menu Bar
///   (via [kitFullscreenTopRevealedOutputs]) and a matching fullscreen window
///   titlebar directly beneath it with 14pt macOS traffic lights, green
///   exit-fullscreen action, hover tiling popover, and touch capsule.
/// - Automatically hides both bars once the pointer leaves and no menu/panel
///   is open.
class ShellFullscreenTopReveal extends ConsumerStatefulWidget {
  const ShellFullscreenTopReveal({
    required this.environment,
    required this.services,
    required this.menuBarHeight,
    super.key,
  });

  final ShellSurfaceEnvironment environment;
  final ShellServices services;
  final double menuBarHeight;

  @override
  ConsumerState<ShellFullscreenTopReveal> createState() =>
      _ShellFullscreenTopRevealState();
}

class _ShellFullscreenTopRevealState
    extends ConsumerState<ShellFullscreenTopReveal> {
  static const String _tilePopoverKey = 'denial_shell.fs_window_tile_popover';
  static const String _touchCapsuleKey = 'denial_shell.fs_window_touch_capsule';

  final GlobalKey _zoomKey = GlobalKey(debugLabel: 'fs-reveal-zoom');
  final GlobalKey _clusterKey = GlobalKey(debugLabel: 'fs-reveal-cluster');
  final TrafficLightTouchScrubController _touchScrub =
      TrafficLightTouchScrubController();

  bool _revealed = false;
  bool _edgeHovered = false;
  bool _barHovered = false;
  bool _globalRouteActive = false;
  bool _groupHovered = false;
  bool _zoomHovered = false;
  bool _popupAnchorHovered = false;
  bool _tileStripHovered = false;
  bool _tileStripOpen = false;
  int _tilePopoverEpoch = 0;
  VoidCallback? _closeTilePopover;

  bool _touchCapsuleOpen = false;
  int _touchCapsuleEpoch = 0;
  VoidCallback? _closeTouchCapsule;
  Offset? _touchDownOrigin;
  bool _touchScrubbed = false;

  Timer? _revealTimer;
  Timer? _hideTimer;
  Timer? _tileOpenTimer;
  Timer? _tileCloseTimer;
  StreamSubscription<Offset>? _cursorSub;
  bool _lastAlt = false;

  String get _outputName => widget.environment.output.name;

  bool _onHardwareKey(KeyEvent _) {
    if (!mounted || !_groupHovered) return false;
    final alt = HardwareKeyboard.instance.isAltPressed;
    if (alt != _lastAlt) {
      _lastAlt = alt;
      setState(() {});
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    kitStyle.addListener(_onChanged);
    kitWindowFrameOverride.addListener(_onChanged);
    kitWindowAppRules.addListener(_onChanged);
    kitWindowSampledColors.addListener(_onChanged);
    kitOpenPanel.addListener(_onOpenPanelChanged);
    kitFullscreenMenuBarHoveredOutputs.addListener(_onMenuBarHoverChanged);
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
    _syncCursorStream();
  }

  @override
  void didUpdateWidget(covariant ShellFullscreenTopReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.environment.output.name != _outputName) {
      _setFullscreenReveal(oldWidget.environment.output.name, false);
      setFullscreenMenuBarHovered(oldWidget.environment.output.name, false);
    }
    if (!widget.environment.fullscreen ||
        widget.environment.overview ||
        widget.environment.locked ||
        widget.environment.desktopVisible) {
      _hideImmediate();
    }
    _syncCursorStream();
  }

  void _syncCursorStream() {
    final env = widget.environment;
    final want =
        env.fullscreen &&
        !env.overview &&
        !env.locked &&
        !env.desktopVisible;
    if (want && _cursorSub == null) {
      _cursorSub = ref
          .read(denialBridgeProvider)
          .cursorPositions
          .listen(_onCompositorCursor);
    } else if (!want && _cursorSub != null) {
      unawaited(_cursorSub!.cancel());
      _cursorSub = null;
    }
  }

  /// Tracks Denial compositor's global cursor stream directly (like macOS
  /// SkyLight / `_NSFullScreenMenuBarCompanionController`), so leaving the
  /// revealed Menu Bar or Titlebar back into a fullscreen Wayland client
  /// window ALWAYS triggers auto-hide even when Flutter no longer receives
  /// `PointerHoverEvent`s.
  void _onCompositorCursor(Offset pos) {
    if (!mounted) return;
    final outRect = widget.environment.output.logicalRect;
    if (!outRect.contains(pos)) {
      if (_revealed) {
        _edgeHovered = false;
        _barHovered = false;
        setFullscreenMenuBarHovered(_outputName, false);
        _scheduleHide();
      }
      return;
    }
    final localY = pos.dy - outRect.top;
    if (!_revealed) {
      if (localY <= 3.0) {
        if (!_edgeHovered) {
          _edgeHovered = true;
          _scheduleReveal();
        }
      } else if (_edgeHovered) {
        _edgeHovered = false;
        _revealTimer?.cancel();
      }
      return;
    }
    final barH = kitStyle.value.effectiveWindowFrame.titleBarHeight.clamp(
      32.0,
      42.0,
    );
    final autohideLimit = widget.menuBarHeight + barH + 10.0;
    if (localY <= autohideLimit) {
      // Keep open while compositor reports pointer inside the top reveal band,
      // without falsely setting _barHovered (which belongs to Titlebar's own
      // MouseRegion so onExit never gets out of sync).
      _cancelHideTimer();
    } else {
      _edgeHovered = false;
      _barHovered = false;
      setFullscreenMenuBarHovered(_outputName, false);
      _scheduleHide();
    }
  }

  void _setGlobalRoute(bool active) {
    if (_globalRouteActive == active) return;
    _globalRouteActive = active;
    final router = GestureBinding.instance.pointerRouter;
    if (active) {
      router.addGlobalRoute(_onGlobalPointer);
    } else {
      router.removeGlobalRoute(_onGlobalPointer);
    }
  }

  void _onGlobalPointer(PointerEvent event) {
    if (!_revealed || !mounted) return;
    if (event is! PointerHoverEvent && event is! PointerMoveEvent) return;
    final outRect = widget.environment.output.logicalRect;
    if (!outRect.contains(event.position)) return;
    final barH = kitStyle.value.effectiveWindowFrame.titleBarHeight.clamp(
      32.0,
      42.0,
    );
    final localY = event.position.dy - outRect.top;
    final inRevealBand = localY <= widget.menuBarHeight + barH + 6.0;
    if (inRevealBand) {
      _cancelHideTimer();
    } else {
      _barHovered = false;
      setFullscreenMenuBarHovered(_outputName, false);
      _scheduleHide();
    }
  }

  @override
  void dispose() {
    unawaited(_cursorSub?.cancel());
    _cursorSub = null;
    _setGlobalRoute(false);
    _revealTimer?.cancel();
    _hideTimer?.cancel();
    _tileOpenTimer?.cancel();
    _tileCloseTimer?.cancel();
    _closeFloatingTilePopover();
    _closeTouchTrafficCapsule();
    _touchScrub.dispose();
    _setFullscreenReveal(_outputName, false);
    setFullscreenMenuBarHovered(_outputName, false);
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    kitFullscreenMenuBarHoveredOutputs.removeListener(_onMenuBarHoverChanged);
    kitOpenPanel.removeListener(_onOpenPanelChanged);
    kitStyle.removeListener(_onChanged);
    kitWindowFrameOverride.removeListener(_onChanged);
    kitWindowAppRules.removeListener(_onChanged);
    kitWindowSampledColors.removeListener(_onChanged);
    super.dispose();
  }

  bool get _menuBarHovered =>
      kitFullscreenMenuBarHoveredOutputs.value.contains(_outputName);

  void _cancelHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = null;
  }

  void _onMenuBarHoverChanged() {
    if (!_revealed) return;
    if (_menuBarHovered) {
      _cancelHideTimer();
    } else if (!_barHovered) {
      _scheduleHide();
    }
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  void _onOpenPanelChanged() {
    if (!_revealed) return;
    if (kitOpenPanel.value == null && !_menuBarHovered && !_barHovered) {
      _scheduleHide();
    } else if (kitOpenPanel.value != null) {
      _cancelHideTimer();
    }
  }

  void _revealNow() {
    _revealTimer?.cancel();
    _cancelHideTimer();
    // Always clear _edgeHovered because the 3px sensor unmounts while revealed.
    _edgeHovered = false;
    if (_revealed) return;
    setState(() {
      _revealed = true;
      _barHovered = false;
    });
    _setGlobalRoute(true);
    _setFullscreenReveal(_outputName, true);
    _hideTimer = Timer(const Duration(milliseconds: 900), () {
      _hideTimer = null;
      if (!mounted ||
          _menuBarHovered ||
          _barHovered ||
          _tileStripOpen ||
          _touchCapsuleOpen ||
          kitOpenPanel.value != null) {
        return;
      }
      _hideImmediate();
    });
  }

  void _hideImmediate() {
    _setGlobalRoute(false);
    _revealTimer?.cancel();
    _cancelHideTimer();
    _closeFloatingTilePopover();
    _closeTouchTrafficCapsule();
    setFullscreenMenuBarHovered(_outputName, false);
    if (_revealed) {
      if (mounted) {
        setState(() {
          _revealed = false;
          _edgeHovered = false;
          _barHovered = false;
          _groupHovered = false;
        });
      } else {
        _revealed = false;
      }
    }
    _setFullscreenReveal(_outputName, false);
  }

  void _scheduleReveal() {
    _cancelHideTimer();
    if (_revealed) return;
    _revealTimer?.cancel();
    _revealTimer = Timer(const Duration(milliseconds: 110), () {
      if (!mounted || !_edgeHovered) return;
      _revealNow();
    });
  }

  void _scheduleHide() {
    _revealTimer?.cancel();
    if (!_revealed) return;
    // Do NOT restart an already-running hide timer on continuous pointer
    // motion inside the fullscreen app.
    if (_hideTimer != null) return;
    _hideTimer = Timer(const Duration(milliseconds: 360), () {
      _hideTimer = null;
      if (!mounted ||
          _edgeHovered ||
          _menuBarHovered ||
          _barHovered ||
          _tileStripOpen ||
          _touchCapsuleOpen ||
          kitOpenPanel.value != null) {
        return;
      }
      _hideImmediate();
    });
  }

  DenialWindow? _resolveFullscreenWindow() {
    final windows = ref.watch(userAppWindowsProvider);
    final fgId = ref.watch(
      shellControllerProvider.select((s) => s.foregroundObjectId),
    );
    final monitorId = widget.environment.output.monitorId;
    DenialWindow? fallback;
    for (final w in windows) {
      if (w.monitorId != monitorId || w.minimized || !w.fullscreen) continue;
      if (w.objectId == fgId) return w;
      fallback ??= w;
    }
    return fallback;
  }

  Rect _resolveWorkAreaRect(int? monitorId) {
    final layout = ref.read(displayLayoutProvider);
    if (layout != null && layout.outputs.isNotEmpty) {
      for (final out in layout.outputs) {
        if (out.monitorId == monitorId) return layout.workAreaOf(out);
      }
      final main = layout.mainOutput ?? layout.outputs.first;
      return layout.workAreaOf(main);
    }
    return widget.environment.workArea;
  }

  Rect _resolveOutputRect(int? monitorId) {
    final layout = ref.read(displayLayoutProvider);
    if (layout != null && layout.outputs.isNotEmpty) {
      for (final out in layout.outputs) {
        if (out.monitorId == monitorId) return out.logicalRect;
      }
    }
    return widget.environment.output.logicalRect;
  }

  void _placeTile(DenialWindow win, WindowTilePreset preset) {
    final bridge = ref.read(denialBridgeProvider);
    _hideImmediate();
    if (preset == WindowTilePreset.maximize) {
      unawaited(bridge.placeWindow(win, const DenialWindowPlace.maximized()));
      return;
    }
    if (preset == WindowTilePreset.fullscreen) {
      unawaited(
        bridge.placeWindow(
          win,
          win.fullscreen
              ? const DenialWindowPlace.restore()
              : const DenialWindowPlace.fullscreen(),
        ),
      );
      return;
    }
    if (preset == WindowTilePreset.fullscreenLeft ||
        preset == WindowTilePreset.fullscreenRight) {
      final rect = computeWindowTileRect(
        _resolveOutputRect(win.monitorId),
        preset,
        topInset: 0.0,
        bottomInset: 0.0,
      );
      unawaited(bridge.placeWindow(win, DenialWindowPlace.free(rect)));
      return;
    }
    if (preset == WindowTilePreset.arrangeLeftRight ||
        preset == WindowTilePreset.arrangeThreePane ||
        preset == WindowTilePreset.arrangeQuarters) {
      final slots = computeWindowArrangeRects(
        _resolveWorkAreaRect(win.monitorId),
        preset,
      );
      final peers = <DenialWindow>[
        win,
        for (final w in ref.read(userAppWindowsProvider))
          if (w.objectId != win.objectId &&
              !w.minimized &&
              w.monitorId == win.monitorId)
            w,
      ];
      final count = math.min(slots.length, peers.length);
      for (var i = 0; i < count; i++) {
        unawaited(
          bridge.placeWindow(peers[i], DenialWindowPlace.free(slots[i])),
        );
      }
      return;
    }
    final rect = computeWindowTileRect(
      _resolveWorkAreaRect(win.monitorId),
      preset,
      topInset: 0.0,
      bottomInset: 0.0,
    );
    unawaited(bridge.placeWindow(win, DenialWindowPlace.free(rect)));
  }

  void _openFloatingTilePopover(DenialWindow win) {
    if (!mounted) return;
    final anchor = kitSceneRect(_zoomKey);
    if (anchor == null || anchor.isEmpty) return;
    _closeTouchTrafficCapsule();
    final theme = context.shellTheme;
    final epoch = ++_tilePopoverEpoch;
    _tileStripOpen = true;
    showWindowTilePopoverLayer(
      ref: ref,
      keyName: _tilePopoverKey,
      monitorId: win.monitorId,
      anchor: anchor,
      dark: theme.brightness == Brightness.dark,
      accent: kitStyle.value.accent(theme),
      maximized: false,
      onCloseHandle: (close) => _closeTilePopover = close,
      onAnchorHoverChanged: (v) {
        _popupAnchorHovered = v;
        if (v) {
          _tileCloseTimer?.cancel();
          _cancelHideTimer();
        } else {
          _scheduleTileStripClose();
        }
      },
      onPopoverHoverChanged: (v) {
        _tileStripHovered = v;
        if (v) {
          _tileCloseTimer?.cancel();
          _cancelHideTimer();
        } else {
          _scheduleTileStripClose();
        }
      },
      onAnchorTap: () {
        if (_tilePopoverEpoch == epoch) {
          _tileStripOpen = false;
          _popupAnchorHovered = false;
          _tileStripHovered = false;
          _closeTilePopover = null;
        }
        _exitFullscreen(win);
      },
      onDisposed: () {
        if (_tilePopoverEpoch == epoch) {
          _tileStripOpen = false;
          _popupAnchorHovered = false;
          _tileStripHovered = false;
          _closeTilePopover = null;
          if (!_barHovered && !_edgeHovered) _scheduleHide();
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
        _placeTile(win, preset);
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
    (close ?? () => forceCloseKitLayer(_tilePopoverKey))();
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

  void _openTouchTrafficCapsule(DenialWindow win, KitWindowFrameSpec spec) {
    if (!mounted) return;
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
      monitorId: win.monitorId,
      anchor: anchor,
      dark: dark,
      accent: accent,
      palette: activePalette,
      maximized: true,
      enableTile: spec.enableQuickTileOnZoom,
      scrubController: _touchScrub,
      onCloseHandle: (close) => _closeTouchCapsule = close,
      onDisposed: () {
        if (_touchCapsuleEpoch == epoch) {
          _touchCapsuleOpen = false;
          _closeTouchCapsule = null;
          _touchScrub.updatePointer(null);
          if (!_barHovered && !_edgeHovered) _scheduleHide();
        }
      },
      onAction: (action) {
        if (_touchCapsuleEpoch == epoch) {
          _touchCapsuleOpen = false;
          _closeTouchCapsule = null;
        }
        _runTouchAction(win, action);
      },
    );
  }

  void _closeTouchTrafficCapsule() {
    if (!_touchCapsuleOpen && _closeTouchCapsule == null) return;
    _touchCapsuleOpen = false;
    _touchScrub.updatePointer(null);
    final close = _closeTouchCapsule;
    _closeTouchCapsule = null;
    (close ?? () => forceCloseKitLayer(_touchCapsuleKey))();
  }

  void _runTouchAction(DenialWindow win, TrafficLightTouchAction action) {
    final bridge = ref.read(denialBridgeProvider);
    switch (action) {
      case TrafficLightTouchAction.close:
        _hideImmediate();
        bridge.closeWindow(win);
      case TrafficLightTouchAction.minimize:
        _hideImmediate();
        bridge.minimizeWindow(win);
      case TrafficLightTouchAction.zoom:
        _exitFullscreen(win);
      case TrafficLightTouchAction.tileMenu:
        _openFloatingTilePopover(win);
    }
  }

  void _exitFullscreen(DenialWindow win) {
    _hideImmediate();
    unawaited(
      ref
          .read(denialBridgeProvider)
          .placeWindow(win, const DenialWindowPlace.restore()),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(shellClientPointerPressesProvider, (_, _) {
      if (_revealed &&
          !_tileStripOpen &&
          !_touchCapsuleOpen &&
          kitOpenPanel.value == null) {
        _hideImmediate();
      }
    });
    final env = widget.environment;
    if (!env.fullscreen || env.overview || env.locked || env.desktopVisible) {
      return const SizedBox.shrink();
    }
    final fsWin = _resolveFullscreenWindow();
    if (fsWin == null) return const SizedBox.shrink();

    final theme = context.shellTheme;
    final systemDark = theme.brightness == Brightness.dark;
    final style = kitStyle.value;
    final spec = style.effectiveWindowFrame;
    final accent = style.accent(theme);
    final resolved = resolveAppWindowFramePalette(
      spec: spec,
      systemDark: systemDark,
      active: true,
      accentArgb: accent.toARGB32(),
      appId: fsWin.appId,
      sampledColorArgb: lookupWindowSampledColor(fsWin),
      state: kitWindowAppRules.value,
    );
    final palette = resolved.palette;
    final dark = resolved.isDark;
    final appliedColorArgb = resolved.appliedColorArgb;
    final barH = spec.titleBarHeight.clamp(32.0, 42.0);
    final menuH = widget.menuBarHeight;
    final title = fsWin.title.trim().isEmpty ? fsWin.appId : fsWin.title.trim();

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        // Passively observe clicks inside the fullscreen Wayland client so
        // clicking back into the fullscreen app immediately dismisses the bars.
        ShellInputRegion(
          debugLabel: 'denial_shell.fullscreen_client_press.$_outputName',
          active: _revealed,
          pointerPolicy: ShellPointerPolicy.none,
          observeClientPointerPresses: true,
          child: const SizedBox.shrink(),
        ),
        // Invisible 3px top-edge hover/touch sensor (active only while hidden,
        // so once revealed the live Menu Bar owns 100% of y=0..menuBarHeight).
        if (!_revealed)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 3.0,
            child: ShellInputRegion(
              debugLabel: 'denial_shell.fullscreen_top_sensor.$_outputName',
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (e) {
                  if (e.kind == PointerDeviceKind.touch ||
                      e.kind == PointerDeviceKind.stylus) {
                    _revealNow();
                  }
                },
                child: MouseRegion(
                  onEnter: (_) {
                    _edgeHovered = true;
                    _scheduleReveal();
                  },
                  onExit: (_) {
                    _edgeHovered = false;
                    _revealTimer?.cancel();
                  },
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        // Sliding fullscreen window titlebar directly beneath the revealed
        // Menu Bar.
        AnimatedPositioned(
          duration: const Duration(milliseconds: 190),
          curve: Curves.easeOutCubic,
          left: 0,
          right: 0,
          top: _revealed ? menuH : -(barH + 12.0),
          height: barH,
          child: IgnorePointer(
            ignoring: !_revealed,
            child: ShellInputRegion(
              debugLabel: 'denial_shell.fullscreen_titlebar.$_outputName',
              active: _revealed,
              child: MouseRegion(
                onEnter: (_) {
                  _barHovered = true;
                  _cancelHideTimer();
                },
                onHover: (_) {
                  _barHovered = true;
                  _cancelHideTimer();
                },
                onExit: (_) {
                  _barHovered = false;
                  _scheduleHide();
                },
                child: _buildRevealedTitlebar(
                  context,
                  win: fsWin,
                  spec: spec,
                  palette: palette,
                  dark: dark,
                  appliedColorArgb: appliedColorArgb,
                  title: title,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRevealedTitlebar(
    BuildContext context, {
    required DenialWindow win,
    required KitWindowFrameSpec spec,
    required KitWindowFramePalette palette,
    required bool dark,
    required int? appliedColorArgb,
    required String title,
  }) {
    final List<Color> glassColors;
    if (appliedColorArgb != null) {
      final base = Color(appliedColorArgb);
      final top = Color.lerp(base, const Color(0xFFFFFFFF), dark ? 0.06 : 0.12)!;
      glassColors = <Color>[
        top.withValues(alpha: 0.86),
        base.withValues(alpha: 0.90),
      ];
    } else {
      glassColors = dark
          ? const <Color>[Color(0xD61F222A), Color(0xDC191C23)]
          : const <Color>[Color(0xDDEEF0F5), Color(0xE3E6E9F0)];
    }
    final bottomHairline = dark
        ? const Color(0x52000000)
        : const Color(0x1E000000);
    final topRim = dark ? const Color(0x16FFFFFF) : const Color(0x66FFFFFF);
    final isTraffic = spec.buttonStyle == KitWindowButtonStyle.trafficLights;
    final showGlyphs = !spec.showGlyphsOnGroupHoverOnly ||
        _groupHovered ||
        _tileStripOpen;
    final diameter = spec.buttonWidth.clamp(12.0, 18.0);
    final altHeld = HardwareKeyboard.instance.isAltPressed;

    Widget controls;
    if (isTraffic) {
      controls = Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) {
          if (e.kind != PointerDeviceKind.touch &&
              e.kind != PointerDeviceKind.stylus) {
            return;
          }
          _touchDownOrigin = e.position;
          _touchScrubbed = false;
          _touchScrub.updatePointer(e.position);
          if (!_touchCapsuleOpen) {
            scheduleMicrotask(() {
              if (!mounted || _touchCapsuleOpen) return;
              _openTouchTrafficCapsule(win, spec);
            });
          }
        },
        onPointerMove: (e) {
          if (!_touchCapsuleOpen) return;
          if (e.kind != PointerDeviceKind.touch &&
              e.kind != PointerDeviceKind.stylus) {
            return;
          }
          final origin = _touchDownOrigin;
          if (origin != null && (e.position - origin).distance > 10.0) {
            _touchScrubbed = true;
          }
          _touchScrub.updatePointer(e.position);
        },
        onPointerUp: (e) {
          if (e.kind != PointerDeviceKind.touch &&
              e.kind != PointerDeviceKind.stylus) {
            return;
          }
          final scrubbed = _touchScrubbed;
          _touchDownOrigin = null;
          _touchScrubbed = false;
          if (!_touchCapsuleOpen) return;
          if (scrubbed) {
            final target = _touchScrub.hitTest(e.position);
            _closeTouchTrafficCapsule();
            if (target != null) _runTouchAction(win, target);
          } else {
            _touchScrub.updatePointer(null);
          }
        },
        child: MouseRegion(
          onEnter: (_) => setState(() => _groupHovered = true),
          onExit: (_) => setState(() => _groupHovered = false),
          child: Padding(
            key: _clusterKey,
            padding: EdgeInsets.only(left: spec.buttonEdgePadding, right: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _FsTrafficDot(
                  role: MacTrafficLightRole.close,
                  glyph: MacTrafficLightGlyph.close,
                  color: Color(palette.trafficCloseArgb),
                  fallbackGlyphColor: Color(palette.trafficGlyphArgb),
                  diameter: diameter,
                  showGlyph: showGlyphs,
                  semanticLabel: 'Close',
                  onTap: () {
                    _hideImmediate();
                    ref.read(denialBridgeProvider).closeWindow(win);
                  },
                ),
                SizedBox(width: spec.buttonGap),
                _FsTrafficDot(
                  role: MacTrafficLightRole.minimize,
                  glyph: MacTrafficLightGlyph.minimize,
                  color: Color(palette.trafficMinimizeArgb),
                  fallbackGlyphColor: Color(palette.trafficGlyphArgb),
                  diameter: diameter,
                  showGlyph: showGlyphs,
                  semanticLabel: 'Minimize',
                  onTap: () {
                    _hideImmediate();
                    ref.read(denialBridgeProvider).minimizeWindow(win);
                  },
                ),
                SizedBox(width: spec.buttonGap),
                MouseRegion(
                  onEnter: (_) {
                    _zoomHovered = true;
                    _tileCloseTimer?.cancel();
                    if (_tileStripOpen) return;
                    _tileOpenTimer?.cancel();
                    _tileOpenTimer = Timer(
                      const Duration(milliseconds: 300),
                      () {
                        if (!mounted || !_zoomHovered) return;
                        _openFloatingTilePopover(win);
                      },
                    );
                  },
                  onExit: (_) {
                    _zoomHovered = false;
                    _tileOpenTimer?.cancel();
                    _scheduleTileStripClose();
                  },
                  child: _FsTrafficDot(
                    key: _zoomKey,
                    role: MacTrafficLightRole.zoom,
                    glyph: altHeld
                        ? MacTrafficLightGlyph.zoomPlus
                        : MacTrafficLightGlyph.exitFullscreen,
                    color: Color(palette.trafficZoomArgb),
                    fallbackGlyphColor: Color(palette.trafficGlyphArgb),
                    diameter: diameter,
                    showGlyph: showGlyphs,
                    semanticLabel: 'Exit Full Screen',
                    onTap: () => _exitFullscreen(win),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } else {
      controls = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _FsPlainBtn(
              label: 'Exit Full Screen',
              symbol: '❐',
              color: Color(palette.textArgb),
              onTap: () => _exitFullscreen(win),
            ),
            const SizedBox(width: 6),
            _FsPlainBtn(
              label: 'Close',
              symbol: '×',
              color: Color(palette.textArgb),
              onTap: () {
                _hideImmediate();
                ref.read(denialBridgeProvider).closeWindow(win);
              },
            ),
          ],
        ),
      );
    }

    return DecoratedBox(
      decoration: const BoxDecoration(
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Color(0x28000000),
            blurRadius: 18,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: glassColors,
              ),
              border: Border(
                top: BorderSide(color: topRim, width: 0.5),
                bottom: BorderSide(color: bottomHairline, width: 0.75),
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onDoubleTap: () => _exitFullscreen(win),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 96),
                      child: Center(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: KitTypography.caption.copyWith(
                            fontSize: 13.0,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.1,
                            color: Color(palette.textArgb),
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Align(
                  alignment: spec.buttonSide == KitWindowCaptionSide.left
                      ? Alignment.centerLeft
                      : Alignment.centerRight,
                  child: controls,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FsTrafficDot extends StatefulWidget {
  const _FsTrafficDot({
    required this.role,
    required this.glyph,
    required this.color,
    required this.fallbackGlyphColor,
    required this.diameter,
    required this.showGlyph,
    required this.semanticLabel,
    required this.onTap,
    super.key,
  });

  final MacTrafficLightRole role;
  final MacTrafficLightGlyph glyph;
  final Color color;
  final Color fallbackGlyphColor;
  final double diameter;
  final bool showGlyph;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  State<_FsTrafficDot> createState() => _FsTrafficDotState();
}

class _FsTrafficDotState extends State<_FsTrafficDot> {
  bool _pressed = false;
  PointerDeviceKind _lastKind = PointerDeviceKind.mouse;

  @override
  Widget build(BuildContext context) {
    final directTouch =
        _lastKind == PointerDeviceKind.touch ||
        _lastKind == PointerDeviceKind.stylus;
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) => _lastKind = e.kind,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) {
            _lastKind = d.kind ?? _lastKind;
            if (!directTouch) setState(() => _pressed = true);
          },
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: () {
            if (directTouch) return;
            widget.onTap();
          },
          child: SizedBox(
            width: widget.diameter,
            height: 32,
            child: Center(
              child: MacTrafficLightOrb(
                role: widget.role,
                glyph: widget.glyph,
                baseColor: widget.color,
                fallbackGlyphColor: widget.fallbackGlyphColor,
                diameter: widget.diameter,
                active: true,
                pressed: _pressed,
                showGlyph: widget.showGlyph,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FsPlainBtn extends StatelessWidget {
  const _FsPlainBtn({
    required this.label,
    required this.symbol,
    required this.color,
    required this.onTap,
  });

  final String label;
  final String symbol;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: 28,
        height: 28,
        child: Center(
          child: Text(
            symbol,
            style: TextStyle(
              fontSize: 15,
              color: color,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ),
    ),
  );
}
