import 'package:flutter/widgets.dart';

/// Live callback hooks registered by the active primary [BarStripSurface] for a
/// given [monitorId] so headless [ShellRuntimeController], `KitRequests`, and
/// IPC commands can open bar-anchored menus, popovers, and panels without
/// tightly coupling [ShellRuntimeController] to bar widget state.
class BarRuntimeHooks {
  BarRuntimeHooks({
    required this.onOpenAbout,
    required this.onOpenSettings,
    required this.onOpenControlCenter,
    required this.onOpenNotifications,
    required this.onOpenWifi,
    required this.onOpenBluetooth,
    required this.onOpenVolume,
    required this.onOpenBattery,
    required this.onOpenClipboard,
    required this.onOpenSystemMenu,
    required this.onOpenTray,
    required this.onOpenTraySearch,
    required this.onToggleTrayAlwaysHidden,
    required this.onToggleIsland,
    required this.onOpenWorkspaceOverview,
    required this.onShowHud,
    required this.effectiveTrayFoldName,
    required this.isTrayPanelOpen,
    this.volumeKey,
    this.controlCenterKey,
  });

  final GlobalKey? volumeKey;
  final GlobalKey? controlCenterKey;
  final VoidCallback onOpenAbout;
  final void Function({int? page, String? pageId}) onOpenSettings;
  final VoidCallback onOpenControlCenter;
  final VoidCallback onOpenNotifications;
  final VoidCallback onOpenWifi;
  final VoidCallback onOpenBluetooth;
  final VoidCallback onOpenVolume;
  final VoidCallback onOpenBattery;
  final VoidCallback onOpenClipboard;
  final VoidCallback onOpenSystemMenu;
  final VoidCallback? Function() onOpenTray;
  final VoidCallback onOpenTraySearch;
  final VoidCallback onToggleTrayAlwaysHidden;
  final VoidCallback onToggleIsland;
  final VoidCallback onOpenWorkspaceOverview;
  final void Function(String kind, int pct, bool forceHover) onShowHud;
  final String Function() effectiveTrayFoldName;
  final bool Function() isTrayPanelOpen;
}

/// Live tray hooks registered by an external [HostedBarPart] hosting
/// `status.tray` (for example inside the Windows 11 bottom taskbar when the
/// primary top bar is hidden).
class BarHostedTrayHooks {
  BarHostedTrayHooks({
    required this.onOpenTray,
    required this.effectiveTrayFoldName,
    required this.isTrayPanelOpen,
  });

  final VoidCallback? Function() onOpenTray;
  final String Function() effectiveTrayFoldName;
  final bool Function() isTrayPanelOpen;
}

/// Process-wide per-monitor registry associating active [BarStripSurface] UI
/// instances with their headless [ShellRuntimeController] host.
abstract final class BarRuntimeBridge {
  static final Map<int, BarRuntimeHooks> _byMonitor = <int, BarRuntimeHooks>{};
  static final Map<int, BarHostedTrayHooks> _hostedTrayByMonitor =
      <int, BarHostedTrayHooks>{};

  static BarRuntimeHooks? forMonitor(int monitorId) => _byMonitor[monitorId];

  static BarHostedTrayHooks? hostedTrayForMonitor(int monitorId) =>
      _hostedTrayByMonitor[monitorId];

  static void register(int monitorId, BarRuntimeHooks hooks) {
    _byMonitor[monitorId] = hooks;
  }

  static void unregister(int monitorId, BarRuntimeHooks hooks) {
    if (identical(_byMonitor[monitorId], hooks)) {
      _byMonitor.remove(monitorId);
    }
  }

  static void registerHostedTray(int monitorId, BarHostedTrayHooks hooks) {
    _hostedTrayByMonitor[monitorId] = hooks;
  }

  static void unregisterHostedTray(int monitorId, BarHostedTrayHooks hooks) {
    if (identical(_hostedTrayByMonitor[monitorId], hooks)) {
      _hostedTrayByMonitor.remove(monitorId);
    }
  }

  /// Resolves an anchor [Rect] from the registered global key when available.
  static Rect? sceneRectOf(GlobalKey? key) {
    if (key == null) return null;
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return null;
    final origin = box.localToGlobal(Offset.zero);
    return origin & box.size;
  }
}
