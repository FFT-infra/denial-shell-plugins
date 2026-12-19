import 'dart:async';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart'
    show denialBridgeProvider, shellControllerProvider;
import 'package:denial_flutter_sdk/system_services.dart'
    show clipboardHistoryServiceProvider;
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellDragEndOutcome,
        ShellDragPayload,
        ShellDragPayloadKind,
        ShellDragPoint,
        shellCrossSurfaceDragBus;
import 'package:denial_services/desktop_files_service.dart'
    show shellDesktopFilesService;
import 'package:denial_services/outbound_drag.dart'
    show ShellOutboundDrag, ShellOutboundDragResult;
import 'package:denial_services/outbound_drag_helpers.dart'
    show shouldArmExternalDragHandoff;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart'
    show
        GestureBinding,
        PointerDownEvent,
        PointerEvent,
        PointerHoverEvent,
        PointerUpEvent;
import 'package:flutter/services.dart'
    show HardwareKeyboard, KeyDownEvent, KeyEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart' show Offset, Rect;
import 'package:flutter_riverpod/flutter_riverpod.dart';

bool _isDndCursorShape(String shape) =>
    shape.startsWith('dnd-') ||
    shape == 'copy' ||
    shape == 'move' ||
    shape == 'alias' ||
    shape == 'link' ||
    shape == 'grabbing' ||
    shape == 'no-drop' ||
    shape == 'not-allowed' ||
    shape == 'all-scroll';

bool _isNoDropCursorShape(String? shape) =>
    shape == 'no-drop' || shape == 'not-allowed' || shape == 'dnd-none';

bool _isIdleCursorShape(String shape) =>
    shape == 'default' ||
    shape == 'left_ptr' ||
    shape == 'arrow' ||
    shape == 'text' ||
    shape == 'ibeam' ||
    shape == 'xterm' ||
    shape == 'pointer' ||
    shape == 'hand' ||
    shape == 'hand1' ||
    shape == 'hand2';

/// Bridges single-gesture shell drags (`file`, `dockFile`, `text`) seamlessly
/// into Denial's compositor-owned Wayland / XWayland drag session the moment
/// the user enters a visible external application window, while keeping the
/// Flutter drag ghost alive at 120Hz via `cursorPositions` until drop/cancel.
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
  Timer? _mirrorWatchdog;
  Timer? _cursorIdleEndTimer;
  ShellDragPoint? _lastPt;
  DateTime? _lastPtTime;
  bool _handoffInFlight = false;
  bool _mirrorActive = false;
  DateTime? _mirrorStartedAt;
  ShellDragPayload? _mirrorPayload;
  ShellOutboundDragResult? _mirrorClipboardResult;
  bool _sawShellDrop = false;
  bool _sawDndCursor = false;
  String? _lastCursorShape;

  ValueListenable<Object?>? _shellDropListenable;
  ProviderSubscription<int>? _windowLayoutSub;
  StreamSubscription<Offset>? _cursorPosSub;
  StreamSubscription<String>? _cursorShapeSub;
  StreamSubscription<Object?>? _shellActionSub;
  bool _pointerRouteBound = false;
  bool _keyHandlerBound = false;

  void start() {
    shellCrossSurfaceDragBus.addListener(_onBusChanged);
  }

  void dispose() {
    shellCrossSurfaceDragBus.removeListener(_onBusChanged);
    _teardownMirror();
    _resetDwell();
  }

  void _resetDwell() {
    _dwellTimer?.cancel();
    _dwellTimer = null;
    _lastPt = null;
    _lastPtTime = null;
    _closeWindowLayoutWatch();
  }

  void _ensureWindowLayoutWatch() {
    if (_windowLayoutSub != null || !isMounted()) return;
    _windowLayoutSub = ref.listenManual<int>(
      shellControllerProvider.select((s) {
        return Object.hashAll(
          s.openAppWindows
              .where((w) => w.isUserApp && !w.minimized && w.monitorId == monitorId)
              .map((w) => Object.hash(w.objectId, w.workspaceId, w.geometry)),
        );
      }),
      (_, _) => _onWindowLayoutChanged(),
    );
  }

  void _closeWindowLayoutWatch() {
    _windowLayoutSub?.close();
    _windowLayoutSub = null;
  }

  void _onWindowLayoutChanged() {
    if (!isMounted() ||
        _mirrorActive ||
        _handoffInFlight ||
        shellCrossSurfaceDragBus.isNativeHandoffActive) {
      return;
    }
    final pt = shellCrossSurfaceDragBus.pointer;
    if (pt == null) return;
    final offset = Offset(pt.dx, pt.dy);
    if (!_isOverExternalAppWindow(offset)) return;
    if (shellCrossSurfaceDragBus.hover != null) {
      // Re-run drop target hit testing so any desktop folder underneath the
      // newly opened file manager window yields cleanly before handoff.
      shellCrossSurfaceDragBus.updatePointer(pt);
    }
    _onBusChanged();
  }

  bool _isOutboundEligible(ShellDragPayload payload) {
    if (payload.clipboardEntryId != null) return true;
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
      if (g == null || g.width <= 24 || g.height <= 24) continue;
      if (g.deflate(4).contains(pt)) return true;
    }
    return false;
  }

  void _onBusChanged() {
    if (!isMounted()) return;
    if (_mirrorActive) {
      if (shellCrossSurfaceDragBus.activePayload != _mirrorPayload) {
        _teardownMirror();
      }
      return;
    }
    // Multi-monitor guard: if another output's handoff controller is already
    // launching or mirroring the native Wayland drag, never start a second one.
    if (_handoffInFlight || shellCrossSurfaceDragBus.isNativeHandoffActive) {
      _resetDwell();
      return;
    }
    final payload = shellCrossSurfaceDragBus.activePayload;
    final pt = shellCrossSurfaceDragBus.pointer;
    final origin = shellCrossSurfaceDragBus.origin;
    if (payload == null ||
        pt == null ||
        origin == null ||
        !_isOutboundEligible(payload)) {
      _resetDwell();
      return;
    }

    final bounds = outputBoundsOf();
    final offset = Offset(pt.dx, pt.dy);
    if (!bounds.contains(offset)) {
      _dwellTimer?.cancel();
      _dwellTimer = null;
      _closeWindowLayoutWatch();
      return;
    }
    _ensureWindowLayoutWatch();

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
    _dwellTimer = Timer(const Duration(milliseconds: 35), () {
      _dwellTimer = null;
      unawaited(_commitHandoff());
    });
  }

  Future<void> _commitHandoff() async {
    if (!isMounted() || _handoffInFlight || _mirrorActive) return;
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
    shellCrossSurfaceDragBus.setNativeHandoffPending(true);
    try {
      final service = ref.read(clipboardHistoryServiceProvider);
      final clipId = payload.clipboardEntryId;
      final result = clipId != null
          ? ShellOutboundDragResult(
              ok: await ShellOutboundDrag.startForClipboardId(service, clipId),
            )
          : (payload.filePaths.isNotEmpty
                ? await ShellOutboundDrag.startForFilesDetailed(
                    service,
                    payload.filePaths,
                  )
                : (payload.textPayload != null
                      ? await ShellOutboundDrag.startForTextDetailed(
                          service,
                          payload.textPayload!,
                        )
                      : ShellOutboundDragResult.failed));
      if (result.ok &&
          isMounted() &&
          shellCrossSurfaceDragBus.activePayload == payload) {
        _enterNativeMirror(payload, result);
      } else {
        if (result.createdTemporaryEntry) {
          unawaited(
            ShellOutboundDrag.cleanupTemporaryEntry(
              service,
              stagedEntryId: result.stagedEntryId,
              previousActiveId: result.previousActiveId,
            ),
          );
        }
        if (isMounted() &&
            shellCrossSurfaceDragBus.activePayload == payload) {
          shellCrossSurfaceDragBus.setNativeHandoffPending(false);
        }
      }
    } finally {
      _handoffInFlight = false;
    }
  }

  void _enterNativeMirror(
    ShellDragPayload payload,
    ShellOutboundDragResult clipboardResult,
  ) {
    _teardownMirror();
    _resetDwell();
    _mirrorActive = true;
    _mirrorStartedAt = DateTime.now();
    _mirrorPayload = payload;
    _mirrorClipboardResult = clipboardResult;
    _sawShellDrop = false;
    _sawDndCursor = false;
    _lastCursorShape = null;

    shellCrossSurfaceDragBus.setNativeMirrorActive(
      true,
      overExternalWindow: true,
    );

    final bridge = ref.read(denialBridgeProvider);
    _shellDropListenable = bridge.shellDrops.drag;
    if (_shellDropListenable!.value != null) {
      _sawShellDrop = true;
    }
    _shellDropListenable!.addListener(_onShellDropChanged);

    _cursorPosSub = bridge.cursorPositions.listen(_onMirrorCursorPos);
    _cursorShapeSub = bridge.cursorShapes.listen(_onMirrorCursorShape);
    _shellActionSub = bridge.shellActions
        .where((ev) => ev.action.name == 'clientPointerPressed')
        .listen((_) => _finishNativeMirror(rejected: true));

    GestureBinding.instance.pointerRouter.addGlobalRoute(_onGlobalPointerEvent);
    _pointerRouteBound = true;
    HardwareKeyboard.instance.addHandler(_onMirrorKeyEvent);
    _keyHandlerBound = true;
    _bumpMirrorWatchdog();
  }

  void _bumpMirrorWatchdog() {
    _mirrorWatchdog?.cancel();
    _mirrorWatchdog = Timer(const Duration(seconds: 15), () {
      _finishNativeMirror(rejected: true);
    });
  }

  void _onShellDropChanged() {
    if (!_mirrorActive) return;
    final active = _shellDropListenable?.value != null;
    if (active) {
      _sawShellDrop = true;
      return;
    }
    if (_sawShellDrop) {
      _finishNativeMirror();
    }
  }

  void _onMirrorCursorPos(Offset pos) {
    if (!_mirrorActive || !isMounted()) return;
    _bumpMirrorWatchdog();
    final overExternal = _isOverAnyExternalAppWindow(pos);
    shellCrossSurfaceDragBus.setNativeOverExternalWindow(overExternal);
    if (!overExternal) {
      // Clear stale external DnD cursor shapes immediately when leaving an app
      // window so returning onto the desktop or Dock never shows old +/> badges
      // or trips the idle-cursor fallback timer mid-drag.
      _lastCursorShape = null;
      _cursorIdleEndTimer?.cancel();
      _cursorIdleEndTimer = null;
      shellCrossSurfaceDragBus.setNativeCursorShape(null);
    }
    shellCrossSurfaceDragBus.updatePointer(ShellDragPoint(pos.dx, pos.dy));
  }

  bool _isOverAnyExternalAppWindow(Offset pt) {
    final shell = ref.read(shellControllerProvider);
    for (final w in shell.openAppWindows) {
      if (!w.isUserApp || w.minimized) continue;
      final g = w.geometry;
      if (g == null || g.width <= 24 || g.height <= 24) continue;
      if (g.contains(pt)) return true;
    }
    return false;
  }

  void _onMirrorCursorShape(String raw) {
    if (!_mirrorActive || !isMounted()) return;
    final shape = raw.trim().toLowerCase();
    if (shape.isEmpty) return;
    if (!shellCrossSurfaceDragBus.isNativeOverExternalWindow) {
      // Cursor shapes over shell/desktop surfaces while dragging back out of an
      // external client are regular pointer shapes, not external DnD feedback.
      _lastCursorShape = null;
      _cursorIdleEndTimer?.cancel();
      _cursorIdleEndTimer = null;
      shellCrossSurfaceDragBus.setNativeCursorShape(null);
      return;
    }
    _lastCursorShape = shape;
    shellCrossSurfaceDragBus.setNativeCursorShape(shape);
    if (_isDndCursorShape(shape)) {
      _sawDndCursor = true;
      _cursorIdleEndTimer?.cancel();
      _cursorIdleEndTimer = null;
      return;
    }
    // When `bridge.shellDrops.drag` is active (`_sawShellDrop`), it is the
    // authoritative compositor signal; also never prematurely kill the mirror
    // while hovering a shell target (Dock/desktop) on return.
    if (!_sawShellDrop &&
        _sawDndCursor &&
        _isIdleCursorShape(shape) &&
        shellCrossSurfaceDragBus.hover == null) {
      _cursorIdleEndTimer?.cancel();
      _cursorIdleEndTimer = Timer(const Duration(milliseconds: 70), () {
        _cursorIdleEndTimer = null;
        if (_mirrorActive &&
            !_sawShellDrop &&
            shellCrossSurfaceDragBus.isNativeOverExternalWindow &&
            shellCrossSurfaceDragBus.hover == null) {
          _finishNativeMirror();
        }
      });
    }
  }

  void _onGlobalPointerEvent(PointerEvent event) {
    if (!_mirrorActive) return;
    if (event is PointerUpEvent || event is PointerDownEvent) {
      _finishNativeMirror();
      return;
    }
    if (event is PointerHoverEvent && event.buttons == 0) {
      final started = _mirrorStartedAt;
      if (started != null &&
          DateTime.now().difference(started).inMilliseconds >= 120) {
        _finishNativeMirror();
      }
    }
  }

  bool _onMirrorKeyEvent(KeyEvent event) {
    if (!_mirrorActive) return false;
    final kb = HardwareKeyboard.instance;
    shellCrossSurfaceDragBus.setCopyModifierActive(
      kb.isAltPressed || kb.isControlPressed,
    );
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      _finishNativeMirror(rejected: true);
    }
    return false;
  }

  void _finishNativeMirror({bool? rejected}) {
    if (!_mirrorActive) return;
    final payload = _mirrorPayload;
    final clipResult = _mirrorClipboardResult;
    final overExternal = shellCrossSurfaceDragBus.isNativeOverExternalWindow;
    final shellHover = shellCrossSurfaceDragBus.hover;
    // If the user dragged back out of an external app window onto a valid shell
    // target (e.g. Dock, Trash, or back onto the Desktop canvas to reposition
    // the icon), commit that shell target instead of snapping back.
    final commitShellTarget = rejected != true && shellHover != null;
    final isRejected =
        !commitShellTarget &&
        (rejected ?? (_isNoDropCursorShape(_lastCursorShape) || !overExternal));
    _teardownMirror();
    if (clipResult != null && clipResult.createdTemporaryEntry) {
      final service = ref.read(clipboardHistoryServiceProvider);
      Timer(
        const Duration(milliseconds: 850),
        () => unawaited(
          ShellOutboundDrag.cleanupTemporaryEntry(
            service,
            stagedEntryId: clipResult.stagedEntryId,
            previousActiveId: clipResult.previousActiveId,
          ),
        ),
      );
    }
    if (payload != null &&
        shellCrossSurfaceDragBus.activePayload == payload) {
      if (commitShellTarget) {
        shellCrossSurfaceDragBus.endDrag(
          commit: true,
          outcomeOverride: ShellDragEndOutcome.dropped,
        );
      } else {
        shellCrossSurfaceDragBus.endDrag(
          commit: false,
          outcomeOverride: isRejected
              ? ShellDragEndOutcome.snapBack
              : ShellDragEndOutcome.absorb,
        );
        if (!isRejected && payload.sourceSurfaceId == 'desktop.icons') {
          Timer(
            const Duration(milliseconds: 220),
            () => unawaited(shellDesktopFilesService.refresh()),
          );
        }
      }
    }
  }

  void _teardownMirror() {
    _mirrorActive = false;
    _mirrorStartedAt = null;
    _mirrorPayload = null;
    _mirrorClipboardResult = null;
    _sawShellDrop = false;
    _sawDndCursor = false;
    _lastCursorShape = null;
    _mirrorWatchdog?.cancel();
    _mirrorWatchdog = null;
    _cursorIdleEndTimer?.cancel();
    _cursorIdleEndTimer = null;
    _shellDropListenable?.removeListener(_onShellDropChanged);
    _shellDropListenable = null;
    _cursorPosSub?.cancel();
    _cursorPosSub = null;
    _cursorShapeSub?.cancel();
    _cursorShapeSub = null;
    _shellActionSub?.cancel();
    _shellActionSub = null;
    if (_pointerRouteBound) {
      GestureBinding.instance.pointerRouter.removeGlobalRoute(
        _onGlobalPointerEvent,
      );
      _pointerRouteBound = false;
    }
    if (_keyHandlerBound) {
      HardwareKeyboard.instance.removeHandler(_onMirrorKeyEvent);
      _keyHandlerBound = false;
    }
  }
}
