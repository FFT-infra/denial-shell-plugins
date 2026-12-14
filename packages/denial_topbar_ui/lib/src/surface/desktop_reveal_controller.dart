import 'package:denial_design/kit_layer.dart'
    show closeKitPanel, kitOpenPanel;
import 'package:denial_design/kit_stage_manager_prefs.dart'
    show
        kitStageManagerBuiltinActive,
        kitStageManagerEnabled,
        kitStageManagerSource,
        kitStageManagerWallpaperRevealLink;
import 'package:denial_design/kit_store.dart';
import 'package:denial_flutter_sdk/input.dart' show ShellInputRegion;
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
class DesktopRevealBackdrop extends ConsumerStatefulWidget {
  const DesktopRevealBackdrop({
    required this.monitorId,
    required this.services,
    super.key,
  });

  final int monitorId;
  final ShellServices services;

  @override
  ConsumerState<DesktopRevealBackdrop> createState() =>
      _DesktopRevealBackdropState();
}

class _DesktopRevealBackdropState extends ConsumerState<DesktopRevealBackdrop> {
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

  void _trigger() {
    toggleDesktopReveal(
      ref: ref,
      services: widget.services,
      monitorId: widget.monitorId,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (kitStageManagerBuiltinActive) {
      // When built-in Stage Manager is active, its dedicated wallpaper-link
      // toggle explicitly governs whether clicking empty wallpaper parks the
      // active stage into the sidebar.
      if (!kitStageManagerWallpaperRevealLink.value) {
        return const SizedBox.shrink();
      }
      return ShellInputRegion(
        debugLabel: 'denial_shell.desktop.reveal_backdrop.${widget.monitorId}',
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: _trigger,
          child: const SizedBox.expand(),
        ),
      );
    }
    final mode = kitClickWallpaperRevealDesktop.value;
    if (mode == DesktopRevealMode.off) {
      return const SizedBox.shrink();
    }
    return ShellInputRegion(
      debugLabel: 'denial_shell.desktop.reveal_backdrop.${widget.monitorId}',
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: mode == DesktopRevealMode.singleClick ? _trigger : null,
        onDoubleTap: mode == DesktopRevealMode.doubleClick ? _trigger : null,
        child: const SizedBox.expand(),
      ),
    );
  }
}
