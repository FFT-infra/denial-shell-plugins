import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:denial_design/continuous_corners.dart';
import 'package:denial_design/kit_dock_minimize_prefs.dart';
import 'package:denial_flutter_sdk/models.dart' show DenialWindow;
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart' show shellControllerProvider;
import 'package:denial_services/dock_minimize_bridge.dart';
import 'package:denial_services/genie_mesh_math.dart';
import 'package:flutter/material.dart' show Colors;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Optional debug freeze state triggered via IPC (`genie_demo <t|clear>`) for
/// deterministic 3K visual inspection of Genie curves on live hardware.
final ValueNotifier<({int monitorId, double progress, String mode})?>
    debugGeniePreview =
    ValueNotifier<({int monitorId, double progress, String mode})?>(null);

class _ActiveMinimizeFlight {
  _ActiveMinimizeFlight({
    required this.windowId,
    required this.appId,
    required this.windowRect,
    required this.targetRect,
    required this.edge,
    required this.effectMode,
    required this.minimizing,
    required this.controller,
  });

  final int windowId;
  final String appId;
  final GenieRect windowRect;
  final GenieRect targetRect;
  final GenieDockEdge edge;
  final String effectMode;
  final bool minimizing;
  final AnimationController controller;
}

/// Full-screen click-through `aboveWindows` overlay rendering 120Hz macOS
/// Genie (Magic Lamp) and Scale minimize/unminimize animations into the Dock.
///
/// Zero-idle: holds no running tickers when no flight is active or when
/// [kitDockMinimizeEffect] is `'off'`.
class DockMinimizeGenieOverlay extends ConsumerStatefulWidget {
  const DockMinimizeGenieOverlay({
    required this.monitorId,
    required this.outputRect,
    required this.services,
    super.key,
  });

  final int monitorId;
  final Rect outputRect;
  final ShellServices services;

  @override
  ConsumerState<DockMinimizeGenieOverlay> createState() =>
      _DockMinimizeGenieOverlayState();
}

class _DockMinimizeGenieOverlayState
    extends ConsumerState<DockMinimizeGenieOverlay>
    with TickerProviderStateMixin {
  final Map<int, bool> _knownMinimized = <int, bool>{};
  final Map<int, GenieRect> _cachedWindowRects = <int, GenieRect>{};
  final Map<int, _ActiveMinimizeFlight> _flights =
      <int, _ActiveMinimizeFlight>{};

  @override
  void initState() {
    super.initState();
    kitDockMinimizeEffect.addListener(_onPrefChanged);
    kitDockMinimizeIntoAppIcon.addListener(_onPrefChanged);
    debugGeniePreview.addListener(_onPrefChanged);
    _syncWindows(
      ref.read(shellControllerProvider).openAppWindows,
      triggerFlights: false,
    );
  }

  @override
  void dispose() {
    kitDockMinimizeEffect.removeListener(_onPrefChanged);
    kitDockMinimizeIntoAppIcon.removeListener(_onPrefChanged);
    debugGeniePreview.removeListener(_onPrefChanged);
    for (final flight in _flights.values) {
      DockMinimizeBridge.setAnimating(flight.windowId, false);
      flight.controller.dispose();
    }
    _flights.clear();
    super.dispose();
  }

  void _onPrefChanged() {
    if (mounted) setState(() {});
  }

  GenieRect _localRectFor(DenialWindow w) {
    final g = w.geometry;
    if (g != null && g.width > 16 && g.height > 16) {
      return GenieRect(
        g.left - widget.outputRect.left,
        g.top - widget.outputRect.top,
        g.width,
        g.height,
      );
    }
    final ow = math.max(320.0, widget.outputRect.width);
    final oh = math.max(240.0, widget.outputRect.height);
    return GenieRect(ow * 0.18, oh * 0.14, ow * 0.64, oh * 0.68);
  }

  ({GenieRect target, GenieDockEdge edge}) _resolveDestination(
    int windowId,
    String appId,
  ) {
    final published = DockMinimizeBridge.targetsFor(widget.monitorId);
    if (published != null) {
      final globalRect = published.resolveTarget(
        windowId: windowId,
        appId: appId,
        minimizeIntoAppIcon: kitDockMinimizeIntoAppIcon.value,
      );
      return (
        target: GenieRect(
          globalRect.left - widget.outputRect.left,
          globalRect.top - widget.outputRect.top,
          math.max(24.0, globalRect.width),
          math.max(24.0, globalRect.height),
        ),
        edge: published.edge,
      );
    }
    final ow = widget.outputRect.width;
    final oh = widget.outputRect.height;
    return (
      target: GenieRect(ow * 0.62, oh - 66, 56, 56),
      edge: GenieDockEdge.bottom,
    );
  }

  void _syncWindows(
    List<DenialWindow> openWindows, {
    required bool triggerFlights,
  }) {
    final effect = kitDockMinimizeEffect.value;
    final present = <int>{};
    var startedAny = false;
    for (final w in openWindows) {
      if (!w.isUserApp || w.monitorId != widget.monitorId) continue;
      final id = w.windowId;
      present.add(id);
      if (!w.minimized && w.geometry != null && w.geometry!.width > 16) {
        _cachedWindowRects[id] = _localRectFor(w);
      }
      final prev = _knownMinimized[id];
      _knownMinimized[id] = w.minimized;
      if (!triggerFlights || prev == null || prev == w.minimized) continue;
      if (effect == DockMinimizeEffectMode.off) continue;

      final winRect = _cachedWindowRects[id] ?? _localRectFor(w);
      final dest = _resolveDestination(id, w.appId);
      _startFlight(
        windowId: id,
        appId: w.appId,
        windowRect: winRect,
        targetRect: dest.target,
        edge: dest.edge,
        effectMode: effect,
        minimizing: w.minimized,
      );
      startedAny = true;
    }
    _knownMinimized.removeWhere((id, _) => !present.contains(id));
    _cachedWindowRects.removeWhere(
      (id, _) => !present.contains(id) && !_flights.containsKey(id),
    );
    if (startedAny && mounted) {
      setState(() {});
    }
  }

  void _startFlight({
    required int windowId,
    required String appId,
    required GenieRect windowRect,
    required GenieRect targetRect,
    required GenieDockEdge edge,
    required String effectMode,
    required bool minimizing,
  }) {
    final existing = _flights.remove(windowId);
    if (existing != null) {
      existing.controller.dispose();
    }
    final duration = Duration(milliseconds: kitDockMinimizeDurationMs.value);
    final ctrl = AnimationController(
      vsync: this,
      duration: duration,
      value: minimizing ? 0.0 : 1.0,
    );
    final flight = _ActiveMinimizeFlight(
      windowId: windowId,
      appId: appId,
      windowRect: windowRect,
      targetRect: targetRect,
      edge: edge,
      effectMode: effectMode,
      minimizing: minimizing,
      controller: ctrl,
    );
    _flights[windowId] = flight;
    DockMinimizeBridge.setAnimating(windowId, true);

    void finish() {
      if (!mounted) return;
      if (_flights[windowId] == flight) {
        _flights.remove(windowId);
        DockMinimizeBridge.setAnimating(windowId, false);
        ctrl.dispose();
        setState(() {});
      }
    }

    ctrl.addStatusListener((status) {
      if (minimizing && status == AnimationStatus.completed) finish();
      if (!minimizing && status == AnimationStatus.dismissed) finish();
    });
    if (minimizing) {
      unawaited(ctrl.forward());
    } else {
      unawaited(ctrl.reverse());
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<List<DenialWindow>>(
      shellControllerProvider.select((s) => s.openAppWindows),
      (_, next) => _syncWindows(next, triggerFlights: true),
    );

    final dbg = debugGeniePreview.value;
    final hasDebug = dbg != null && dbg.monitorId == widget.monitorId;
    if (_flights.isEmpty && !hasDebug) return const SizedBox.shrink();

    final openWindows = hasDebug
        ? ref.read(shellControllerProvider).openAppWindows
        : const <DenialWindow>[];

    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          for (final flight in _flights.values)
            AnimatedBuilder(
              animation: flight.controller,
              builder: (context, _) => _buildFlightFrame(
                context,
                windowRect: flight.windowRect,
                targetRect: flight.targetRect,
                edge: flight.edge,
                effectMode: flight.effectMode,
                progress: flight.controller.value,
                content: widget.services.buildWindowPreview(
                  context,
                  flight.windowId,
                ),
              ),
            ),
          if (hasDebug) _buildDebugGenieFrame(context, dbg, openWindows),
        ],
      ),
    );
  }

  Widget _buildDebugGenieFrame(
    BuildContext context,
    ({int monitorId, double progress, String mode}) dbg,
    List<DenialWindow> openWindows,
  ) {
    final ow = widget.outputRect.width;
    final oh = widget.outputRect.height;
    final sampleWin = openWindows
        .where((w) => w.isUserApp && w.monitorId == widget.monitorId)
        .firstOrNull;
    final winRect = sampleWin != null
        ? _localRectFor(sampleWin)
        : GenieRect(ow * 0.22, oh * 0.14, ow * 0.56, oh * 0.58);
    final dest = _resolveDestination(
      sampleWin?.windowId ?? -1,
      sampleWin?.appId ?? '',
    );
    final content = sampleWin != null
        ? widget.services.buildWindowPreview(context, sampleWin.windowId)
        : DecoratedBox(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[Color(0xFF2B6CB0), Color(0xFF1A365D)],
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.35),
                width: 1.5,
              ),
            ),
          );
    return _buildFlightFrame(
      context,
      windowRect: winRect,
      targetRect: dest.target,
      edge: dest.edge,
      effectMode: dbg.mode,
      progress: dbg.progress,
      content: content,
    );
  }

  Widget _buildFlightFrame(
    BuildContext context, {
    required GenieRect windowRect,
    required GenieRect targetRect,
    required GenieDockEdge edge,
    required String effectMode,
    required double progress,
    required Widget content,
  }) {
    if (effectMode == DockMinimizeEffectMode.scale) {
      final frame = computeScaleMinimizeFrame(
        windowRect: windowRect,
        targetRect: targetRect,
        t: progress,
      );
      return Positioned(
        left: frame.rect.left,
        top: frame.rect.top,
        width: frame.rect.width,
        height: frame.rect.height,
        child: Opacity(
          opacity: frame.opacity,
          child: Container(
            decoration: ShapeDecoration(
              shape: ContinuousCorners(radius: frame.radius),
              shadows: const <BoxShadow>[
                BoxShadow(
                  color: Color(0x36000000),
                  blurRadius: 20,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: content,
          ),
        ),
      );
    }

    // Authentic 2-phase Genie funnel with exact projective trapezoid slices.
    final slices = computeGenieSlices(
      windowRect: windowRect,
      targetRect: targetRect,
      edge: edge,
      t: progress,
      sliceCount: 22,
    );
    if (slices.isEmpty) return const SizedBox.shrink();

    final fadeOut = progress > 0.90
        ? (1.0 - (progress - 0.90) / 0.10).clamp(0.0, 1.0)
        : 1.0;

    return Opacity(
      opacity: fadeOut,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          for (final slice in slices)
            _buildGenieSliceWidget(
              slice: slice,
              windowRect: windowRect,
              content: content,
            ),
        ],
      ),
    );
  }

  Widget _buildGenieSliceWidget({
    required GenieSlice slice,
    required GenieRect windowRect,
    required Widget content,
  }) {
    if (slice.verticalAxis) {
      final stripH = math.max(
        1.0,
        (slice.texEnd - slice.texStart) * windowRect.height,
      );
      final srcOffsetY = slice.texStart * windowRect.height;
      final raw = computeHorizontalTrapezoidMatrix4(
        srcW: windowRect.width,
        srcH: stripH,
        x0L: slice.crossStart0,
        x0R: slice.crossEnd0,
        y0: slice.mainStart,
        x1L: slice.crossStart1,
        x1R: slice.crossEnd1,
        y1: slice.mainEnd,
      );
      return Positioned(
        left: 0,
        top: 0,
        width: windowRect.width,
        height: stripH,
        child: Transform(
          transform: Matrix4.fromFloat64List(Float64List.fromList(raw)),
          alignment: Alignment.topLeft,
          child: ClipRect(
            child: OverflowBox(
              alignment: Alignment.topLeft,
              minWidth: windowRect.width,
              maxWidth: windowRect.width,
              minHeight: windowRect.height,
              maxHeight: windowRect.height,
              child: Transform.translate(
                offset: Offset(0, -srcOffsetY),
                child: SizedBox(
                  width: windowRect.width,
                  height: windowRect.height,
                  child: content,
                ),
              ),
            ),
          ),
        ),
      );
    }

    final stripW = math.max(
      1.0,
      (slice.texEnd - slice.texStart) * windowRect.width,
    );
    final srcOffsetX = slice.texStart * windowRect.width;
    final raw = computeVerticalTrapezoidMatrix4(
      srcW: stripW,
      srcH: windowRect.height,
      x0: slice.mainStart,
      y0T: slice.crossStart0,
      y0B: slice.crossEnd0,
      x1: slice.mainEnd,
      y1T: slice.crossStart1,
      y1B: slice.crossEnd1,
    );
    return Positioned(
      left: 0,
      top: 0,
      width: stripW,
      height: windowRect.height,
      child: Transform(
        transform: Matrix4.fromFloat64List(Float64List.fromList(raw)),
        alignment: Alignment.topLeft,
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: windowRect.width,
            maxWidth: windowRect.width,
            minHeight: windowRect.height,
            maxHeight: windowRect.height,
            child: Transform.translate(
              offset: Offset(-srcOffsetX, 0),
              child: SizedBox(
                width: windowRect.width,
                height: windowRect.height,
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
