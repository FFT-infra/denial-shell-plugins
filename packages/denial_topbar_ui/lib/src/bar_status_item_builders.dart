import 'dart:async';

import 'package:denial_design/kit_haptics.dart';
import 'package:denial_design/kit_icons.dart' show BarGlyph, BarIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/mac_kit.dart' show macRed;
import 'package:denial_flutter_sdk/platform.dart' show DenialTextInputState;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellActionEnvelope, shellActions;
import 'package:denial_services/removable_storage_service.dart'
    show RemovableDriveVolume;
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_settings.dart';
import 'bar_status_cc_slot.dart';
import 'bar_status_cell.dart';
import 'bar_status_items.dart';
import 'bar_status_menus.dart';
import 'bar_tokens.dart';
import 'l10n.dart';
import 'surface/declarative_panel_geometry_model.dart'
    show declarativePanelGeometryStore;
import 'surface/shell_bar_status_atoms.dart' show ShellBusTopicView;
import 'surface/shell_data_bus_extra_bridge.dart'
    show notifyShellKeyboardImeChanged;
import 'surface/shell_ime_switch_hud.dart'
    show formatMacImeBadge, formatMacImeLabel;
import 'usb_eject_control.dart';

/// Menu bar Keyboard layout / Fcitx5 IME status item with macOS framed badge.
class BarKeyboardStatusItem extends ConsumerWidget {
  const BarKeyboardStatusItem({
    required this.ink,
    required this.width,
    required this.layoutCode,
    required this.layoutLabel,
    required this.textInput,
    required this.secondaryOpen,
    required this.onSecondaryTapAt,
    super.key,
  });

  final Color ink;
  final double width;
  final String layoutCode;
  final String layoutLabel;
  final DenialTextInputState? textInput;
  final bool secondaryOpen;
  final ValueChanged<Offset> onSecondaryTapAt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ShellBusTopicView(
      topics: const <String>['keyboard'],
      builder: (context, snap) {
        final kb = snap['keyboard'] is Map
            ? (snap['keyboard'] as Map).cast<String, Object?>()
            : <String, Object?>{
                'layout': layoutCode,
                'layoutLabel': layoutLabel,
              };
        final imActive = kb['imActive'] == true;
        final imeAvailable =
            kb['imeAvailable'] == true ||
            kb['fcitxAvailable'] == true ||
            kb['ibusAvailable'] == true;
        final badge = kb.isNotEmpty
            ? formatMacImeBadge(kb)
            : barKeyboardLayoutBadge(layoutCode, textInput);
        final zh = kitIsChinese(context);
        final tipLabel = kb.isNotEmpty
            ? formatMacImeLabel(kb, zh: zh)
            : layoutLabel;
        final isCjkSingle = badge.runes.length == 1 && badge.codeUnitAt(0) > 127;

        return BarStatusCell(
          ink: ink,
          width: width,
          onTap: () {
            if (imeAvailable || textInput?.active == true) {
              unawaited(
                shellActions
                    .dispatch(const ShellActionEnvelope(id: 'keyboard.toggle_im'))
                    .then((res) {
                      if (!res.isOk) {
                        ref.read(denialBridgeProvider).nextKeyboardLayout();
                        notifyShellKeyboardImeChanged();
                      }
                    }),
              );
            } else {
              ref.read(denialBridgeProvider).nextKeyboardLayout();
              notifyShellKeyboardImeChanged();
            }
          },
          onSecondaryTapAt: onSecondaryTapAt,
          secondaryOpen: secondaryOpen,
          tooltip: '${context.tr('Switch keyboard layout')}: $tipLabel',
          child: Container(
            height: 18,
            constraints: const BoxConstraints(minWidth: 24),
            padding: EdgeInsets.symmetric(horizontal: isCjkSingle ? 4 : 4),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: imActive
                  ? ink.withValues(alpha: 0.14)
                  : const Color(0x00000000),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: ink.withValues(alpha: imActive ? 0.62 : 0.44),
                width: 1.0,
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                badge,
                maxLines: 1,
                textScaler: TextScaler.noScaling,
                style: BarType.caption.copyWith(
                  fontSize: isCjkSingle ? 11.0 : 10.0,
                  fontWeight: FontWeight.w700,
                  height: 1.05,
                  letterSpacing: isCjkSingle ? 0 : 0.15,
                  color: ink,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Menu bar Focus / Do Not Disturb status item.
class BarFocusStatusItem extends ConsumerWidget {
  const BarFocusStatusItem({
    required this.ink,
    required this.width,
    required this.focusDndActive,
    required this.open,
    required this.secondaryOpen,
    required this.onSecondaryTapAt,
    this.anchorKey,
    this.onTap,
    super.key,
  });

  final Color ink;
  final double width;
  final GlobalKey? anchorKey;
  final bool focusDndActive;
  final bool open;
  final bool secondaryOpen;
  final VoidCallback? onTap;
  final ValueChanged<Offset> onSecondaryTapAt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return BarStatusCell(
      key: anchorKey,
      ink: ink,
      width: width,
      onTap:
          onTap ??
          () => ref
              .read(desktopNotificationsProvider.notifier)
              .toggleDoNotDisturb(),
      onSecondaryTapAt: onSecondaryTapAt,
      secondaryOpen: secondaryOpen,
      tooltip: focusDndActive
          ? '${context.tr('Focus')}: ${context.tr('Do Not Disturb')}'
          : context.tr('Focus'),
      open: open,
      child: BarGlyph(
        BarIcons.moonFill,
        size: BarTokens.statusIconSize - 1,
        color: focusDndActive ? ink : ink.withValues(alpha: 0.55),
      ),
    );
  }
}

/// Menu bar Search status item.
class BarSearchStatusItem extends StatelessWidget {
  const BarSearchStatusItem({
    required this.ink,
    required this.width,
    required this.secondaryOpen,
    required this.onTap,
    required this.onSecondaryTapAt,
    super.key,
  });

  final Color ink;
  final double width;
  final bool secondaryOpen;
  final VoidCallback onTap;
  final ValueChanged<Offset> onSecondaryTapAt;

  @override
  Widget build(BuildContext context) {
    return BarStatusCell(
      ink: ink,
      width: width,
      onTap: onTap,
      onLongPress: () {
        KitHaptics.tick();
        declarativePanelGeometryStore.resetBySuffix('.omni_launcher');
        onTap();
      },
      onSecondaryTapAt: onSecondaryTapAt,
      secondaryOpen: secondaryOpen,
      tooltip: context.tr('Search'),
      child: BarGlyph(
        BarIcons.search,
        size: BarTokens.statusIconSize - 1,
        color: ink,
      ),
    );
  }
}

/// Menu bar Clipboard status item.
class BarClipboardStatusItem extends StatelessWidget {
  const BarClipboardStatusItem({
    required this.ink,
    required this.width,
    required this.open,
    required this.secondaryOpen,
    required this.onTap,
    required this.onSecondaryTapAt,
    this.anchorKey,
    super.key,
  });

  final Color ink;
  final double width;
  final GlobalKey? anchorKey;
  final bool open;
  final bool secondaryOpen;
  final VoidCallback onTap;
  final ValueChanged<Offset> onSecondaryTapAt;

  @override
  Widget build(BuildContext context) {
    return BarStatusCell(
      key: anchorKey,
      ink: ink,
      width: width,
      onTap: onTap,
      onSecondaryTapAt: onSecondaryTapAt,
      secondaryOpen: secondaryOpen,
      tooltip: context.tr('Clipboard History'),
      open: open,
      child: BarGlyph(
        BarIcons.clipboard,
        size: BarTokens.statusIconSize - 1,
        color: ink,
      ),
    );
  }
}

/// Menu bar Notifications bell status item with unread dot/counter badge.
class BarNotificationsStatusItem extends ConsumerWidget {
  const BarNotificationsStatusItem({
    required this.settings,
    required this.ink,
    required this.cellWidth,
    required this.expandedWidth,
    required this.open,
    required this.secondaryOpen,
    required this.onTap,
    required this.onSecondaryTapAt,
    this.anchorKey,
    super.key,
  });

  final BarSettings settings;
  final Color ink;
  final double cellWidth;
  final double expandedWidth;
  final GlobalKey? anchorKey;
  final bool open;
  final bool secondaryOpen;
  final VoidCallback onTap;
  final ValueChanged<Offset> onSecondaryTapAt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(
      desktopNotificationsProvider.select((state) => state.unreadCount),
    );
    final dnd = ref.watch(
      desktopNotificationsProvider.select((state) => state.doNotDisturb),
    );
    final showCount = settings.bellShowUnreadCount && unread > 0;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        if (event.kind == PointerDeviceKind.mouse &&
            (event.buttons & kMiddleMouseButton) != 0) {
          ref.read(desktopNotificationsProvider.notifier).toggleDoNotDisturb();
        }
      },
      child: BarStatusCell(
        key: anchorKey,
        ink: ink,
        width: showCount && unread > 9 ? expandedWidth : cellWidth,
        onTap: onTap,
        onSecondaryTapAt: onSecondaryTapAt,
        secondaryOpen: secondaryOpen,
        tooltip: dnd
            ? '${context.tr('Notifications')} (${context.tr('Do Not Disturb')})'
            : context.tr('Notifications'),
        open: open,
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            BarGlyph(
              dnd
                  ? BarIcons.bellSlash
                  : (unread > 0 ? BarIcons.bellFill : BarIcons.bell),
              size: BarTokens.statusIconSize,
              color: dnd ? ink.withValues(alpha: 0.55) : ink,
            ),
            if (unread > 0)
              Positioned(
                right: showCount ? -6 : -3,
                top: showCount ? -4 : -2,
                child: showCount
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 3.5,
                          vertical: 0.5,
                        ),
                        constraints: const BoxConstraints(minWidth: 13),
                        decoration: BoxDecoration(
                          color: macRed,
                          borderRadius: KitStyle.of(context).disc(13),
                        ),
                        child: Text(
                          unread > 99 ? '99+' : '$unread',
                          textAlign: TextAlign.center,
                          style: BarType.caption.copyWith(
                            fontSize: 9,
                            height: 1.15,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xffffffff),
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      )
                    : Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: macRed,
                          borderRadius: KitStyle.of(context).disc(7),
                        ),
                      ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Menu bar Control Centre status item with brightness scroll listener.
class BarControlCenterStatusItem extends ConsumerWidget {
  const BarControlCenterStatusItem({
    required this.services,
    required this.settings,
    required this.monitorId,
    required this.ink,
    required this.width,
    required this.controlCenterKey,
    required this.controlCenterOpen,
    required this.controlCenterSecondaryOpen,
    required this.volumeOpen,
    required this.volumeSecondaryOpen,
    required this.morphVolume,
    required this.morphBrightness,
    required this.foldOwnsShiftMenu,
    required this.horizontal,
    required this.onControlCenter,
    required this.onEditControls,
    required this.onSettings,
    required this.onVolume,
    required this.onVolumeSecondaryTapAt,
    super.key,
  });

  final ShellServices services;
  final BarSettings settings;
  final int? monitorId;
  final Color ink;
  final double width;
  final GlobalKey? controlCenterKey;
  final bool controlCenterOpen;
  final bool controlCenterSecondaryOpen;
  final bool volumeOpen;
  final bool volumeSecondaryOpen;
  final bool morphVolume;
  final bool morphBrightness;
  final bool foldOwnsShiftMenu;
  final bool horizontal;
  final VoidCallback onControlCenter;
  final VoidCallback onEditControls;
  final VoidCallback onSettings;
  final VoidCallback onVolume;
  final ValueChanged<Offset> onVolumeSecondaryTapAt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Listener(
      onPointerSignal: (event) {
        if (!settings.barStatusScrollActions || event is! PointerScrollEvent) {
          return;
        }
        final dy = event.scrollDelta.dy;
        if (dy == 0) return;
        final step = settings.statusScrollBrightnessStep;
        stepPrimaryDisplayBrightness(
          ref,
          dy < 0 ? step : -step,
          monitorId: monitorId,
        );
      },
      child: BarControlCentreSlot(
        services: services,
        settings: settings,
        monitorId: monitorId,
        ink: ink,
        width: width,
        controlCenterKey: controlCenterKey,
        controlCenterOpen: controlCenterOpen,
        controlCenterSecondaryOpen: controlCenterSecondaryOpen,
        volumeOpen: volumeOpen,
        volumeSecondaryOpen: volumeSecondaryOpen,
        morphVolume: morphVolume,
        morphBrightness: morphBrightness,
        onControlCenter: onControlCenter,
        onControlCenterSecondaryTapAt: (globalPos) {
          if (foldOwnsShiftMenu && HardwareKeyboard.instance.isShiftPressed) {
            return;
          }
          showControlCenterIconContextMenu(
            ref: ref,
            at: globalPos,
            vertical: !horizontal,
            settings: settings,
            onEditControls: onEditControls,
            onOpenBarSettings: onSettings,
          );
        },
        onVolume: onVolume,
        onVolumeSecondaryTapAt: onVolumeSecondaryTapAt,
      ),
    );
  }
}

/// Menu bar Settings gear status item.
class BarSettingsStatusItem extends StatelessWidget {
  const BarSettingsStatusItem({
    required this.ink,
    required this.width,
    required this.open,
    required this.secondaryOpen,
    required this.onTap,
    required this.onSecondaryTapAt,
    this.anchorKey,
    super.key,
  });

  final Color ink;
  final double width;
  final GlobalKey? anchorKey;
  final bool open;
  final bool secondaryOpen;
  final VoidCallback onTap;
  final ValueChanged<Offset> onSecondaryTapAt;

  @override
  Widget build(BuildContext context) {
    return BarStatusCell(
      key: anchorKey,
      ink: ink,
      width: width,
      onTap: onTap,
      onSecondaryTapAt: onSecondaryTapAt,
      secondaryOpen: secondaryOpen,
      tooltip: context.tr('Menu Bar Settings…'),
      open: open,
      child: BarGlyph(
        BarIcons.gear,
        size: BarTokens.statusIconSize,
        color: ink,
      ),
    );
  }
}

/// Builds the active `id -> Widget` status item map for [BarStatusCluster].
Map<String, Widget> buildBarStatusItemsMap({
  required WidgetRef ref,
  required ShellServices services,
  required BarSettings settings,
  required String? openPanel,
  required Color ink,
  required bool horizontal,
  required double crossExtent,
  required int? monitorId,
  required bool dark,
  required bool splitBadges,
  required bool foldOwnsShiftMenu,
  required bool btAvailable,
  required bool hasBattery,
  required bool showKeyboardCell,
  required String? activeLayoutCode,
  required String? activeLayoutLabel,
  required DenialTextInputState? textInput,
  required bool showVolumeCell,
  required bool volumeTransientStandalone,
  required bool volumeMorphInControlCenter,
  required bool showDisplayCell,
  required bool showFocusCell,
  required bool focusDndActive,
  required List<RemovableDriveVolume> usbDrives,
  required VoidCallback onWifi,
  required VoidCallback onVolume,
  required VoidCallback? onDisplay,
  required VoidCallback? onFocus,
  required VoidCallback onBluetooth,
  required VoidCallback onSearch,
  required VoidCallback onClipboard,
  required VoidCallback onBattery,
  required VoidCallback? onUsb,
  required VoidCallback onNotifications,
  required VoidCallback onControlCenter,
  required VoidCallback? onEditControls,
  required VoidCallback onSettings,
  required GlobalKey? wifiKey,
  required GlobalKey? bluetoothKey,
  required GlobalKey? volumeKey,
  required GlobalKey? displayKey,
  required GlobalKey? focusKey,
  required GlobalKey? clipboardKey,
  required GlobalKey? batteryKey,
  required GlobalKey? usbKey,
  required GlobalKey? notificationsKey,
  required GlobalKey? controlCenterKey,
  required GlobalKey? settingsKey,
}) {
  double span(double width) => horizontal ? width : crossExtent;
  bool removeOpen(String id) => openPanel == 'status-item-menu:$id';

  ValueChanged<Offset> removeMenu(String id) => barStatusRemoveMenu(
    ref,
    id: id,
    foldOwnsShiftMenu: foldOwnsShiftMenu,
    horizontal: horizontal,
  );

  ValueChanged<Offset> visibilityMenu(
    String id, {
    required BarStatusVisibility current,
    required BarSettings Function(BarSettings, BarStatusVisibility) apply,
  }) => barStatusVisibilityMenu(
    ref,
    id: id,
    foldOwnsShiftMenu: foldOwnsShiftMenu,
    horizontal: horizontal,
    current: current,
    apply: apply,
  );

  final cMauve = dark ? const Color(0xffcba6f7) : const Color(0xff8839ef);
  final cSky = dark ? const Color(0xff89dceb) : const Color(0xff04a5e5);
  final cRed = dark ? const Color(0xfff38ba8) : const Color(0xffd20f39);
  final cYellow = dark ? const Color(0xfff9e2af) : const Color(0xffdf8e1d);
  final percent = settings.showBatteryPercent && horizontal;

  return <String, Widget>{
    if (settings.showWifi)
      'wifi': BarWifiStatusItem(
        services: services,
        ink: ink,
        width: span(BarTokens.statusCellWidth),
        anchorKey: wifiKey,
        open: openPanel == 'wifi',
        secondaryOpen: removeOpen('wifi'),
        splitBadge: splitBadges,
        splitTint: cMauve,
        dark: dark,
        onTap: onWifi,
        onSecondaryTapAt: removeMenu('wifi'),
      ),
    if (btAvailable)
      'bluetooth': BarBluetoothStatusItem(
        ink: ink,
        width: span(BarTokens.statusCellWidth),
        anchorKey: bluetoothKey,
        open: openPanel == 'bluetooth',
        secondaryOpen: removeOpen('bluetooth'),
        splitBadge: splitBadges,
        splitTint: cSky,
        dark: dark,
        onTap: onBluetooth,
        onSecondaryTapAt: removeMenu('bluetooth'),
      ),
    if (showVolumeCell)
      'volume': BarVolumeStatusItem(
        services: services,
        settings: settings,
        ink: ink,
        width: span(BarTokens.statusCellWidth),
        anchorKey: volumeKey,
        open: openPanel == 'volume',
        secondaryOpen: removeOpen('volume'),
        transientStandalone: volumeTransientStandalone,
        splitBadge: splitBadges,
        splitTint: cRed,
        dark: dark,
        onTap: onVolume,
        onSecondaryTapAt: visibilityMenu(
          'volume',
          current: settings.volumeVisibility,
          apply: (s, mode) => s.withVolumeVisibility(mode),
        ),
      ),
    if (hasBattery)
      'battery': BarBatteryStatusItem(
        services: services,
        settings: settings,
        ink: ink,
        width: span(percent ? 63 : 39),
        percent: percent,
        monitorId: monitorId,
        anchorKey: batteryKey,
        open: openPanel == 'battery',
        secondaryOpen: removeOpen('battery'),
        splitBadge: splitBadges,
        splitTint: cYellow,
        dark: dark,
        onTap: onBattery,
        onSecondaryTapAt: removeMenu('battery'),
      ),
    if (showKeyboardCell && activeLayoutCode != null && activeLayoutLabel != null)
      'keyboard': BarKeyboardStatusItem(
        ink: ink,
        width: span(36),
        layoutCode: activeLayoutCode,
        layoutLabel: activeLayoutLabel,
        textInput: textInput,
        secondaryOpen: removeOpen('keyboard'),
        onSecondaryTapAt: visibilityMenu(
          'keyboard',
          current: settings.keyboardVisibility,
          apply: (s, mode) => s.withKeyboardVisibility(mode),
        ),
      ),
    if (showDisplayCell)
      'display': BarDisplayStatusItem(
        settings: settings,
        ink: ink,
        width: span(BarTokens.statusCellWidth),
        anchorKey: displayKey,
        open: openPanel == 'display',
        secondaryOpen: removeOpen('display'),
        onTap: onDisplay,
        onSecondaryTapAt: visibilityMenu(
          'display',
          current: settings.displayVisibility,
          apply: (s, mode) => s.withDisplayVisibility(mode),
        ),
      ),
    if (showFocusCell)
      'focus': BarFocusStatusItem(
        ink: ink,
        width: span(BarTokens.statusCellWidth),
        anchorKey: focusKey,
        focusDndActive: focusDndActive,
        open: openPanel == 'focus',
        secondaryOpen: removeOpen('focus'),
        onTap: onFocus,
        onSecondaryTapAt: visibilityMenu(
          'focus',
          current: settings.focusVisibility,
          apply: (s, mode) => s.withFocusVisibility(mode),
        ),
      ),
    if (settings.showSearch)
      'search': BarSearchStatusItem(
        ink: ink,
        width: span(BarTokens.statusCellWidth),
        secondaryOpen: removeOpen('search'),
        onTap: onSearch,
        onSecondaryTapAt: removeMenu('search'),
      ),
    if (settings.showClipboard)
      'clipboard': BarClipboardStatusItem(
        ink: ink,
        width: span(BarTokens.statusCellWidth),
        anchorKey: clipboardKey,
        open: openPanel == 'clipboard',
        secondaryOpen: removeOpen('clipboard'),
        onTap: onClipboard,
        onSecondaryTapAt: removeMenu('clipboard'),
      ),
    if (settings.showNotifications && !settings.mergedNotificationCenter)
      'notifications': BarNotificationsStatusItem(
        settings: settings,
        ink: ink,
        cellWidth: span(BarTokens.statusCellWidth),
        expandedWidth: span(BarTokens.statusCellWidth + 6),
        anchorKey: notificationsKey,
        open: openPanel == 'notifications',
        secondaryOpen: removeOpen('notifications'),
        onTap: onNotifications,
        onSecondaryTapAt: removeMenu('notifications'),
      ),
    if (usbDrives.isNotEmpty && onUsb != null)
      'usb': BarUsbStatusItem(
        drives: usbDrives,
        ink: ink,
        width: span(usbDrives.length == 1 ? 82 : 44),
        anchorKey: usbKey,
        open: openPanel == 'usb',
        secondaryOpen: removeOpen('usb'),
        onTap: onUsb,
        onSecondaryTapAt: (_) => onUsb(),
      ),
    if (settings.showControlCenter)
      'controlcenter': BarControlCenterStatusItem(
        services: services,
        settings: settings,
        monitorId: monitorId,
        ink: ink,
        width: span(BarTokens.controlCentreWidth),
        controlCenterKey: controlCenterKey,
        controlCenterOpen: openPanel == 'controlcenter',
        controlCenterSecondaryOpen: removeOpen('controlcenter'),
        volumeOpen: openPanel == 'volume',
        volumeSecondaryOpen: removeOpen('volume'),
        morphVolume: volumeMorphInControlCenter,
        morphBrightness: !settings.showsIsland && settings.activityHud,
        foldOwnsShiftMenu: foldOwnsShiftMenu,
        horizontal: horizontal,
        onControlCenter: onControlCenter,
        onEditControls: onEditControls ?? onControlCenter,
        onSettings: onSettings,
        onVolume: onVolume,
        onVolumeSecondaryTapAt: visibilityMenu(
          'volume',
          current: settings.volumeVisibility,
          apply: (s, mode) => s.withVolumeVisibility(mode),
        ),
      ),
    if (settings.showSettingsButton)
      'settings': BarSettingsStatusItem(
        ink: ink,
        width: span(BarTokens.statusCellWidth),
        anchorKey: settingsKey,
        open: openPanel == 'settings',
        secondaryOpen: removeOpen('settings'),
        onTap: onSettings,
        onSecondaryTapAt: removeMenu('settings'),
      ),
  };
}
