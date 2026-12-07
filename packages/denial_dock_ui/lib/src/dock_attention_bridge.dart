import 'package:denial_services/launcher_entry.dart';

import 'dock_settings.dart' show DockAttentionStyle, appIdentity;

/// Presentation strategy chosen for an application requesting urgent attention.
enum DockAttentionPresentation {
  /// No urgent attention cue is active.
  none,

  /// Floating Dock elastic single-hop bounce (respects Reduce Motion via
  /// opacity pulse inside [DockMotion]).
  bounce,

  /// Floating Dock pulsing accent halo glow.
  glow,

  /// Floating Dock compact corner badge dot.
  badge,

  /// Windows 11 / bar-shape Taskbar warm amber pill and soft amber tile glow
  /// until focused.
  taskbarAmber,
}

/// Pure-Dart bridge merging Denial 0.6.14's native `ApplicationWindow.wantsAttention`
/// with Unity DBus [LauncherEntry.urgent] signals across Dock, Taskbar, and
/// workspace indicators.
abstract final class DockAttentionBridge {
  /// Windows 11 Fluent attention amber bottom indicator pill color (`#FF8C00`).
  static const int taskbarAmberPillArgb = 0xFFFF8C00;

  /// Windows 11 Fluent attention amber tile wash / dot highlight (`#F59E0B`).
  static const int taskbarAmberGlowArgb = 0xFFF59E0B;

  /// Collects normalized application identities for every unfocused window
  /// currently demanding attention.
  static Set<String> collectAttentionAppIds(
    Iterable<({String appId, bool wantsAttention, bool active})> windows,
  ) {
    final out = <String>{};
    for (final w in windows) {
      if (!w.wantsAttention || w.active) continue;
      final id = appIdentity(w.appId);
      if (id.isNotEmpty) out.add(id);
    }
    return out;
  }

  /// Returns true when the Dock / Taskbar entry demands attention from either
  /// Denial's native `ApplicationWindow.wantsAttention` or a Unity DBus
  /// [LauncherEntry.urgent] signal.
  ///
  /// When [respectWindowFocus] is true (default), an already-active window
  /// suppresses native `wantsAttention` for itself so focusing clears urgency
  /// immediately.
  static bool appWantsAttention({
    required String appId,
    String? launchId,
    required Iterable<({bool wantsAttention, bool active})> entryWindows,
    LauncherEntry? launcherEntry,
    Set<String> globalAttentionAppIds = const <String>{},
    bool respectWindowFocus = true,
  }) {
    if (launcherEntry?.urgent ?? false) return true;
    for (final w in entryWindows) {
      if (w.wantsAttention && (!respectWindowFocus || !w.active)) {
        return true;
      }
    }
    if (globalAttentionAppIds.isNotEmpty) {
      final id = appIdentity(appId);
      if (id.isNotEmpty && globalAttentionAppIds.contains(id)) return true;
      if (launchId != null) {
        final lid = appIdentity(launchId);
        if (lid.isNotEmpty && globalAttentionAppIds.contains(lid)) return true;
      }
    }
    return false;
  }

  /// Collects workspace IDs on [monitorId] that hold at least one unfocused
  /// window with `wantsAttention == true`, sorted ascending.
  static List<int> collectUrgentWorkspaces(
    Iterable<({int monitorId, int workspaceId, bool wantsAttention, bool active})>
    windows, {
    required int monitorId,
  }) {
    final ids = <int>{};
    for (final w in windows) {
      if (w.monitorId != monitorId) continue;
      if (w.wantsAttention && !w.active) {
        ids.add(w.workspaceId);
      }
    }
    final sorted = ids.toList()..sort();
    return sorted;
  }

  /// Chooses the visual attention presentation for a Dock / Taskbar item.
  ///
  /// Bar-shape taskbars (`DockShape.bar`, such as Windows 11) always use the
  /// iconic warm amber pill and soft amber tile wash until focused, whereas
  /// floating Docks honor [preferredStyle] (defaulting to elastic bounce).
  static DockAttentionPresentation resolvePresentation({
    required bool attention,
    required bool isTaskbarBar,
    required DockAttentionStyle preferredStyle,
  }) {
    if (!attention || preferredStyle == DockAttentionStyle.none) {
      return DockAttentionPresentation.none;
    }
    if (isTaskbarBar) return DockAttentionPresentation.taskbarAmber;
    return switch (preferredStyle) {
      DockAttentionStyle.bounce => DockAttentionPresentation.bounce,
      DockAttentionStyle.glow => DockAttentionPresentation.glow,
      DockAttentionStyle.badge => DockAttentionPresentation.badge,
      DockAttentionStyle.none => DockAttentionPresentation.none,
    };
  }
}
