import 'dart:async';
import 'dart:ui' show Rect;

import 'package:denial_flutter_sdk/platform.dart'
    show DenialBridge, DenialShellAction, DenialShellActionEvent;
import 'package:denial_flutter_sdk/state.dart'
    show denialBridgeProvider, screenshotSelectionProvider;
import 'package:denial_services/screen_tools.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Bridges compositor-native screenshot region events from
/// `denialBridgeProvider.shellActions` into `screenshotSelectionProvider` and
/// [ScreenTools.watchCompositorScreenshot].
///
/// Coordinates cleanly with Denial's built-in `denial_desktop` plugin when both
/// are enabled: on `screenshotPrepare`, it yields one microtask so an existing
/// built-in handler claims ownership first; only when unclaimed does this
/// plugin claim the request and render [ScreenshotSelectionOverlayHost].
class DenialScreenshotBridge {
  DenialScreenshotBridge(this._ref);

  final WidgetRef _ref;
  StreamSubscription<DenialShellActionEvent>? _sub;
  final Set<int> _ownedRequests = <int>{};
  bool _disposed = false;

  bool ownsRequest(int requestId) => _ownedRequests.contains(requestId);

  void start() {
    if (_sub != null || _disposed) return;
    final bridge = _ref.read(denialBridgeProvider);
    _sub = bridge.shellActions.listen(_onAction);
  }

  void dispose() {
    _disposed = true;
    _sub?.cancel();
    _sub = null;
    _ownedRequests.clear();
  }

  void _onAction(DenialShellActionEvent event) {
    if (_disposed) return;
    switch (event.action) {
      case DenialShellAction.screenshotPrepare:
        final id = event.requestId;
        if (id <= 0) return;
        // Yield one microtask so built-in `denial_desktop` (if loaded) claims
        // the session first; we only take ownership if still unclaimed.
        scheduleMicrotask(() {
          if (_disposed) return;
          final current = _ref.read(screenshotSelectionProvider);
          if (current != null) return;
          final ctrl = _ref.read(screenshotSelectionProvider.notifier);
          if (!ctrl.prepare(id)) return;
          _ownedRequests.add(id);
          final bridge = _ref.read(denialBridgeProvider);
          if (!bridge.screenshotPrepared(id)) {
            _ownedRequests.remove(id);
            ctrl.done(id);
          }
        });
      case DenialShellAction.screenshotTextureReady:
        final id = event.requestId;
        final texId = event.textureId;
        if (id <= 0 || texId == null || !_ownedRequests.contains(id)) return;
        _ref.read(screenshotSelectionProvider.notifier).textureReady(id, texId);
      case DenialShellAction.screenshotDone:
        final id = event.requestId;
        if (id <= 0) return;
        if (_ownedRequests.remove(id)) {
          _ref.read(screenshotSelectionProvider.notifier).done(id);
        }
      case DenialShellAction.screenshotCaptured:
        ScreenTools.watchCompositorScreenshot();
      default:
        break;
    }
  }

  /// Finishes an owned region capture, arms [ScreenTools.watchCompositorScreenshot]
  /// so the 5-second floating preview card surfaces once written, and submits
  /// the logical rectangle to the compositor.
  void finishRegion(int requestId, Rect rect) {
    final bridge = _ref.read(denialBridgeProvider);
    final ctrl = _ref.read(screenshotSelectionProvider.notifier);
    ctrl.finishLocally(requestId);
    ScreenTools.watchCompositorScreenshot();
    if (!bridge.finishScreenshotRegion(requestId, rect)) {
      _ownedRequests.remove(requestId);
      bridge.cancelScreenshot(requestId);
      ctrl.done(requestId);
    }
  }

  void cancelRegion(int requestId) {
    _ownedRequests.remove(requestId);
    final ctrl = _ref.read(screenshotSelectionProvider.notifier);
    ctrl.finishLocally(requestId);
    final DenialBridge bridge = _ref.read(denialBridgeProvider);
    bridge.cancelScreenshot(requestId);
    ctrl.done(requestId);
  }
}
