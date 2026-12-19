import 'dart:math' as math;

import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_settings.dart' show showKitSettings;
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/surfaces.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_module_engine/preset_popover_packs.dart';
import 'package:denial_services/kit_requests.dart';
import 'package:denial_services/kit_system_settings.dart';
import 'package:denial_services/tray_names.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_menus.dart' show closeApplication;
import '../bar_menu.dart' show showBarMenu;
import '../bar_panel.dart';
import '../bar_preferences.dart' show barSettingsProvider;
import '../bar_settings.dart';
import '../bar_status.dart';
import '../bar_tokens.dart';
import '../l10n.dart';
import '../panels/about_dialog.dart';
import '../panels/bar_settings_panel.dart';
import '../panels/dialogs.dart';
import '../panels/focus_subpage.dart';
import '../panels/popovers.dart';
import '../panels/tray_search_panel.dart';
import '../shell_atoms.dart';
import '../shell_popover_atoms.dart';
import '../system_menu.dart';
import '../system_menu_icon.dart';
import '../tray_motion_spec.dart';
import '../usb_eject_control.dart';
import 'bar_clock_format.dart';
import 'bar_part_widgets.dart';
import 'declarative_panel_host.dart';

/// Shared panel/popover/dialog/status launcher mixin for [BarStripSurface] and
/// standalone [HostedBarPart] widgets.
mixin BarPopoverLauncher<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  final GlobalKey barSystemKey = GlobalKey();
  final GlobalKey barWorkspacesKey = GlobalKey();
  final GlobalKey barAppKey = GlobalKey();
  final GlobalKey barWindowTitleKey = GlobalKey();
  final GlobalKey barClockKey = GlobalKey();
  final GlobalKey barCaffeineKey = GlobalKey();
  final GlobalKey barVitalsKey = GlobalKey();
  final GlobalKey barWifiKey = GlobalKey();
  final GlobalKey barVolumeKey = GlobalKey();
  final GlobalKey barDisplayKey = GlobalKey();
  final GlobalKey barFocusKey = GlobalKey();
  final GlobalKey barClipboardKey = GlobalKey();
  final GlobalKey barBluetoothKey = GlobalKey();
  final GlobalKey barBatteryKey = GlobalKey();
  final GlobalKey barUsbKey = GlobalKey();
  final GlobalKey barNotificationsKey = GlobalKey();
  final GlobalKey barControlCenterKey = GlobalKey();
  final GlobalKey barSettingsKey = GlobalKey();
  final GlobalKey barTrayKey = GlobalKey();

  ShellServices get barServices;
  ShellSurfaceEnvironment get barEnvironment;
  int get barMonitorId;
  PanelEdge get barSide;
  double get barBodyHeight;
  String get traySurfaceId => 'primary';

  bool get barHorizontal => barSide.isHorizontal;

  ActiveBarApp? activeBarApp({required bool watch}) =>
      resolveActiveBarApp(ref, barServices, barMonitorId, watch: watch);

  String? get barOpenPanelId {
    final raw = kitOpenPanelForMonitor(barMonitorId);
    if (raw == null) return null;
    final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
    if (manifest != null) {
      if (manifest.surfaceBySlot('primaryPanel')?.id == raw) {
        return 'controlcenter';
      }
      if (manifest.surfaceBySlot('notificationPanel')?.id == raw) {
        return 'clock';
      }
    }
    return raw;
  }

  KitBarMode get _effectiveBarMode =>
      shellSurfaceRuntime.effectiveBarMode(dockEnabled: kitDockEnabled.value);

  void openBarPanel(
    String id,
    GlobalKey anchor,
    Widget Function(BuildContext context, VoidCallback close) builder, {
    double width = BarTokens.panelMaxWidth,
    PanelEdge? side,
    bool glass = true,
    bool frameless = false,
    double? gap,
    BarPanelAnchor placement = BarPanelAnchor.dropdown,
    Color? fill,
    double? radius,
    double alignOffset = 0,
    bool? fadeOnly,
    Size? beadOverride,
    bool? cornerOriginOverride,
    Duration? openDuration,
    Duration? closeDuration,
    double settleDrop = 6,
  }) {
    final dockTaskbarFallback =
        _effectiveBarMode == KitBarMode.hidden && kitSceneRect(anchor) == null;
    final dockThickness =
        (shellSurfaceRuntime.dockRuntime().hostState?.thickness ?? 48.0)
            .clamp(32.0, 96.0);
    showBarPanel(
      ref: ref,
      panelId: id,
      anchor: anchor,
      width: width,
      side: side ?? (dockTaskbarFallback ? PanelEdge.bottom : barSide),
      glass: glass,
      frameless: frameless,
      gap: gap,
      placement: placement,
      fill: fill,
      radius: radius,
      barHeight: dockTaskbarFallback ? dockThickness : barBodyHeight,
      alignOffset: alignOffset,
      fadeOnly: fadeOnly,
      beadOverride: beadOverride,
      cornerOriginOverride: cornerOriginOverride,
      openDuration: openDuration,
      closeDuration: closeDuration,
      settleDrop: settleDrop,
      builder: builder,
    );
  }

  /// Opens the shell's settings window at one of the bar's pages.
  /// Defaults to the Menu Bar (`bar`) hub when no explicit page is given.
  void openBarSettings({int? page, String? pageId, String? tab}) =>
      showKitSettings(
        ref: ref,
        page:
            pageId ??
            (page == null
                ? 'bar'
                : barSettingsPageIds[page.clamp(
                    0,
                    barSettingsPageIds.length - 1,
                  )]),
        tab: tab,
      );

  void openSettingsPage([String? page]) {
    ref
        .read(denialBridgeProvider)
        .launchApplication(kitSystemSettingsCommand(page: page));
  }

  void openAboutDialog() {
    showKitDialog(
      ref: ref,
      width: AboutSystemDialog.width,
      builder: (context, close) => AboutSystemDialog(
        onMoreInfo: () => openSettingsPage(KitSystemSettingsPages.about),
        onClose: close,
      ),
    );
  }

  void openForceQuitDialog() {
    showKitDialog(
      ref: ref,
      width: ForceQuitDialog.width,
      builder: (context, close) =>
          ForceQuitDialog(services: barServices, onClose: close),
    );
  }

  void confirmPowerAction(SessionPowerAction action) {
    final (title, label) = switch (action) {
      SessionPowerAction.reboot => (
        'Are you sure you want to restart now?',
        'Restart',
      ),
      SessionPowerAction.logout => (
        'Are you sure you want to log out now?',
        'Log Out',
      ),
      _ => ('Are you sure you want to shut down now?', 'Shut Down'),
    };
    final power = ref.read(sessionPowerProvider.notifier);
    final barSettings =
        ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    showKitDialog(
      ref: ref,
      width: ConfirmDialog.width,
      builder: (context, close) => ConfirmDialog(
        mark: SystemMenuGlyph(
          iconId: barSettings.systemMenuIcon,
          ink: context.shellTheme.colors.textPrimary,
          colorful: barSettings.systemMenuIconColorful,
          customImagePath: barSettings.systemMenuIconPath,
          size: 52,
        ),
        title: context.tr(title),
        detail: context.tr('Open windows will be closed.'),
        action: context.tr(label),
        onClose: close,
        onConfirm: () async {
          await power.request(action);
          await power.confirm();
        },
      ),
    );
  }

  void openSystemMenu() {
    final active = activeBarApp(watch: false);
    final frontName = active == null
        ? null
        : resolveBarAppNameForId(
            ref.read(barServices.applications),
            active.appId,
          );
    showBarMenu(
      ref: ref,
      panelId: 'system',
      anchor: barSystemKey,
      vertical: !barHorizontal,
      fromRight: barSide == PanelEdge.right,
      flushWithoutLeading: true,
      watchEntries: (context, menuRef) => systemMenuEntries(
        context,
        menuRef,
        services: barServices,
        frontAppName: frontName,
        onAbout: openAboutDialog,
        onBarSettings: () => openBarSettings(pageId: 'desktop'),
        onForceQuit: openForceQuitDialog,
        onForceQuitFront: active == null
            ? null
            : () => closeApplication(ref, active.appId),
        onConfirm: confirmPowerAction,
        onCaffeine: () => showCaffeinePopover(
          ref: ref,
          anchor: barSystemKey,
          side: barSide,
          barHeight: barBodyHeight,
          placement: BarPanelAnchor.dropdown,
        ),
        onShortcuts: () => showShortcutsPopover(
          ref: ref,
          anchor: barSystemKey,
          side: barSide,
          barHeight: barBodyHeight,
          placement: BarPanelAnchor.dropdown,
        ),
      ),
    );
  }

  void openDeclarativeSlot(
    String slot, {
    GlobalKey? anchorKey,
    bool initialEditing = false,
  }) {
    registerCoreShellManifests();
    registerShellAtoms(barServices);
    final activeManifestId =
        shellManifestRegistry.activeOverrideId ?? kitPreset.value;
    final manifestSurface = shellManifestRegistry.resolveSurfaceForSlot(
      activeManifestId,
      slot,
      fallbackArchetype: kitStyle.value.archetype.name,
    );
    if (manifestSurface == null) return;
    if (!initialEditing &&
        kitOpenPanelForMonitor(barMonitorId) == manifestSurface.id) {
      closeKitPanel(manifestSurface.id, barMonitorId);
      return;
    }
    final dockTaskbarFallback =
        _effectiveBarMode == KitBarMode.hidden &&
        (anchorKey == null || kitSceneRect(anchorKey) == null);
    showDeclarativePanelSurface(
      ref: ref,
      surface: manifestSurface,
      services: barServices,
      output: barEnvironment.output,
      barSide: dockTaskbarFallback ? PanelEdge.bottom : barSide,
      barExtent: dockTaskbarFallback ? 56.0 : barBodyHeight,
      anchorKey: anchorKey,
      initialEditing: initialEditing,
    );
  }

  void openNotificationCenter(
    String id, {
    required bool merged,
    GlobalKey? anchorOverride,
  }) {
    shellSurfaceRuntime.setNotificationCenterMerged(merged);
    final anchorKey =
        anchorOverride ??
        (id == 'notifications' ? barNotificationsKey : barClockKey);
    openDeclarativeSlot('notificationPanel', anchorKey: anchorKey);
  }

  BarSettings workspaceSettingsFor(
    BarSettings settings,
    Map<String, Object?> options,
  ) => barWorkspaceSettingsFor(settings, options);

  ({String time, String date, bool showDate, bool needsSeconds}) clockPartsFor(
    BuildContext context, {
    required BarSettings settings,
    required DateTime now,
    Map<String, Object?> options = const <String, Object?>{},
  }) => barClockPartsFor(
    context,
    settings: settings,
    now: now,
    options: options,
  );

  String dateLabelFor(
    BuildContext context,
    BarSettings settings,
    DateTime now, {
    bool? showWeekday,
  }) => barDateLabelFor(context, settings, now, showWeekday: showWeekday);

  void openClockPanel(BarSettings settings) => openNotificationCenter(
    'clock',
    merged: settings.mergedNotificationCenter,
  );

  BarSettings statusSettingsFor(
    BarSettings settings,
    Map<String, Object?> options,
  ) => barStatusSettingsFor(settings, options);

  GlobalKey _trayAnchorFor(GlobalKey key, {GlobalKey? morphFallback}) {
    if (kitSceneRect(key) != null) return key;
    if (morphFallback != null && kitSceneRect(morphFallback) != null) {
      return morphFallback;
    }
    if (kitSceneRect(barTrayKey) != null) return barTrayKey;
    return barControlCenterKey;
  }

  void openWifiPopover([GlobalKey? anchor]) {
    final pack = PresetPopoverPacks.resolve(
      KitPopoverKind.wifi,
      kitStyle.value.archetype,
    );
    openBarPanel(
      'wifi',
      anchor ?? _trayAnchorFor(barWifiKey),
      (_, _) => const DeclarativeDetailPopover(kind: KitPopoverKind.wifi),
      width: pack.width,
      placement: BarPanelAnchor.statusFlip,
    );
  }

  void openBluetoothPopover([GlobalKey? anchor]) {
    final pack = PresetPopoverPacks.resolve(
      KitPopoverKind.bluetooth,
      kitStyle.value.archetype,
    );
    openBarPanel(
      'bluetooth',
      anchor ?? _trayAnchorFor(barBluetoothKey),
      (_, _) => const DeclarativeDetailPopover(kind: KitPopoverKind.bluetooth),
      width: pack.width,
      placement: BarPanelAnchor.statusFlip,
    );
  }

  void openVolumePopover([GlobalKey? anchor]) {
    final pack = PresetPopoverPacks.resolve(
      KitPopoverKind.audio,
      kitStyle.value.archetype,
    );
    openBarPanel(
      'volume',
      anchor ??
          _trayAnchorFor(barVolumeKey, morphFallback: barControlCenterKey),
      (_, _) => const DeclarativeDetailPopover(kind: KitPopoverKind.audio),
      width: pack.width,
      placement: BarPanelAnchor.statusFlip,
    );
  }

  void openBatteryPopover([GlobalKey? anchor]) {
    final pack = PresetPopoverPacks.resolve(
      KitPopoverKind.battery,
      kitStyle.value.archetype,
    );
    openBarPanel(
      'battery',
      anchor ?? _trayAnchorFor(barBatteryKey),
      (_, _) => const DeclarativeDetailPopover(kind: KitPopoverKind.battery),
      width: pack.width,
      placement: BarPanelAnchor.statusFlip,
    );
  }

  void openDisplayPopover([GlobalKey? anchor]) {
    final pack = PresetPopoverPacks.resolve(
      KitPopoverKind.display,
      kitStyle.value.archetype,
    );
    openBarPanel(
      'display',
      anchor ?? _trayAnchorFor(barDisplayKey),
      (_, _) => DeclarativeDetailPopover(
        kind: KitPopoverKind.display,
        output: barEnvironment.output,
      ),
      width: pack.width,
      placement: BarPanelAnchor.statusFlip,
    );
  }

  void openFocusPopover([GlobalKey? anchor]) {
    openBarPanel(
      'focus',
      anchor ?? _trayAnchorFor(barFocusKey),
      (_, _) => const FocusDetailPage(),
      width: 284,
      placement: BarPanelAnchor.statusFlip,
    );
  }

  void openTraySearchPanel(BarSettings settings) {
    final motion = traySearchMotion(reduced: KitMotion.reduced(context));
    openBarPanel(
      'tray-search',
      barTrayKey,
      (_, close) => TraySearchPanel(
        services: barServices,
        settings: settings,
        onClose: close,
        onActivateStatus: (k) => activateCollapsedStatus(k, settings),
        onOpenSettings: () => openBarSettings(pageId: 'bar'),
      ),
      width: 340,
      placement: BarPanelAnchor.sceneCenter,
      fadeOnly: motion.fadeOnly,
      beadOverride: motion.beadX != null && motion.beadY != null
          ? Size(motion.beadX!, motion.beadY!)
          : null,
      openDuration: Duration(milliseconds: motion.openMs),
      closeDuration: Duration(milliseconds: motion.closeMs),
      settleDrop: motion.settleDrop,
    );
  }

  void openClipboardPopover([GlobalKey? anchor]) => openBarPanel(
    'clipboard',
    anchor ?? _trayAnchorFor(barClipboardKey),
    (_, close) => ClipboardPopover(onClose: close),
    width: popoverWidth,
    placement: BarPanelAnchor.statusFlip,
  );

  void openUsbPopover([GlobalKey? anchor]) => openBarPanel(
    'usb',
    anchor ?? _trayAnchorFor(barUsbKey),
    (_, close) => UsbEjectPopover(onClose: close),
    width: 320,
    placement: BarPanelAnchor.statusFlip,
  );

  void activateCollapsedStatus(String statusKey, BarSettings settings) {
    switch (statusKey) {
      case 'status.wifi':
        openWifiPopover(barTrayKey);
      case 'status.bluetooth':
        openBluetoothPopover(barTrayKey);
      case 'status.volume':
        openVolumePopover(barTrayKey);
      case 'status.battery':
        openBatteryPopover(barTrayKey);
      case 'status.display':
        openDisplayPopover(barTrayKey);
      case 'status.focus':
        openFocusPopover(barTrayKey);
      case 'status.clipboard':
        openClipboardPopover(barTrayKey);
      case 'status.usb':
        openUsbPopover(barTrayKey);
      case 'status.notifications':
        openNotificationCenter(
          'notifications',
          merged: false,
          anchorOverride: barTrayKey,
        );
      case 'status.caffeine':
        showCaffeinePopover(
          ref: ref,
          anchor: barTrayKey,
          side: barSide,
          barHeight: barBodyHeight,
        );
      case 'status.vitals':
        showSystemVitalsPopover(
          ref: ref,
          anchor: barTrayKey,
          services: barServices,
          side: barSide,
          barHeight: barBodyHeight,
          onOpenSettings: () {
            closeKitPanel();
            openBarSettings(pageId: 'bar');
          },
        );
      case 'status.search':
        KitRequests.triggerSearch(
          fallback: barServices.toggleLauncher,
          monitorId: barEnvironment.output.monitorId,
        );
      case 'status.keyboard':
        ref.read(denialBridgeProvider).nextKeyboardLayout();
      case 'status.settings':
        openBarSettings();
      default:
        openBarSettings(pageId: 'bar');
    }
  }

  BarStatusCluster buildStatusCluster({
    required BarSettings settings,
    required Color ink,
    required double crossExtent,
    required double spacing,
    bool? horizontal,
  }) {
    return BarStatusCluster(
      services: barServices,
      settings: settings,
      openPanel: barOpenPanelId,
      ink: ink,
      monitorId: barEnvironment.output.monitorId,
      horizontal: horizontal ?? barHorizontal,
      crossExtent: crossExtent,
      spacing: spacing,
      wifiKey: barWifiKey,
      volumeKey: barVolumeKey,
      displayKey: barDisplayKey,
      focusKey: barFocusKey,
      batteryKey: barBatteryKey,
      usbKey: barUsbKey,
      bluetoothKey: barBluetoothKey,
      notificationsKey: barNotificationsKey,
      controlCenterKey: barControlCenterKey,
      settingsKey: barSettingsKey,
      trayKey: barTrayKey,
      awayIsNegative: barSide == PanelEdge.bottom || barSide == PanelEdge.right,
      trayEdge: switch (barSide) {
        PanelEdge.bottom => TrayHostEdge.bottom,
        PanelEdge.left => TrayHostEdge.left,
        PanelEdge.right => TrayHostEdge.right,
        _ => TrayHostEdge.top,
      },
      onTraySettings: () => openBarSettings(pageId: 'bar'),
      onTray: () {
        final trayIds = ref.read(barServices.trayItemIds);
        trayNames.resolve(trayIds);
        final poolKeys = <String>[
          for (final id in trayIds) trayNames.of(id).key,
          if (settings.trayCollapseBuiltinStatus)
            for (final id in settings.statusOrder)
              if (id != 'tray' &&
                  id != 'controlcenter' &&
                  !isTrayNonCollapsibleKey('status.$id'))
                'status.$id',
        ];
        final part = settings.partitionTrayItems(
          poolKeys,
          usageCounts: trayUsage.counts,
        );
        final count = part.hidden.length + part.alwaysHidden.length;
        final fold = settings.trayFoldInForce;
        final capsule = fold == BarTrayFold.floatingBar;
        final drawer = fold == BarTrayFold.labeledDrawer;
        final density = KitStyle.of(context).density.clamp(0.75, 1.35);
        final gridMetrics = TrayOverflowGridMetrics.compute(
          itemCount: part.hidden.length,
          density: density,
          hasFooterControls: part.alwaysHidden.isNotEmpty,
        );
        final alwaysWidthBoost =
            (part.alwaysHidden.isNotEmpty ? 46.0 : 0.0) * density;
        final width = drawer
            ? (340.0 * density).clamp(280.0, 460.0)
            : capsule
            ? (count == 0
                  ? 220.0
                  : math.min(
                      680.0,
                      math.max(
                        186.0,
                        count * 30.0 * density +
                            math.max(0, count - 1) * 4.0 * density +
                            106.0 * density +
                            alwaysWidthBoost,
                      ),
                    ))
            : gridMetrics.popupWidth;
        var shelfOffset = 0.0;
        if (capsule && barHorizontal) {
          final anchorRect = kitSceneRect(barTrayKey);
          final sceneWidth = MediaQuery.sizeOf(context).width;
          if (settings.trayFloatingLocation ==
              BarTrayFloatingLocation.mousePointer) {
            final pointer =
                shellSurfaceRuntime.trayState(traySurfaceId).lastPointerGlobal;
            if (pointer != null && anchorRect != null) {
              final halfW = width / 2;
              final rawCenter = pointer.dx;
              final minCenter =
                  settings.islandEnabled && anchorRect.center.dx > sceneWidth / 2
                  ? sceneWidth / 2 + 120 + halfW
                  : halfW + 8;
              final clampedMin = math.min(minCenter, sceneWidth - halfW - 8);
              final clampedMax = math.max(clampedMin, sceneWidth - halfW - 8);
              final desiredCenter = rawCenter.clamp(clampedMin, clampedMax);
              shelfOffset = desiredCenter - anchorRect.center.dx;
            }
          } else if (settings.trayFloatingLocation ==
                  BarTrayFloatingLocation.dynamic &&
              anchorRect != null &&
              settings.islandEnabled &&
              anchorRect.center.dx > sceneWidth / 2) {
            final islandRight = sceneWidth / 2 + 110;
            final desiredLeft = anchorRect.center.dx - width / 2;
            if (desiredLeft < islandRight) {
              final maxShift = math.max(
                0.0,
                sceneWidth - 8 - (anchorRect.center.dx + width / 2),
              );
              shelfOffset = math.min(islandRight - desiredLeft, maxShift);
            }
          }
        }
        final motion = trayPanelMotionFor(
          fold,
          reduced: KitMotion.reduced(context),
        );
        openBarPanel(
          'tray',
          barTrayKey,
          (_, close) => TrayPopover(
            services: barServices,
            settings: settings,
            onClose: close,
            onActivateStatus: (statusKey) =>
                activateCollapsedStatus(statusKey, settings),
            onOpenSettings: () => openBarSettings(pageId: 'bar'),
          ),
          width: width,
          radius: capsule ? 22 : null,
          placement: BarPanelAnchor.centred,
          alignOffset: shelfOffset,
          fadeOnly: motion.fadeOnly,
          beadOverride: motion.beadX != null && motion.beadY != null
              ? Size(motion.beadX!, motion.beadY!)
              : null,
          openDuration: Duration(milliseconds: motion.openMs),
          closeDuration: Duration(milliseconds: motion.closeMs),
          settleDrop: motion.settleDrop,
        );
      },
      onWifi: () => openWifiPopover(barWifiKey),
      onBluetooth: () => openBluetoothPopover(barBluetoothKey),
      onVolume: openVolumePopover,
      onDisplay: () => openDisplayPopover(barDisplayKey),
      onFocus: () => openFocusPopover(barFocusKey),
      onBattery: () => openBatteryPopover(barBatteryKey),
      onUsb: () => openUsbPopover(barUsbKey),
      onSearch: () => KitRequests.triggerSearch(
        fallback: barServices.toggleLauncher,
        monitorId: barEnvironment.output.monitorId,
      ),
      clipboardKey: barClipboardKey,
      onClipboard: () => openClipboardPopover(barClipboardKey),
      onNotifications: () =>
          openNotificationCenter('notifications', merged: false),
      onControlCenter: () =>
          openDeclarativeSlot('primaryPanel', anchorKey: barControlCenterKey),
      onEditControls: () => openDeclarativeSlot(
        'primaryPanel',
        anchorKey: barControlCenterKey,
        initialEditing: true,
      ),
      onSettings: () => openBarSettings(pageId: 'bar'),
    );
  }
}
