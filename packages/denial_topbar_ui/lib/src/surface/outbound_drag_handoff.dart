import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import 'package:denial_design/kit_haptics.dart';
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart' show shellControllerProvider;
import 'package:denial_flutter_sdk/system_services.dart'
    show clipboardHistoryServiceProvider;
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellDragEndOutcome,
        ShellDragPayload,
        ShellDragPayloadKind,
        ShellDragPoint,
        shellCrossSurfaceDragBus;
import 'package:denial_services/outbound_drag.dart' show ShellOutboundDrag;
import 'package:denial_services/outbound_drag_helpers.dart'
    show shouldArmExternalDragHandoff;
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;

/// Bridges single-gesture shell drags (`file`, `dockFile`, `text`) seamlessly
/// into Denial's compositor-owned Wayland / XWayland drag session the moment
/// the user aims over a visible external application window.
///
/// Keeps shell-to-shell drags (Screenshot -> Island / Dock / Wallpaper) 100%
/// inside the lightweight Flutter bus without touching clipboard history, while
/// making shell-to-app drags (Screenshot / Island / Dock Stack -> Chrome,
/// VS Code, Nautilus, Chat) work in one continuous macOS gesture.
class ShellOutboundDragHandoffController {
  ShellOutboundDragHandoffController({
    required this.ref,
    required this.services,
    required this.monitorId,
    required this.outputBoundsOf,
    required this.isMounted,
  });

  final WidgetRef ref;
  final ShellServices services;
  final int monitorId;
  final Rect Function() outputBoundsOf;
  final bool Function() isMounted;

  Timer? _dwellTimer;
  ShellDragPoint? _lastPt;
  DateTime? _lastPtTime;
  bool _handoffInFlight = false;

  void start() {
    shellCrossSurfaceDragBus.addListener(_onBusChanged);
  }

  void dispose() {
    shellCrossSurfaceDragBus.removeListener(_onBusChanged);
    _reset();
  }

  void _reset() {
    _dwellTimer?.cancel();
    _dwellTimer = null;
    _lastPt = null;
    _lastPtTime = null;
  }

  bool _isOutboundEligible(ShellDragPayload payload) {
    if (payload.kind == ShellDragPayloadKind.file ||
        payload.kind == ShellDragPayloadKind.dockFile) {
      return payload.filePaths.isNotEmpty;
    }
    if (payload.kind == ShellDragPayloadKind.text) {
      return payload.textPayload?.trim().isNotEmpty ?? false;
    }
    return false;
  }

  bool _isOverExternalAppWindow(Offset pt) {
    final bounds = outputBoundsOf();
    if (!bounds.contains(pt)) return false;
    final shell = ref.read(shellControllerProvider);
    final activeWs = ref.read(services.workspace(monitorId)).active;
    for (final w in shell.openAppWindows) {
      if (!w.isUserApp || w.minimized) continue;
      if (w.monitorId != monitorId) continue;
      if (activeWs > 0 && w.workspaceId > 0 && w.workspaceId != activeWs) {
        continue;
      }
      final g = w.geometry;
      if (g == null || g.width <= 16 || g.height <= 16) continue;
      if (g.contains(pt)) return true;
    }
    return false;
  }

  void _onBusChanged() {
    if (!isMounted() || _handoffInFlight) return;
    final payload = shellCrossSurfaceDragBus.activePayload;
    final pt = shellCrossSurfaceDragBus.pointer;
    final origin = shellCrossSurfaceDragBus.origin;
    if (payload == null ||
        pt == null ||
        origin == null ||
        !_isOutboundEligible(payload)) {
      _reset();
      return;
    }

    final bounds = outputBoundsOf();
    final offset = Offset(pt.dx, pt.dy);
    if (!bounds.contains(offset)) {
      _dwellTimer?.cancel();
      _dwellTimer = null;
      return;
    }

    final now = DateTime.now();
    var speed = 0.0;
    if (_lastPt != null && _lastPtTime != null) {
      final dtMs = now.difference(_lastPtTime!).inMilliseconds;
      if (dtMs > 0 && dtMs < 250) {
        final dx = pt.dx - _lastPt!.dx;
        final dy = pt.dy - _lastPt!.dy;
        final dist = math.sqrt(dx * dx + dy * dy);
        speed = dist * 1000.0 / dtMs;
      }
    }
    _lastPt = pt;
    _lastPtTime = now;

    final armed = shouldArmExternalDragHandoff(
      pointerX: pt.dx,
      pointerY: pt.dy,
      originX: origin.dx,
      originY: origin.dy,
      screenTop: bounds.top,
      screenBottom: bounds.bottom,
      speedPxPerSec: speed,
      hasShellHover: shellCrossSurfaceDragBus.hover != null,
      overExternalWindow: _isOverExternalAppWindow(offset),
    );
    if (!armed) {
      _dwellTimer?.cancel();
      _dwellTimer = null;
      return;
    }
    if (_dwellTimer?.isActive ?? false) return;
    _dwellTimer = Timer(const Duration(milliseconds: 150), () {
      _dwellTimer = null;
      unawaited(_commitHandoff());
    });
  }

  Future<void> _commitHandoff() async {
    if (!isMounted() || _handoffInFlight) return;
    final payload = shellCrossSurfaceDragBus.activePayload;
    final pt = shellCrossSurfaceDragBus.pointer;
    if (payload == null ||
        pt == null ||
        shellCrossSurfaceDragBus.hover != null ||
        !_isOutboundEligible(payload) ||
        !_isOverExternalAppWindow(Offset(pt.dx, pt.dy))) {
      return;
    }
    _handoffInFlight = true;
    try {
      final service = ref.read(clipboardHistoryServiceProvider);
      final ok = payload.filePaths.isNotEmpty
          ? await ShellOutboundDrag.startForFiles(service, payload.filePaths)
          : (payload.textPayload != null
                ? await ShellOutboundDrag.startForText(
                    service,
                    payload.textPayload!,
                  )
                : false);
      if (ok &&
          isMounted() &&
          shellCrossSurfaceDragBus.activePayload == payload) {
        KitHaptics.click();
        shellCrossSurfaceDragBus.endDrag(
          commit: false,
          outcomeOverride: ShellDragEndOutcome.dropped,
        );
      }
    } finally {
      _handoffInFlight = false;
    }
  }
}
