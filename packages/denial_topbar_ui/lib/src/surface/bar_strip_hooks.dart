import 'package:denial_design/kit_layer.dart'
    show closeKitPanel, kitOpenPanel, kitSceneRect;
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_services/kit_requests.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../bar_status.dart';
import '../workspace_overview.dart';
import 'bar_runtime_bridge.dart';
import 'bar_strip_builders.dart';

/// Builds [BarRuntimeHooks] for the primary [BarStripSurface] so headless
/// [ShellRuntimeController] and IPC commands can trigger bar-anchored menus,
/// popovers, HUD anchors, and overview toggles cleanly.
BarRuntimeHooks createBarStripRuntimeHooks({
  required WidgetRef ref,
  required BuildContext Function() contextOf,
  required int monitorId,
  required String surfaceId,
  required ShellServices services,
  required GlobalKey volumeKey,
  required GlobalKey controlCenterKey,
  required GlobalKey workspacesKey,
  required GlobalKey systemKey,
  required GlobalKey clockKey,
  required GlobalKey wifiKey,
  required GlobalKey bluetoothKey,
  required GlobalKey batteryKey,
  required GlobalKey clipboardKey,
  required PanelEdge Function() barSideOf,
  required double Function() barBodyHeightOf,
  required String? Function() openPanelIdOf,
  required VoidCallback onOpenAbout,
  required void Function({int page, String? pageId}) onOpenSettings,
  required void Function(String slot, {GlobalKey? anchorKey}) onOpenSlot,
  required void Function(BarSettings settings) onOpenClock,
  required void Function([GlobalKey? anchor]) onOpenWifi,
  required void Function([GlobalKey? anchor]) onOpenBluetooth,
  required void Function([GlobalKey? anchor]) onOpenVolume,
  required void Function([GlobalKey? anchor]) onOpenBattery,
  required void Function([GlobalKey? anchor]) onOpenClipboard,
  required VoidCallback onOpenSystemMenu,
  required void Function(BarSettings settings) onOpenTraySearch,
  required BarStatusCluster Function({
    required BarSettings settings,
    required Color ink,
    required double crossExtent,
    required double spacing,
  })
  buildStatusCluster,
  required VoidCallback onToggleIsland,
}) => BarRuntimeHooks(
  volumeKey: volumeKey,
  controlCenterKey: controlCenterKey,
  onOpenAbout: onOpenAbout,
  onOpenSettings: onOpenSettings,
  onOpenControlCenter: () => onOpenSlot('primaryPanel', anchorKey: controlCenterKey),
  onOpenNotifications: () => onOpenClock(
    ref.read(barSettingsProvider).value ?? BarSettings.defaults,
  ),
  onOpenWifi: () => onOpenWifi(wifiKey),
  onOpenBluetooth: () => onOpenBluetooth(bluetoothKey),
  onOpenVolume: onOpenVolume,
  onOpenBattery: () => onOpenBattery(batteryKey),
  onOpenClipboard: () => onOpenClipboard(clipboardKey),
  onOpenSystemMenu: onOpenSystemMenu,
  onOpenTray: () => buildStatusCluster(
    settings: ref.read(barSettingsProvider).value ?? BarSettings.defaults,
    ink: const Color(0xffffffff),
    crossExtent: barBodyHeightOf(),
    spacing: 4,
  ).onTray,
  onOpenTraySearch: () => onOpenTraySearch(
    ref.read(barSettingsProvider).value ?? BarSettings.defaults,
  ),
  onToggleTrayAlwaysHidden: () {
    final settings =
        ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    if (!settings.trayEnableAlwaysHidden) {
      KitRequests.send(BarRequests.toggleTrayFold, monitorId: monitorId);
      return;
    }
    final fold = effectiveTrayFoldFor(settings);
    final trayState = shellSurfaceRuntime.trayState(surfaceId);
    if ((fold == BarTrayFold.floatingBar ||
            fold == BarTrayFold.popover ||
            fold == BarTrayFold.labeledDrawer) &&
        openPanelIdOf() != 'tray') {
      trayState.setPopupAlwaysHidden(true);
      trayState.toggleAlwaysHidden();
      BarRuntimeBridge.forMonitor(monitorId)?.onOpenTray()?.call();
      return;
    }
    trayState.toggleAlwaysHidden();
  },
  onToggleIsland: onToggleIsland,
  onOpenWorkspaceOverview: () {
    if (kitOpenPanel.value == OverviewTuning.panelId) {
      closeKitPanel();
    } else {
      final anchor = workspacesKey.currentContext != null
          ? workspacesKey
          : (systemKey.currentContext != null ? systemKey : clockKey);
      showWorkspaceOverview(
        ref: ref,
        context: contextOf(),
        anchor: anchor,
        services: services,
        monitorId: monitorId,
        side: barSideOf(),
        barHeight: barBodyHeightOf(),
      );
    }
  },
  onShowHud: (kind, pct, forceHover) => showBarStripHud(
    ref,
    kind: kind,
    pct: pct,
    forceHover: forceHover,
    side: barSideOf(),
    bodyHeight: barBodyHeightOf(),
    volumeRect: kitSceneRect(volumeKey),
    controlCenterRect: kitSceneRect(controlCenterKey),
  ),
  effectiveTrayFoldName: () => effectiveTrayFoldFor(
    ref.read(barSettingsProvider).value ?? BarSettings.defaults,
  ).key,
  isTrayPanelOpen: () => openPanelIdOf() == 'tray',
);
