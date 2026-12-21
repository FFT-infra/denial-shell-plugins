import 'dart:async';

import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart'
    show ShellSurfaceHostScope;
import 'package:denial_services/clipboard_watch.dart';
import 'package:denial_services/mic_watch.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_button.dart' show BarCrossExtentScope;
import 'bar_preferences.dart';
import 'bar_settings.dart';
import 'bar_status_cell.dart';
import 'bar_status_cluster_tray.dart';
import 'bar_status_drag_link.dart';
import 'bar_status_item_builders.dart';
import 'bar_tokens.dart';
import 'cc_menubar_linkage.dart';
import 'surface/shell_bar_status_atoms.dart' show ShellBusTopicView;
import 'usb_eject_control.dart';

export 'bar_status_cell.dart'
    show BarPeekPill, BarStatusCell, HyprSplitBadge, barPartPillBox;
export 'bar_status_pills.dart'
    show
        BarCaffeinePill,
        BarClipboardPill,
        BarMediaPill,
        BarPrivacyPill,
        BarVitalsPill;
export 'tray_fold_bar.dart' show buildTrayIcons;

/// The right-hand cluster.
///
/// Order follows macOS's menu bar extras: tray, then the connectivity
/// glyph, the battery, notifications, Control Centre and the bar's own
/// settings button, arranged in canonical macOS status order with
/// trailing table; the swap puts Control Centre where macOS keeps it.
class BarStatusCluster extends ConsumerWidget {
  const BarStatusCluster({
    required this.services,
    required this.settings,
    required this.openPanel,
    required this.ink,
    required this.onWifi,
    required this.onVolume,
    this.onDisplay,
    this.onFocus,
    required this.onBluetooth,
    required this.onSearch,
    required this.onClipboard,
    this.clipboardKey,
    required this.onBattery,
    required this.onNotifications,
    required this.onControlCenter,
    this.onEditControls,
    required this.onSettings,
    this.onTray,
    this.onTraySettings,
    this.onUsb,
    this.trayKey,
    this.wifiKey,
    this.volumeKey,
    this.displayKey,
    this.focusKey,
    this.bluetoothKey,
    this.batteryKey,
    this.usbKey,
    this.notificationsKey,
    this.controlCenterKey,
    this.settingsKey,
    this.horizontal = true,
    this.awayIsNegative = false,
    this.trayEdge = TrayHostEdge.top,
    this.crossExtent = BarTokens.height,
    this.only,
    this.omit = const <String>{},
    this.spacing = BarTokens.statusSpacing,
    this.monitorId,
    super.key,
  });

  /// The same cluster drawn another way: in another [ink], as the one item
  /// [only], or without the items in [omit] because the bar places those on
  /// their own. Every view shares the anchors, so an item's popup opens from
  /// wherever that item is drawn.
  BarStatusCluster view({
    required Color ink,
    String? only,
    Set<String> omit = const <String>{},
  }) => BarStatusCluster(
    services: services,
    settings: settings,
    openPanel: openPanel,
    ink: ink,
    onWifi: onWifi,
    onVolume: onVolume,
    onDisplay: onDisplay,
    onFocus: onFocus,
    onBluetooth: onBluetooth,
    onSearch: onSearch,
    onClipboard: onClipboard,
    clipboardKey: clipboardKey,
    onBattery: onBattery,
    onNotifications: onNotifications,
    onControlCenter: onControlCenter,
    onEditControls: onEditControls,
    onSettings: onSettings,
    onTray: onTray,
    onTraySettings: onTraySettings,
    onUsb: onUsb,
    trayKey: trayKey,
    wifiKey: wifiKey,
    volumeKey: volumeKey,
    displayKey: displayKey,
    focusKey: focusKey,
    bluetoothKey: bluetoothKey,
    batteryKey: batteryKey,
    usbKey: usbKey,
    notificationsKey: notificationsKey,
    controlCenterKey: controlCenterKey,
    settingsKey: settingsKey,
    horizontal: horizontal,
    awayIsNegative: awayIsNegative,
    trayEdge: trayEdge,
    crossExtent: crossExtent,
    only: only,
    omit: omit,
    spacing: spacing,
    monitorId: monitorId,
  );

  /// Draws this one item and nothing else, indicators included.
  final String? only;

  /// Items left out of the cluster.
  final Set<String> omit;

  /// Room between two items.
  final double spacing;

  final ShellServices services;
  final BarSettings settings;
  final bool horizontal;
  final bool awayIsNegative;
  final TrayHostEdge trayEdge;

  /// The bar's thickness; on a vertical bar every cell is this wide.
  final double crossExtent;

  /// The panel currently open, so its cell keeps its plate.
  final String? openPanel;

  final Color ink;
  final VoidCallback onWifi;
  final VoidCallback onVolume;
  final VoidCallback? onDisplay;
  final VoidCallback? onFocus;
  final VoidCallback onBluetooth;
  final VoidCallback onSearch;
  final VoidCallback onClipboard;
  final GlobalKey? clipboardKey;
  final VoidCallback onBattery;
  final VoidCallback onNotifications;
  final VoidCallback onControlCenter;
  final VoidCallback? onEditControls;
  final VoidCallback onSettings;
  final VoidCallback? onTray;
  final VoidCallback? onTraySettings;
  final VoidCallback? onUsb;
  final GlobalKey? trayKey;

  /// Anchors the popup's scene rectangle. Without one the panel falls back to
  /// the screen edge instead of hanging under its own cell.
  final GlobalKey? wifiKey;
  final GlobalKey? volumeKey;
  final GlobalKey? displayKey;
  final GlobalKey? focusKey;
  final GlobalKey? bluetoothKey;
  final GlobalKey? batteryKey;
  final GlobalKey? usbKey;
  final GlobalKey? notificationsKey;
  final GlobalKey? controlCenterKey;
  final GlobalKey? settingsKey;
  final int? monitorId;

  Map<String, GlobalKey> _collectSlotKeys() => <String, GlobalKey>{
    if (trayKey != null) 'tray': trayKey!,
    if (wifiKey != null) 'wifi': wifiKey!,
    if (bluetoothKey != null) 'bluetooth': bluetoothKey!,
    if (volumeKey != null) 'volume': volumeKey!,
    if (displayKey != null) 'display': displayKey!,
    if (batteryKey != null) 'battery': batteryKey!,
    if (usbKey != null) 'usb': usbKey!,
    if (focusKey != null) 'focus': focusKey!,
    if (clipboardKey != null) 'clipboard': clipboardKey!,
    if (notificationsKey != null) 'notifications': notificationsKey!,
    if (controlCenterKey != null) 'controlcenter': controlCenterKey!,
    if (settingsKey != null) 'settings': settingsKey!,
  };

  Widget _buildSingleOnly({
    required String only,
    required Map<String, Widget> byId,
    required double cellGap,
    required ShellThemeData theme,
    required KitStyle style,
  }) {
    final rendered = <Widget>[
      if (byId[only] != null)
        only == 'tray'
            ? byId['tray']!
            : wrapBarStatusCell(
                id: only,
                pill: settings.partPill,
                theme: theme,
                style: style,
                horizontal: horizontal,
                bodyHeight: crossExtent,
                child: byId[only]!,
              ),
    ];
    return Flex(
      direction: horizontal ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var index = 0; index < rendered.length; index++) ...<Widget>[
          if (index > 0) SizedBox.square(dimension: cellGap),
          rendered[index],
        ],
      ],
    );
  }

  List<String> _resolveWinClusterIds({
    required KitStyle style,
    required Map<String, Widget> byId,
    required Set<String> winClusterIds,
  }) {
    final isWindowsCluster =
        style.chrome.windowsStatusCluster &&
        horizontal &&
        this.only == null;
    final winCustomised =
        settings.collapseItems ||
        (settings.trayCollapseBuiltinStatus &&
            (barStatusTouchesTrayKey(settings, 'status.wifi') ||
                barStatusTouchesTrayKey(settings, 'status.volume') ||
                barStatusTouchesTrayKey(settings, 'status.battery')));
    if (!isWindowsCluster || winCustomised) return const <String>[];
    return <String>[
      for (final id in <String>{...settings.statusOrder, ...byId.keys})
        if (winClusterIds.contains(id) &&
            byId[id] != null &&
            !omit.contains(id))
          id,
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!settings.showKeyboard) {
      return _buildStatusRow(context, ref, const <String, Object?>{});
    }
    return ShellBusTopicView(
      topics: const <String>['keyboard'],
      builder: (ctx, snap) {
        final kbSnap = snap['keyboard'] is Map
            ? (snap['keyboard'] as Map).cast<String, Object?>()
            : const <String, Object?>{};
        return _buildStatusRow(ctx, ref, kbSnap);
      },
    );
  }

  Widget _buildStatusRow(
    BuildContext context,
    WidgetRef ref,
    Map<String, Object?> kbSnap,
  ) {
    final trayVisible = ref.watch(services.trayVisible);
    final trayIds = ref.watch(services.trayItemIds);
    final hasBattery =
        settings.showBattery &&
        ref.watch(services.battery.select((b) => b.capacity != null));
    final btAvailable =
        settings.showBluetooth &&
        ref.watch(bluetoothProvider.select((b) => b.available));
    final keyboard = settings.showKeyboard
        ? ref.watch(
            keyboardConfigurationProvider.select((s) => s.configuration),
          )
        : null;
    final textInput = settings.showKeyboard
        ? ref.watch(barTextInputActiveProvider).value
        : null;
    final layouts = keyboard?.layouts ?? const [];
    final activeLayout = layouts.isEmpty
        ? null
        : layouts[keyboard!.activeLayout.clamp(0, layouts.length - 1)];
    final imeAvailable =
        kbSnap['imeAvailable'] == true ||
        kbSnap['fcitxAvailable'] == true ||
        kbSnap['ibusAvailable'] == true ||
        textInput?.inputMethod == true;
    final showKeyboardCell =
        settings.showKeyboard &&
        (settings.keyboardAlwaysShow || layouts.length > 1 || imeAvailable);
    final volumeMorphInControlCenter =
        settings.volumeVisibility == BarStatusVisibility.whenActive &&
        settings.showControlCenter;
    final volumeTransientStandalone =
        settings.volumeVisibility == BarStatusVisibility.whenActive &&
        !settings.showControlCenter;
    final showVolumeCell =
        settings.volumeVisibility == BarStatusVisibility.always ||
        volumeTransientStandalone;
    final focusDndActive = settings.focusVisibility == BarStatusVisibility.never
        ? false
        : ref.watch(desktopNotificationsProvider.select((s) => s.doNotDisturb));
    final showFocusCell =
        settings.focusVisibility == BarStatusVisibility.always ||
        (settings.focusVisibility == BarStatusVisibility.whenActive &&
            focusDndActive);
    final showDisplayCell =
        settings.displayVisibility != BarStatusVisibility.never;

    final arrangeMode = ref.watch(barTrayArrangeModeProvider);
    final usbDrives = ref.watch(barUsbDrivesProvider);
    final splitBadges = settings.partPill == BarPartPill.split && horizontal;
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dark = theme.brightness == Brightness.dark;
    final foldOwnsShiftMenu =
        this.only == null &&
        settings.trayCollapseBuiltinStatus &&
        !omit.contains('tray');

    final byId = buildBarStatusItemsMap(
      ref: ref,
      services: services,
      settings: settings,
      openPanel: openPanel,
      ink: ink,
      horizontal: horizontal,
      crossExtent: crossExtent,
      monitorId: monitorId,
      dark: dark,
      splitBadges: splitBadges,
      foldOwnsShiftMenu: foldOwnsShiftMenu,
      btAvailable: btAvailable,
      hasBattery: hasBattery,
      showKeyboardCell: showKeyboardCell,
      activeLayoutCode: activeLayout?.layout,
      activeLayoutLabel: activeLayout?.label,
      textInput: textInput,
      showVolumeCell: showVolumeCell,
      volumeTransientStandalone: volumeTransientStandalone,
      volumeMorphInControlCenter: volumeMorphInControlCenter,
      showDisplayCell: showDisplayCell,
      showFocusCell: showFocusCell,
      focusDndActive: focusDndActive,
      usbDrives: usbDrives,
      onWifi: onWifi,
      onVolume: onVolume,
      onDisplay: onDisplay,
      onFocus: onFocus,
      onBluetooth: onBluetooth,
      onSearch: onSearch,
      onClipboard: onClipboard,
      onBattery: onBattery,
      onUsb: onUsb,
      onNotifications: onNotifications,
      onControlCenter: onControlCenter,
      onEditControls: onEditControls,
      onSettings: onSettings,
      wifiKey: wifiKey,
      bluetoothKey: bluetoothKey,
      volumeKey: volumeKey,
      displayKey: displayKey,
      focusKey: focusKey,
      clipboardKey: clipboardKey,
      batteryKey: batteryKey,
      usbKey: usbKey,
      notificationsKey: notificationsKey,
      controlCenterKey: controlCenterKey,
      settingsKey: settingsKey,
    );

    final recording = ref.watch(
      screenRecordingProvider.select((state) => state.recording),
    );
    final wantMic = settings.showMic || settings.activityStatus;
    final wantClip = settings.showClipboard;
    if (micWatch.wanted != wantMic || clipboardWatch.wanted != wantClip) {
      scheduleMicrotask(() {
        micWatch.setRunning(wantMic);
        unawaited(clipboardWatch.setRunning(wantClip));
      });
    }
    final micUsers = settings.showMic
        ? ref.watch(barMicUsersProvider)
        : const <String>[];
    final pillActive = settings.partPill != BarPartPill.none;
    final cellGap = pillActive ? (spacing < 4 ? 4.0 : spacing) : spacing;

    const winClusterIds = <String>{'wifi', 'volume', 'battery'};
    final activeClusterIds = _resolveWinClusterIds(
      style: style,
      byId: byId,
      winClusterIds: winClusterIds,
    );
    final mergeWinCluster = activeClusterIds.length >= 2;

    final includeBuiltinInFold =
        this.only == null &&
        settings.trayCollapseBuiltinStatus &&
        !omit.contains('tray');
    final collapsibleStatusIds = <String>{};
    final trayWidget = buildBarStatusTrayWidget(
      context: context,
      ref: ref,
      services: services,
      settings: settings,
      ink: ink,
      horizontal: horizontal,
      trayEdge: trayEdge,
      crossExtent: crossExtent,
      cellGap: cellGap,
      openPanel: openPanel,
      trayKey: trayKey,
      onTray: onTray,
      onTraySettings: onTraySettings,
      omit: omit,
      trayIds: trayIds,
      trayVisible: trayVisible,
      arrangeMode: arrangeMode,
      includeBuiltinInFold: includeBuiltinInFold,
      collapsibleStatusIds: collapsibleStatusIds,
      byId: byId,
      micUsers: micUsers,
      mergeWinCluster: mergeWinCluster,
      winClusterIds: winClusterIds,
      theme: theme,
      style: style,
    );
    if (trayWidget != null) byId['tray'] = trayWidget;

    final only = this.only;
    if (only != null) {
      return BarCrossExtentScope(
        crossExtent: crossExtent,
        child: _buildSingleOnly(
          only: only,
          byId: byId,
          cellGap: cellGap,
          theme: theme,
          style: style,
        ),
      );
    }

    final pillCells = buildBarStatusPillCells(
      context: context,
      ref: ref,
      settings: settings,
      ink: ink,
      horizontal: horizontal,
      awayIsNegative: awayIsNegative,
      crossExtent: crossExtent,
      openPanel: openPanel,
      controlCenterKey: controlCenterKey,
      omit: omit,
      byId: byId,
      collapsibleStatusIds: collapsibleStatusIds,
      micUsers: micUsers,
      recording: recording,
      mergeWinCluster: mergeWinCluster,
      winClusterIds: winClusterIds,
      activeClusterIds: activeClusterIds,
      onControlCenter: onControlCenter,
      onWifi: onWifi,
      onVolume: onVolume,
      onBattery: onBattery,
      theme: theme,
      style: style,
    );
    final visibleIds = <String>[
      for (final id in <String>{...settings.statusOrder, ...byId.keys})
        if (byId[id] != null &&
            !omit.contains(id) &&
            !collapsibleStatusIds.contains(id))
          id,
    ];
    final surfaceId =
        ShellSurfaceHostScope.maybeOf(context)?.surface.id ?? 'primary';

    return BarCrossExtentScope(
      crossExtent: crossExtent,
      child: BarStatusDropZone(
        monitorId: monitorId,
        surfaceId: surfaceId,
        horizontal: horizontal,
        cellGap: cellGap,
        visibleIds: visibleIds,
        slotKeys: _collectSlotKeys(),
        onDropCcTile: (tileId, insertIndex, vis) => ref
            .read(barSettingsProvider.notifier)
            .save(
              (cur) => applyCcTileDropToMenuBar(
                cur,
                tileId,
                insertIndex: insertIndex,
                visibleStatusIds: vis,
              ),
            ),
        children: pillCells,
      ),
    );
  }
}
