import 'package:denial_design/kit_layer.dart'
    show closeKitPanel, kitOpenPanel;
import 'package:denial_design/kit_stage_manager_prefs.dart'
    show
        kitStageManagerBuiltinActive,
        kitStageManagerEnabled,
        kitStageManagerSource,
        kitStageManagerWallpaperRevealLink;
import 'package:denial_design/kit_store.dart';
import 'package:denial_flutter_sdk/services.dart' show ShellServices;
import 'package:denial_flutter_sdk/state.dart' show shellControllerProvider;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'desktop_reveal_logic.dart';

export 'desktop_reveal_logic.dart';

const String _clickWallpaperRevealStoreKey = 'clickWallpaperRevealDesktop';

/// Persisted preference for macOS-style "Click wallpaper to reveal desktop".
///
/// Values: `'single'` (default), `'double'`, or `'off'`.
final ValueNotifier<String> kitClickWallpaperRevealDesktop =
    ValueNotifier<String>(
      DesktopRevealMode.normalize(
        kitStore.read()[_clickWallpaperRevealStoreKey],
      ),
    );

void setKitClickWallpaperRevealDesktop(String mode) {
  final normalized = DesktopRevealMode.normalize(mode);
  if (kitClickWallpaperRevealDesktop.value == normalized) return;
  kitClickWallpaperRevealDesktop.value = normalized;
  kitStore.put(_clickWallpaperRevealStoreKey, normalized);
}

final DesktopRevealTracker _sharedRevealTracker = DesktopRevealTracker();

/// Toggles "Reveal Desktop" on [monitorId]: hides all visible app windows on
/// that monitor (scoped to the active workspace), or restores the previously
/// hidden set when already revealed.
void toggleDesktopReveal({
  required WidgetRef ref,
  required ShellServices services,
  required int monitorId,
}) {
  if (kitOpenPanel.value != null) {
    closeKitPanel();
    return;
  }
  final activeWorkspace = ref.read(services.workspace(monitorId)).active;
  final windows = ref.read(shellControllerProvider).openAppWindows;
  final plan = _sharedRevealTracker.toggle(
    monitorId: monitorId,
    windows: <DesktopRevealWindow>[
      for (final w in windows)
        if (w.workspaceId == activeWorkspace ||
            (w.minimized && w.workspaceId <= 0))
          DesktopRevealWindow(
            windowId: w.windowId,
            objectId: w.objectId,
            monitorId: w.monitorId,
            minimized: w.minimized,
            isUserApp: w.isUserApp,
          ),
    ],
  );
  switch (plan.kind) {
    case DesktopRevealActionKind.hide:
      for (final windowId in plan.windowIds) {
        services.minimizeWindow(windowId);
      }
    case DesktopRevealActionKind.restore:
      for (final objectId in plan.objectIds) {
        services.activateWindow(objectId);
      }
    case DesktopRevealActionKind.none:
      break;
  }
}

/// Transparent desktop-layer backdrop that intercepts clicks on empty wallpaper
/// (behind all app windows and desktop widgets) to toggle Reveal Desktop.
///
/// Deliberately omits `ShellInputRegion` (which would otherwise register a
/// full-screen `childBounds` pointer capture rect above client and local
/// Flutter windows such as `org.denialwm.Settings`), and additionally verifies
/// the tap position does not fall inside any visible window's geometry.
class DesktopRevealBackdrop extends ConsumerStatefulWidget {
  const DesktopRevealBackdrop({
    required this.monitorId,
    required this.outputRect,
    required this.services,
    super.key,
  });

  final int monitorId;
  final Rect outputRect;
  final ShellServices services;

  @override
  ConsumerState<DesktopRevealBackdrop> createState() =>
      _DesktopRevealBackdropState();
}

class _DesktopRevealBackdropState extends ConsumerState<DesktopRevealBackdrop> {
  Offset? _lastDoubleTapLocal;

  @override
  void initState() {
    super.initState();
    kitClickWallpaperRevealDesktop.addListener(_onModeChanged);
    kitStageManagerEnabled.addListener(_onModeChanged);
    kitStageManagerSource.addListener(_onModeChanged);
    kitStageManagerWallpaperRevealLink.addListener(_onModeChanged);
  }

  @override
  void dispose() {
    kitClickWallpaperRevealDesktop.removeListener(_onModeChanged);
    kitStageManagerEnabled.removeListener(_onModeChanged);
    kitStageManagerSource.removeListener(_onModeChanged);
    kitStageManagerWallpaperRevealLink.removeListener(_onModeChanged);
    super.dispose();
  }

  void _onModeChanged() {
    if (mounted) setState(() {});
  }

  bool _hitsVisibleWindow(Offset localPosition) {
    final screenPos = widget.outputRect.topLeft + localPosition;
    final state = ref.read(shellControllerProvider);
    final activeWorkspace = ref
        .read(widget.services.workspace(widget.monitorId))
        .active;
    for (final w in state.windows) {
      if (w.monitorId != widget.monitorId || w.minimized) continue;
      if (w.workspaceId > 0 && w.workspaceId != activeWorkspace) continue;
      final g = w.geometry;
      if (g != null && g.width > 1 && g.height > 1 && g.inflate(4).contains(screenPos)) {
        return true;
      }
    }
    return false;
  }

  void _triggerAt(Offset? localPosition) {
    if (localPosition != null && _hitsVisibleWindow(localPosition)) return;
    toggleDesktopReveal(
      ref: ref,
      services: widget.services,
      monitorId: widget.monitorId,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool useSingle;
    final bool useDouble;
    if (kitStageManagerBuiltinActive) {
      if (!kitStageManagerWallpaperRevealLink.value) {
        return const SizedBox.shrink();
      }
      useSingle = true;
      useDouble = false;
    } else {
      final mode = kitClickWallpaperRevealDesktop.value;
      if (mode == DesktopRevealMode.off) {
        return const SizedBox.shrink();
      }
      useSingle = mode == DesktopRevealMode.singleClick;
      useDouble = mode == DesktopRevealMode.doubleClick;
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: useSingle ? (d) => _triggerAt(d.localPosition) : null,
      onDoubleTapDown: useDouble
          ? (d) => _lastDoubleTapLocal = d.localPosition
          : null,
      onDoubleTap: useDouble ? () => _triggerAt(_lastDoubleTapLocal) : null,
      child: const SizedBox.expand(),
    );
  }
}
