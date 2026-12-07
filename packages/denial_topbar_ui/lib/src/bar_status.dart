import 'dart:async';

import 'package:denial_flutter_sdk/models.dart' show SystemTrayStatus;
import 'package:denial_flutter_sdk/platform.dart' show DenialTextInputState;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/system_services.dart' show AudioLevelState;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_style.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_button.dart';
import 'package:denial_design/kit_glyphs.dart';
import 'bar_hud.dart' show BarHudHost, BarHudKind, BarHudSnapshot;
import 'package:denial_design/kit_icons.dart';
import 'bar_menu.dart';
import 'bar_preferences.dart';
import 'bar_settings.dart';
import 'bar_status_drag_link.dart';
import 'bar_status_menus.dart';
import 'bar_tokens.dart';
import 'cc_menubar_linkage.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_services/caffeine.dart';
import 'package:denial_services/clipboard_watch.dart';
import 'package:denial_services/night_light.dart';
import 'island/island_engine.dart' show IslandLevelGate;
import 'island/island_parts.dart' show BatteryGlyph;
import 'l10n.dart';
import 'package:denial_services/mic_watch.dart';
import 'package:denial_design/mac_kit.dart' show macOrange, macRed;
import 'panels/popovers.dart';
import 'package:denial_services/signal.dart';
import 'package:denial_services/system_telemetry.dart';
import 'tray_fold_bar.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellActionEnvelope, shellActions, shellSurfaceRuntime;
import 'package:denial_services/tray_names.dart';
import 'surface/shell_data_bus_extra_bridge.dart'
    show notifyShellKeyboardImeChanged;

export 'tray_fold_bar.dart' show buildTrayIcons;

/// One status item.
///
/// Status area item widths: tray 26, Wi-Fi / bell / volume /
/// Bluetooth 28, Control Centre 38, the clock `implicitWidth + 16`. The glyph
/// inside is 15–16 and the plate is the bar's own `width - 2 × height - 6`
/// wash, so a status item reads exactly like a menu title.
class BarStatusCell extends StatelessWidget {
  const BarStatusCell({
    required this.child,
    required this.ink,
    required this.width,
    this.onTap,
    this.onSecondaryTapAt,
    this.tooltip,
    this.open = false,
    this.secondaryOpen = false,
    super.key,
  });

  final Widget child;

  /// The bar's ink; the plate lightens under white and darkens under black.
  final Color ink;
  final double width;
  final VoidCallback? onTap;
  final ValueChanged<Offset>? onSecondaryTapAt;
  final String? tooltip;
  final bool open;
  final bool secondaryOpen;

  @override
  Widget build(BuildContext context) {
    return BarButton(
      onTap: onTap,
      onSecondaryTapAt: onSecondaryTapAt,
      open: open,
      secondaryOpen: secondaryOpen,
      ink: ink,
      width: width,
      tooltip: tooltip,
      padding: EdgeInsets.zero,
      child: child,
    );
  }
}

/// The right-hand cluster.
///
/// Order follows macOS 27's menu bar extras: tray, then the connectivity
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
    this.trayKey,
    this.wifiKey,
    this.volumeKey,
    this.displayKey,
    this.focusKey,
    this.bluetoothKey,
    this.batteryKey,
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
    trayKey: trayKey,
    wifiKey: wifiKey,
    volumeKey: volumeKey,
    displayKey: displayKey,
    focusKey: focusKey,
    bluetoothKey: bluetoothKey,
    batteryKey: batteryKey,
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
  final GlobalKey? trayKey;

  /// Anchors the popup's scene rectangle. Without one the panel falls back to
  /// the screen edge instead of hanging under its own cell.
  final GlobalKey? wifiKey;
  final GlobalKey? volumeKey;
  final GlobalKey? displayKey;
  final GlobalKey? focusKey;
  final GlobalKey? bluetoothKey;
  final GlobalKey? batteryKey;
  final GlobalKey? notificationsKey;
  final GlobalKey? controlCenterKey;
  final GlobalKey? settingsKey;
  final int? monitorId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
            keyboardConfigurationProvider.select(
              (state) => state.configuration,
            ),
          )
        : null;
    final textInput = settings.showKeyboard
        ? ref.watch(_textInputActiveProvider).value
        : null;
    final keyboardLayouts = keyboard?.layouts ?? const [];
    final activeLayout = keyboardLayouts.isEmpty
        ? null
        : keyboardLayouts[keyboard!.activeLayout.clamp(
            0,
            keyboardLayouts.length - 1,
          )];
    final showKeyboardCell =
        settings.showKeyboard &&
        (settings.keyboardAlwaysShow || keyboardLayouts.length > 1);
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

    double span(double width) => horizontal ? width : crossExtent;
    final percent = settings.showBatteryPercent && horizontal;
    final arrangeMode = ref.watch(_trayArrangeModeProvider);
    final tempShownMap = ref.watch(_trayTempShownProvider);
    final now = DateTime.now();
    final popoutAttention =
        settings.trayPopoutOnAttention || settings.traySurfaceAttentionItems;
    final attentionKeys = popoutAttention && settings.showTray
        ? () {
            trayNames.resolve(trayIds);
            final urgentIds = ref.watch(
              systemTrayProvider.select(
                (items) => <String>{
                  for (final item in items)
                    if (item.status == SystemTrayStatus.needsAttention) item.id,
                },
              ),
            );
            return <String>{
              for (final id in urgentIds)
                canonicalTrayItemKey(trayNames.of(id).key),
            };
          }()
        : const <String>{};
    final activeTempShown = <String>{
      for (final entry in tempShownMap.entries)
        if (entry.value.isAfter(now)) entry.key,
      ...resolveAttentionPopoutKeys(
        foldedKeys: <String>[
          for (final id in trayIds) canonicalTrayItemKey(trayNames.of(id).key),
        ],
        attentionKeys: attentionKeys,
        popoutEnabled: popoutAttention,
      ),
    };
    final effectiveTraySettings = activeTempShown.isEmpty
        ? settings
        : settings.copyWith(
            trayShown: <String>{...settings.trayShown, ...activeTempShown},
          );
    final sorting =
        settings.collapseItems ||
        settings.trayNever.isNotEmpty ||
        settings.trayHidden.isNotEmpty ||
        settings.trayShown.isNotEmpty ||
        settings.trayAlwaysHidden.isNotEmpty ||
        settings.trayOrder.isNotEmpty ||
        settings.trayAutoHideByFreq ||
        settings.trayCollapseBuiltinStatus ||
        activeTempShown.isNotEmpty ||
        arrangeMode;
    if (sorting) {
      trayNames.resolve(trayIds);
      ref.watch(_trayNamesProvider);
    }
    if (settings.trayAutoHideByFreq ||
        settings.trayOrder.isNotEmpty ||
        settings.collapseItems) {
      ref.watch(_trayUsageProvider);
    }

    final splitBadges = settings.partPill == BarPartPill.split && horizontal;
    final dark = context.shellTheme.brightness == Brightness.dark;
    final cMauve = dark ? const Color(0xffcba6f7) : const Color(0xff8839ef);
    final cSky = dark ? const Color(0xff89dceb) : const Color(0xff04a5e5);
    final cRed = dark ? const Color(0xfff38ba8) : const Color(0xffd20f39);
    final cYellow = dark ? const Color(0xfff9e2af) : const Color(0xffdf8e1d);

    final foldOwnsShiftMenu =
        this.only == null &&
        settings.trayCollapseBuiltinStatus &&
        !omit.contains('tray');

    ValueChanged<Offset> removeMenu(String id) => (Offset globalPos) {
      if (foldOwnsShiftMenu && HardwareKeyboard.instance.isShiftPressed) {
        return;
      }
      showBarMenu(
        ref: ref,
        panelId: 'status-item-menu:$id',
        at: globalPos,
        vertical: !horizontal,
        minWidth: 76,
        entries: (ctx) => <BarMenuEntry>[
          BarMenuItem(
            label: ctx.tr('Remove'),
            onSelected: () => ref
                .read(barSettingsProvider.notifier)
                .save((s) => s.withStatusItemVisible(id, false)),
          ),
        ],
      );
    };

    ValueChanged<Offset> visibilityMenu(
      String id, {
      required BarStatusVisibility current,
      required BarSettings Function(BarSettings, BarStatusVisibility) apply,
    }) => (Offset globalPos) {
      if (foldOwnsShiftMenu && HardwareKeyboard.instance.isShiftPressed) {
        return;
      }
      showStatusVisibilityContextMenu(
        ref: ref,
        panelId: 'status-item-menu:$id',
        at: globalPos,
        vertical: !horizontal,
        current: current,
        onSelect: (mode) => ref
            .read(barSettingsProvider.notifier)
            .save((s) => apply(s, mode)),
      );
    };

    bool removeOpen(String id) => openPanel == 'status-item-menu:$id';

    final byId = <String, Widget>{
      if (settings.showWifi)
        'wifi': Consumer(
          builder: (context, ref, _) {
            final wifi = ref.watch(services.connectedWifi);
            if (splitBadges) {
              return HyprSplitBadge(
                key: wifiKey,
                tint: cMauve,
                label: wifi?.ssid ?? context.tr('Off'),
                tooltip: wifi?.ssid ?? 'Wi-Fi',
                open: openPanel == 'wifi',
                onTap: onWifi,
                onSecondaryTapAt: removeMenu('wifi'),
                icon: BarGlyph(
                  wifi == null ? BarIcons.wifiSlash : BarIcons.wifi,
                  size: 13,
                  color: dark ? const Color(0xff1e1e2e) : const Color(0xffffffff),
                ),
              );
            }
            return BarStatusCell(
              key: wifiKey,
              ink: ink,
              width: span(BarTokens.statusCellWidth),
              onTap: onWifi,
              onSecondaryTapAt: removeMenu('wifi'),
              secondaryOpen: removeOpen('wifi'),
              tooltip: wifi?.ssid ?? 'Wi-Fi',
              open: openPanel == 'wifi',
              child: wifi == null
                  ? BarGlyph(
                      BarIcons.wifiSlash,
                      size: BarTokens.statusGlyphSize,
                      color: ink.withValues(alpha: 0.55),
                    )
                  : WifiGlyph(
                      size: BarTokens.statusIconSize,
                      color: ink,
                      strength: wifiSignalArcs(wifi.strength),
                    ),
            );
          },
        ),
      if (btAvailable)
        'bluetooth': Consumer(
          builder: (context, ref, _) {
            final powered = ref.watch(
              bluetoothProvider.select((state) => state.powered),
            );
            if (splitBadges) {
              return HyprSplitBadge(
                key: bluetoothKey,
                tint: cSky,
                label: context.tr(powered ? 'On' : 'Off'),
                tooltip: context.tr('Bluetooth'),
                open: openPanel == 'bluetooth',
                onTap: onBluetooth,
                onSecondaryTapAt: removeMenu('bluetooth'),
                icon: BarGlyph(
                  BarIcons.bluetooth,
                  size: 13,
                  color: dark ? const Color(0xff1e1e2e) : const Color(0xffffffff),
                ),
              );
            }
            return BarStatusCell(
              key: bluetoothKey,
              ink: ink,
              width: span(BarTokens.statusCellWidth),
              onTap: onBluetooth,
              onSecondaryTapAt: removeMenu('bluetooth'),
              secondaryOpen: removeOpen('bluetooth'),
              tooltip: context.tr('Bluetooth'),
              open: openPanel == 'bluetooth',
              child: BarGlyph(
                BarIcons.bluetooth,
                size: BarTokens.statusIconSize,
                color: ink.withValues(alpha: powered ? 1 : 0.45),
              ),
            );
          },
        ),
      if (showVolumeCell)
        'volume': volumeTransientStandalone
            ? _TransientVolumeCell(
                services: services,
                settings: settings,
                ink: ink,
                width: span(BarTokens.statusCellWidth),
                volumeKey: volumeKey,
                open: openPanel == 'volume',
                secondaryOpen: removeOpen('volume'),
                onTap: onVolume,
                onSecondaryTapAt: visibilityMenu(
                  'volume',
                  current: settings.volumeVisibility,
                  apply: (s, mode) => s.withVolumeVisibility(mode),
                ),
              )
            : Consumer(
          builder: (context, ref, _) {
            final volume = ref.watch(services.volume);
            final audible = ref.watch(services.volumeAvailable);
            final hwMuted = ref.watch(
              audioLevelStateProvider.select((s) => s.value?.muted ?? false),
            );
            final effectiveVol = hwMuted ? 0.0 : volume;
            final headphones = ref.watch(
              audioDevicesProvider.select((state) {
                final active = state.activeDevice;
                return active != null &&
                    outputDeviceIcon(active) == BarIcons.headphones;
              }),
            );
            final volumeMenu = visibilityMenu(
              'volume',
              current: settings.volumeVisibility,
              apply: (s, mode) => s.withVolumeVisibility(mode),
            );
            return Listener(
              onPointerSignal: (event) {
                if (!settings.barStatusScrollActions ||
                    event is! PointerScrollEvent ||
                    !audible) {
                  return;
                }
                final dy = event.scrollDelta.dy;
                if (dy == 0) return;
                final step = settings.statusScrollVolumeStep;
                final delta = dy < 0 ? step : -step;
                final next = (volume + delta).clamp(0.0, 1.0).toDouble();
                services.beginVolumeInteraction();
                services.setVolume(next);
                services.commitVolume(next);
              },
              child: splitBadges
                  ? HyprSplitBadge(
                      key: volumeKey,
                      tint: cRed,
                      label: audible ? '${(volume * 100).round()}%' : '--',
                      tooltip: audible
                          ? '${context.tr('Sound')} ${(volume * 100).round()}%'
                          : '${context.tr('Sound')}: ${context.tr('Unavailable')}',
                      open: openPanel == 'volume',
                      onTap: onVolume,
                      onSecondaryTapAt: volumeMenu,
                      icon: BarGlyph(
                        headphones
                            ? BarIcons.headphones
                            : volume <= 0.001
                            ? BarIcons.speakerSlashFill
                            : (volume < 0.34
                                  ? BarIcons.volumeDown
                                  : BarIcons.volumeUp),
                        size: 13,
                        color: dark
                            ? const Color(0xff1e1e2e)
                            : const Color(0xffffffff),
                      ),
                    )
                  : ValueListenableBuilder<BarHudKind?>(
                      valueListenable: BarHudHost.activeKind,
                      builder: (context, hudKind, _) =>
                          ValueListenableBuilder<BarHudSnapshot?>(
                            valueListenable: BarHudHost.snapshot,
                            builder: (context, hudSnap, _) {
                              final useHudSnap =
                                  hudKind == BarHudKind.volume &&
                                  hudSnap?.kind == BarHudKind.volume &&
                                  hudSnap?.level != null;
                              final shownVol = useHudSnap
                                  ? hudSnap!.level!
                                  : effectiveVol;
                              final shownMuted = useHudSnap
                                  ? hudSnap!.muted
                                  : (hwMuted || effectiveVol <= 0.001);
                              return BarStatusCell(
                                key: volumeKey,
                                ink: ink,
                                width: span(BarTokens.statusCellWidth),
                                onTap: onVolume,
                                onSecondaryTapAt: volumeMenu,
                                secondaryOpen: removeOpen('volume'),
                                tooltip: audible
                                    ? '${context.tr('Sound')} ${(shownVol * 100).round()}%'
                                    : '${context.tr('Sound')}: ${context.tr('Unavailable')}',
                                open:
                                    openPanel == 'volume' ||
                                    hudKind == BarHudKind.volume,
                                child: headphones
                                    ? BarGlyph(
                                        BarIcons.headphones,
                                        size: BarTokens.statusIconSize,
                                        color: audible
                                            ? ink
                                            : ink.withValues(alpha: 0.45),
                                      )
                                    : AnimatedVolumeGlyph(
                                        volume: shownVol,
                                        muted: shownMuted,
                                        size: BarTokens.statusIconSize,
                                        color: audible
                                            ? ink
                                            : ink.withValues(alpha: 0.45),
                                      ),
                              );
                            },
                          ),
                    ),
            );
          },
        ),
      if (hasBattery)
        'battery': Consumer(
          builder: (context, ref, _) {
            final battery = ref.watch(services.battery);
            final plugged = ref.watch(
              upowerProvider.select(
                (state) => state.snapshot?.onBattery == false,
              ),
            );
            return Listener(
              onPointerSignal: (event) {
                if (!settings.barStatusScrollActions ||
                    event is! PointerScrollEvent) {
                  return;
                }
                final dy = event.scrollDelta.dy;
                if (dy == 0) return;
                final step = settings.statusScrollBrightnessStep;
                _stepPrimaryBrightness(
                  ref,
                  dy < 0 ? step : -step,
                  monitorId: monitorId,
                );
              },
              child: splitBadges
                  ? HyprSplitBadge(
                      key: batteryKey,
                      tint: cYellow,
                      label: '${battery.capacity ?? 0}%',
                      tooltip:
                          '${context.tr('Battery')} ${battery.capacity ?? 0}%',
                      open: openPanel == 'battery',
                      onTap: onBattery,
                      onSecondaryTapAt: removeMenu('battery'),
                      icon: BarGlyph(
                        (battery.charging || battery.held || plugged)
                            ? BarIcons.boltFill
                            : BarIcons.battery75,
                        size: 13,
                        color: dark
                            ? const Color(0xff1e1e2e)
                            : const Color(0xffffffff),
                      ),
                    )
                  : BarStatusCell(
                      key: batteryKey,
                      ink: ink,
                      width: span(percent ? 63 : 39),
                      onTap: onBattery,
                      onSecondaryTapAt: removeMenu('battery'),
                      secondaryOpen: removeOpen('battery'),
                      tooltip: battery.held && !battery.charging
                          ? '${context.tr('Battery')} ${battery.capacity ?? 0}%, ${context.tr('Not Charging')}'
                          : '${context.tr('Battery')} ${battery.capacity ?? 0}%',
                      open: openPanel == 'battery',
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          if (percent)
                            Padding(
                              padding: const EdgeInsets.only(right: 5),
                              child: Text(
                                '${battery.capacity ?? 0}%',
                                style: BarType.batteryPercent.copyWith(
                                  color: ink,
                                ),
                              ),
                            ),
                          BatteryGlyph(
                            level: (battery.capacity ?? 0) / 100,
                            colour: ink,
                            charging: battery.charging || battery.held || plugged,
                          ),
                        ],
                      ),
                    ),
            );
          },
        ),
      if (showKeyboardCell && activeLayout != null)
        'keyboard': BarStatusCell(
          ink: ink,
          width: span(36),
          onTap: () {
            if (textInput?.active == true) {
              unawaited(
                shellActions
                    .dispatch(
                      const ShellActionEnvelope(id: 'keyboard.toggle_im'),
                    )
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
          onSecondaryTapAt: visibilityMenu(
            'keyboard',
            current: settings.keyboardVisibility,
            apply: (s, mode) => s.withKeyboardVisibility(mode),
          ),
          secondaryOpen: removeOpen('keyboard'),
          tooltip:
              '${context.tr('Switch keyboard layout')}: ${activeLayout.label}',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Text(
                _layoutBadge(activeLayout.layout, textInput),
                maxLines: 1,
                style: BarType.caption.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.4,
                  color: ink,
                ),
              ),
            ],
          ),
        ),
      if (showDisplayCell)
        'display': ValueListenableBuilder<bool>(
          valueListenable: NightLight.enabled,
          builder: (context, nightOn, _) {
            if (settings.displayVisibility == BarStatusVisibility.whenActive &&
                !nightOn &&
                openPanel != 'display') {
              return const SizedBox.shrink();
            }
            return BarStatusCell(
              key: displayKey,
              ink: ink,
              width: span(BarTokens.statusCellWidth),
              onTap: onDisplay,
              onSecondaryTapAt: visibilityMenu(
                'display',
                current: settings.displayVisibility,
                apply: (s, mode) => s.withDisplayVisibility(mode),
              ),
              secondaryOpen: removeOpen('display'),
              tooltip: context.tr('Display'),
              open: openPanel == 'display',
              child: BarGlyph(
                nightOn ? BarIcons.sunMaxFill : BarIcons.sunMax,
                size: BarTokens.statusIconSize,
                color: ink,
              ),
            );
          },
        ),
      if (showFocusCell)
        'focus': BarStatusCell(
          key: focusKey,
          ink: ink,
          width: span(BarTokens.statusCellWidth),
          onTap: onFocus ??
              () => ref
                  .read(desktopNotificationsProvider.notifier)
                  .toggleDoNotDisturb(),
          onSecondaryTapAt: visibilityMenu(
            'focus',
            current: settings.focusVisibility,
            apply: (s, mode) => s.withFocusVisibility(mode),
          ),
          secondaryOpen: removeOpen('focus'),
          tooltip: focusDndActive
              ? '${context.tr('Focus')}: ${context.tr('Do Not Disturb')}'
              : context.tr('Focus'),
          open: openPanel == 'focus',
          child: BarGlyph(
            BarIcons.moonFill,
            size: BarTokens.statusIconSize - 1,
            color: focusDndActive ? ink : ink.withValues(alpha: 0.55),
          ),
        ),
      if (settings.showSearch)
        'search': BarStatusCell(
          ink: ink,
          width: span(BarTokens.statusCellWidth),
          onTap: onSearch,
          onSecondaryTapAt: removeMenu('search'),
          secondaryOpen: removeOpen('search'),
          tooltip: context.tr('Search'),
          child: BarGlyph(
            BarIcons.search,
            size: BarTokens.statusIconSize - 1,
            color: ink,
          ),
        ),
      if (settings.showClipboard)
        'clipboard': BarStatusCell(
          key: clipboardKey,
          ink: ink,
          width: span(BarTokens.statusCellWidth),
          onTap: onClipboard,
          onSecondaryTapAt: removeMenu('clipboard'),
          secondaryOpen: removeOpen('clipboard'),
          tooltip: context.tr('Clipboard History'),
          open: openPanel == 'clipboard',
          child: BarGlyph(
            BarIcons.clipboard,
            size: BarTokens.statusIconSize - 1,
            color: ink,
          ),
        ),
      if (settings.showNotifications && !settings.mergedNotificationCenter)
        'notifications': Consumer(
          builder: (context, ref, _) {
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
                  ref
                      .read(desktopNotificationsProvider.notifier)
                      .toggleDoNotDisturb();
                }
              },
              child: BarStatusCell(
                key: notificationsKey,
                ink: ink,
                width: span(
                  showCount && unread > 9
                      ? BarTokens.statusCellWidth + 6
                      : BarTokens.statusCellWidth,
                ),
                onTap: onNotifications,
                onSecondaryTapAt: removeMenu('notifications'),
                secondaryOpen: removeOpen('notifications'),
                tooltip: dnd
                    ? '${context.tr('Notifications')} (${context.tr('Do Not Disturb')})'
                    : context.tr('Notifications'),
                open: openPanel == 'notifications',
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
          },
        ),
      if (settings.showControlCenter)
        'controlcenter': Listener(
          onPointerSignal: (event) {
            if (!settings.barStatusScrollActions ||
                event is! PointerScrollEvent) {
              return;
            }
            final dy = event.scrollDelta.dy;
            if (dy == 0) return;
            final step = settings.statusScrollBrightnessStep;
            _stepPrimaryBrightness(
              ref,
              dy < 0 ? step : -step,
              monitorId: monitorId,
            );
          },
          child: _ControlCentreSlot(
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
                onEditControls: onEditControls ?? onControlCenter,
                onOpenBarSettings: onSettings,
              );
            },
            onVolume: onVolume,
            onVolumeSecondaryTapAt: visibilityMenu(
              'volume',
              current: settings.volumeVisibility,
              apply: (s, mode) => s.withVolumeVisibility(mode),
            ),
          ),
        ),
      if (settings.showSettingsButton)
        'settings': BarStatusCell(
          key: settingsKey,
          ink: ink,
          width: span(BarTokens.statusCellWidth),
          onTap: onSettings,
          onSecondaryTapAt: removeMenu('settings'),
          secondaryOpen: removeOpen('settings'),
          tooltip: context.tr('Menu Bar Settings…'),
          open: openPanel == 'settings',
          child: BarGlyph(
            BarIcons.gear,
            size: BarTokens.statusIconSize,
            color: ink,
          ),
        ),
    };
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
        ? ref.watch(_micProvider)
        : const <String>[];
    final pillActive = settings.partPill != BarPartPill.none;
    final cellGap = pillActive ? (spacing < 4 ? 4.0 : spacing) : spacing;
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final isWindowsCluster =
        style.archetype == KitShellArchetype.windows &&
        horizontal &&
        this.only == null;
    const winClusterIds = <String>{'wifi', 'volume', 'battery'};
    bool touchesKey(String key) =>
        settings.trayShown.contains(key) ||
        settings.trayHidden.contains(key) ||
        settings.trayAlwaysHidden.contains(key) ||
        settings.trayNever.contains(key) ||
        settings.trayOrder.contains(key);
    final winCustomised =
        settings.collapseItems ||
        (settings.trayCollapseBuiltinStatus &&
            (touchesKey('status.wifi') ||
                touchesKey('status.volume') ||
                touchesKey('status.battery')));
    final activeClusterIds = isWindowsCluster && !winCustomised
        ? <String>[
            for (final id in <String>{...settings.statusOrder, ...byId.keys})
              if (winClusterIds.contains(id) &&
                  byId[id] != null &&
                  !omit.contains(id))
                id,
          ]
        : const <String>[];
    final mergeWinCluster = activeClusterIds.length >= 2;

    // Unified SNI + collapsible built-in status partitioning.
    final includeBuiltinInFold =
        this.only == null &&
        settings.trayCollapseBuiltinStatus &&
        !omit.contains('tray');
    final activeSniIds = (settings.showTray && trayVisible)
        ? trayIds
        : const <String>[];
    final sniIdsByKey = <String, List<String>>{};
    final poolKeys = <String>[];
    for (final id in activeSniIds) {
      final key = trayNames.of(id).key;
      final bucket = sniIdsByKey.putIfAbsent(key, () => <String>[]);
      if (bucket.isEmpty) poolKeys.add(key);
      bucket.add(id);
    }

    final collapsibleStatusIds = <String>{};
    if (includeBuiltinInFold) {
      for (final id in <String>{...settings.statusOrder, ...byId.keys}) {
        if (byId[id] == null || omit.contains(id)) continue;
        if (id == 'tray' || id == 'controlcenter') continue;
        if (mergeWinCluster && winClusterIds.contains(id)) continue;
        final key = 'status.$id';
        if (isTrayNonCollapsibleKey(key)) continue;
        collapsibleStatusIds.add(id);
        poolKeys.add(key);
      }
      if (micUsers.isNotEmpty && touchesKey('status.mic')) {
        collapsibleStatusIds.add('mic');
        poolKeys.add('status.mic');
      }
    }

    final part = partitionTrayAndStatusItems(
      effectiveTraySettings,
      poolKeys,
      usageCounts: trayUsage.counts,
    );

    Widget buildMicCell() => BarStatusCell(
      ink: ink,
      width: span(20),
      tooltip: '${context.tr('Microphone in use')}: ${micUsers.join(', ')}',
      child: Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          color: const Color(0xffff9f0a),
          borderRadius: style.disc(7),
        ),
      ),
    );

    final consumedSni = <String, int>{};
    List<TrayFoldEntry> materializeEntries(List<String> keys) {
      final out = <TrayFoldEntry>[];
      for (final rawKey in keys) {
        final key = canonicalTrayItemKey(rawKey);
        final sniList = sniIdsByKey[key];
        if (sniList != null && sniList.isNotEmpty) {
          final start = consumedSni[key] ?? 0;
          for (var i = start; i < sniList.length; i++) {
            final id = sniList[i];
            out.add(
              TrayFoldEntry(
                key: key,
                instanceId: 'sni:$id',
                title: trayNames.of(id).title,
                sniId: id,
                builder: (ctx) => buildTrayIcons(
                  ctx,
                  services: services,
                  settings: settings,
                  ink: ink,
                  itemIds: <String>[id],
                  horizontal: horizontal,
                  crossExtent: crossExtent,
                ),
              ),
            );
          }
          consumedSni[key] = sniList.length;
        } else if (key.startsWith('status.')) {
          final statusId = key.substring('status.'.length);
          if (!collapsibleStatusIds.contains(statusId)) continue;
          final rawWidget = statusId == 'mic' ? buildMicCell() : byId[statusId];
          if (rawWidget == null) continue;
          out.add(
            TrayFoldEntry(
              key: key,
              instanceId: key,
              title: trayStatusDisplayTitle(context, key),
              builder: (_) => _wrapCell(
                id: statusId,
                pill: settings.partPill,
                theme: theme,
                style: style,
                horizontal: horizontal,
                child: rawWidget,
              ),
            ),
          );
        }
      }
      return out;
    }

    final hiddenEntries = materializeEntries(part.hidden);
    final alwaysHiddenEntries = materializeEntries(part.alwaysHidden);
    final shownEntries = materializeEntries(part.shown);

    final foldMode = settings.trayFoldInForce;
    final inBarFoldMode =
        foldMode == BarTrayFold.inline || foldMode == BarTrayFold.hover;
    final popupFoldMode =
        foldMode == BarTrayFold.popover ||
        foldMode == BarTrayFold.floatingBar ||
        foldMode == BarTrayFold.labeledDrawer;

    final hasTrayContent =
        part.hasCollapsed ||
        shownEntries.isNotEmpty ||
        (arrangeMode && (settings.showTray || includeBuiltinInFold)) ||
        (settings.collapseItems &&
            (activeSniIds.isNotEmpty || includeBuiltinInFold));

    if (hasTrayContent && (inBarFoldMode || popupFoldMode)) {
      final foldWidget = TrayFoldBar(
        ink: ink,
        settings: settings,
        hiddenEntries: hiddenEntries,
        alwaysHiddenEntries: alwaysHiddenEntries,
        shownEntries: shownEntries,
        horizontal: horizontal,
        hostEdge: trayEdge,
        crossExtent: crossExtent,
        spacing: cellGap,
        hoverDrawer: foldMode == BarTrayFold.hover,
        popupMode: popupFoldMode,
        popupOpen: openPanel == 'tray',
        popupAnchorKey: trayKey,
        onPopupTap: onTray,
        onOpenSettings: onTraySettings,
      );
      byId['tray'] = includeBuiltinInFold
          ? foldWidget
          : _wrapCell(
              id: 'tray',
              pill: settings.partPill,
              theme: theme,
              style: style,
              horizontal: horizontal,
              child: foldWidget,
            );
    } else if (foldMode == BarTrayFold.controlCenter &&
        (shownEntries.isNotEmpty || arrangeMode)) {
      final foldWidget = TrayFoldBar(
        ink: ink,
        settings: settings,
        hiddenEntries: const <TrayFoldEntry>[],
        alwaysHiddenEntries: const <TrayFoldEntry>[],
        shownEntries: shownEntries,
        horizontal: horizontal,
        hostEdge: trayEdge,
        crossExtent: crossExtent,
        spacing: cellGap,
        showCollapseControls: false,
        onOpenSettings: onTraySettings,
      );
      byId['tray'] = includeBuiltinInFold
          ? foldWidget
          : _wrapCell(
              id: 'tray',
              pill: settings.partPill,
              theme: theme,
              style: style,
              horizontal: horizontal,
              child: foldWidget,
            );
    }

    var winClusterInserted = false;
    final pillCells = <Widget>[
      if (micUsers.isNotEmpty && !collapsibleStatusIds.contains('mic'))
        _wrapCell(
          id: 'mic',
          pill: settings.partPill,
          theme: theme,
          style: style,
          horizontal: horizontal,
          child: buildMicCell(),
        ),
      if (settings.showRecording && recording)
        _wrapCell(
          id: 'recording',
          pill: settings.partPill,
          theme: theme,
          style: style,
          horizontal: horizontal,
          child: BarStatusCell(
            ink: ink,
            width: span(BarTokens.statusCellWidth),
            tooltip: context.tr('Stop Recording'),
            onTap: () => ref.read(screenRecordingProvider.notifier).toggle(),
            child: Container(
              width: 16,
              height: 16,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xffff453a),
                borderRadius: style.disc(16),
              ),
              child: Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: const Color(0xffffffff),
                  borderRadius: BorderRadius.circular(style.corner(1.5)),
                ),
              ),
            ),
          ),
        ),
      for (final id in <String>{...settings.statusOrder, ...byId.keys})
        if (byId[id] != null &&
            !omit.contains(id) &&
            !collapsibleStatusIds.contains(id))
          if (id == 'tray')
            byId['tray']!
          else if (mergeWinCluster && winClusterIds.contains(id))
            if (!winClusterInserted && (winClusterInserted = true))
              _wrapCell(
                id: 'controlcenter',
                pill: settings.partPill,
                theme: theme,
                style: style,
                horizontal: horizontal,
                child: _Win11QuickSettingsCluster(
                  anchorKey: !settings.showControlCenter
                      ? controlCenterKey
                      : null,
                  ink: ink,
                  open: openPanel == 'controlcenter',
                  tooltip: context.tr('Control Centre'),
                  onPrimaryTap: onControlCenter,
                  items: <Widget>[
                    for (final cid in activeClusterIds)
                      GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onSecondaryTapUp: (_) {
                          if (cid == 'wifi') onWifi();
                          if (cid == 'volume') onVolume();
                          if (cid == 'battery') onBattery();
                        },
                        child: AbsorbPointer(
                          absorbing: true,
                          child: byId[cid]!,
                        ),
                      ),
                  ],
                ),
              )
            else
              ...const <Widget>[]
          else
            BarStatusDragSlot(
              id: id,
              horizontal: horizontal,
              awayIsNegative: awayIsNegative,
              modifier: settings.trayDragModifier,
              onReorder: (fromId, toId) {
                if (fromId == toId) return;
                ref.read(barSettingsProvider.notifier).save((cur) {
                  final list = <String>[
                    ...cur.statusOrder,
                    for (final k in byId.keys)
                      if (!cur.statusOrder.contains(k)) k,
                  ];
                  final fromIdx = list.indexOf(fromId);
                  final toIdx = list.indexOf(toId);
                  if (fromIdx < 0 || toIdx < 0 || fromIdx == toIdx) return cur;
                  final moved = list.removeAt(fromIdx);
                  list.insert(toIdx, moved);
                  return cur.copyWith(statusOrder: list);
                });
              },
              onAcceptCcTile: (tileId, beforeStatusId) {
                ref.read(barSettingsProvider.notifier).save((cur) {
                  final visible = <String>[
                    for (final sid in <String>{...cur.statusOrder, ...byId.keys})
                      if (byId[sid] != null &&
                          !omit.contains(sid) &&
                          !collapsibleStatusIds.contains(sid))
                        sid,
                  ];
                  final idx = visible.indexOf(beforeStatusId);
                  return applyCcTileDropToMenuBar(
                    cur,
                    tileId,
                    insertIndex: idx >= 0 ? idx : null,
                    visibleStatusIds: visible,
                  );
                });
              },
              onRemoveFromBar: id == 'controlcenter'
                  ? null
                  : () => ref
                        .read(barSettingsProvider.notifier)
                        .save((cur) => cur.withStatusItemVisible(id, false)),
              child: _wrapCell(
                id: id,
                pill: settings.partPill,
                theme: theme,
                style: style,
                horizontal: horizontal,
                child: byId[id]!,
              ),
            ),
    ];
    final only = this.only;
    if (only != null) {
      final rendered = <Widget>[
        if (byId[only] != null)
          only == 'tray'
              ? byId['tray']!
              : _wrapCell(
                  id: only,
                  pill: settings.partPill,
                  theme: theme,
                  style: style,
                  horizontal: horizontal,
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

    final visibleIds = <String>[
      for (final id in <String>{...settings.statusOrder, ...byId.keys})
        if (byId[id] != null &&
            !omit.contains(id) &&
            !collapsibleStatusIds.contains(id))
          id,
    ];
    final slotKeys = <String, GlobalKey>{
      if (trayKey != null) 'tray': trayKey!,
      if (wifiKey != null) 'wifi': wifiKey!,
      if (bluetoothKey != null) 'bluetooth': bluetoothKey!,
      if (volumeKey != null) 'volume': volumeKey!,
      if (displayKey != null) 'display': displayKey!,
      if (batteryKey != null) 'battery': batteryKey!,
      if (focusKey != null) 'focus': focusKey!,
      if (clipboardKey != null) 'clipboard': clipboardKey!,
      if (notificationsKey != null) 'notifications': notificationsKey!,
      if (controlCenterKey != null) 'controlcenter': controlCenterKey!,
      if (settingsKey != null) 'settings': settingsKey!,
    };

    return BarStatusDropZone(
      monitorId: monitorId,
      horizontal: horizontal,
      cellGap: cellGap,
      visibleIds: visibleIds,
      slotKeys: slotKeys,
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
    );
  }

  static void _stepPrimaryBrightness(
    WidgetRef ref,
    double delta, {
    int? monitorId,
  }) {
    final layout = ref.read(displayLayoutProvider);
    if (layout == null) return;
    var output = layout.mainOutput;
    if (monitorId != null) {
      for (final candidate in layout.outputs) {
        if (candidate.monitorId == monitorId) {
          output = candidate;
          break;
        }
      }
    }
    if (output == null) return;
    final state = ref.read(displayBrightnessProvider);
    final current = state.levels[output.monitorId];
    if (current == null) return;
    final next = (current + delta).clamp(0.05, 1.0).toDouble();
    final controller = ref.read(displayBrightnessProvider.notifier);
    controller.setLevel(output, next);
    controller.commitLevel(output, next);
  }

  static Widget _wrapCell({
    required String id,
    required BarPartPill pill,
    required ShellThemeData theme,
    required KitStyle style,
    required bool horizontal,
    required Widget child,
  }) {
    if (pill == BarPartPill.none) return child;
    // HyprPanel split status modules already render their own two-tone pastel
    // icon cap + live text badge (`HyprSplitBadge`).
    if (pill == BarPartPill.split &&
        horizontal &&
        (id == 'wifi' || id == 'bluetooth' || id == 'volume' || id == 'battery')) {
      return child;
    }
    return barPartPillBox(
      pill: pill,
      theme: theme,
      style: style,
      id: id,
      bodyHeight: BarTokens.height,
      horizontal: horizontal,
      compact: true,
      child: child,
    );
  }
}

/// HyprPanel two-tone split status module:
/// solid vibrant pastel icon cap on the left + dark surface body with live
/// pastel-tinted label on the right.
class HyprSplitBadge extends StatelessWidget {
  const HyprSplitBadge({
    required this.tint,
    required this.icon,
    required this.label,
    required this.onTap,
    required this.tooltip,
    this.onSecondaryTapAt,
    this.open = false,
    this.maxLabelWidth = 72,
    super.key,
  });

  final Color tint;
  final Widget icon;
  final String label;
  final VoidCallback onTap;
  final ValueChanged<Offset>? onSecondaryTapAt;
  final String tooltip;
  final bool open;
  final double maxLabelWidth;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final radius = style.corner(6);
    final bodyBg = open
        ? tint.withValues(alpha: 0.24)
        : theme.colors.surfaceContainerHigh;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Tooltip(
        message: tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          onSecondaryTapUp: onSecondaryTapAt == null
              ? null
              : (details) => onSecondaryTapAt!(details.globalPosition),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: Container(
              height: BarTokens.height - 4,
              decoration: BoxDecoration(
                color: bodyBg,
                borderRadius: BorderRadius.circular(radius),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 24,
                    height: double.infinity,
                    color: tint,
                    alignment: Alignment.center,
                    child: icon,
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxLabelWidth),
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BarType.caption.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: tint,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Windows 11 unified Quick Settings system-tray pill: groups Wi-Fi, Volume,
/// and Battery icons in one hoverable trigger whose primary tap opens Quick
/// Settings while secondary-clicking individual icons opens their popovers.
class _Win11QuickSettingsCluster extends StatelessWidget {
  const _Win11QuickSettingsCluster({
    required this.ink,
    required this.open,
    required this.tooltip,
    required this.onPrimaryTap,
    required this.items,
    this.anchorKey,
  });

  final GlobalKey? anchorKey;
  final Color ink;
  final bool open;
  final String tooltip;
  final VoidCallback onPrimaryTap;
  final List<Widget> items;

  @override
  Widget build(BuildContext context) {
    return BarButton(
      key: anchorKey,
      ink: ink,
      open: open,
      tooltip: tooltip,
      onTap: onPrimaryTap,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(mainAxisSize: MainAxisSize.min, children: items),
    );
  }
}

/// Draws a per-part pill around a bar module or individual status item.
///
/// - `uniform`: neutral surface pill.
/// - `tinted`: derives distinct module hues rotated around the active look's
///   accent color, adapted to dark/light luminance.
/// - `split`: true two-tone badge with an accent-tinted leading stripe/cap and
///   neutral surface body.
Widget barPartPillBox({
  required BarPartPill pill,
  required ShellThemeData theme,
  required KitStyle style,
  required String id,
  required double bodyHeight,
  required bool horizontal,
  required Widget child,
  bool compact = false,
}) {
  if (pill == BarPartPill.none) return child;
  final dark = theme.brightness == Brightness.dark;
  final base = theme.colors.surfaceContainerHigh;
  final radius = switch (pill) {
    BarPartPill.uniform => style.pill(bodyHeight - 4),
    BarPartPill.tinted => style.corner(9),
    BarPartPill.split => style.corner(8),
    BarPartPill.none => 0.0,
  };
  final tint = switch (pill) {
    BarPartPill.tinted => _paletteModuleTint(
      id,
      style.accent(theme),
      dark,
      archetype: style.archetype,
    ),
    BarPartPill.split => _paletteModuleTint(
      id,
      style.accent(theme),
      dark,
      archetype: style.archetype,
    ),
    _ => null,
  };
  final hPad = compact ? (horizontal ? 3.0 : 1.0) : (horizontal ? 6.0 : 2.0);
  final vPad = compact ? (horizontal ? 0.0 : 2.0) : (horizontal ? 0.0 : 4.0);
  final wideSplit =
      id == 'clock' || id == 'app' || id == 'workspaces' || !compact;
  if (pill == BarPartPill.split && tint != null && wideSplit) {
    final bodyColor = base.withValues(alpha: dark ? 0.94 : 0.96);
    return Padding(
      padding: horizontal
          ? const EdgeInsets.symmetric(vertical: 2)
          : const EdgeInsets.symmetric(horizontal: 2),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: bodyColor,
            borderRadius: BorderRadius.circular(radius),
            border: Border(
              left: BorderSide(width: 3.5, color: tint),
              top: BorderSide(
                width: 0.7,
                color: tint.withValues(alpha: dark ? 0.35 : 0.28),
              ),
              right: BorderSide(
                width: 0.7,
                color: tint.withValues(alpha: dark ? 0.35 : 0.28),
              ),
              bottom: BorderSide(
                width: 0.7,
                color: tint.withValues(alpha: dark ? 0.35 : 0.28),
              ),
            ),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
            child: child,
          ),
        ),
      ),
    );
  }
  final fill = tint == null
      ? base.withValues(alpha: dark ? 0.78 : 0.82)
      : Color.alphaBlend(
          tint.withValues(alpha: dark ? 0.24 : 0.16),
          base,
        ).withValues(alpha: dark ? 0.88 : 0.92);
  return Padding(
    padding: horizontal
        ? const EdgeInsets.symmetric(vertical: 2)
        : const EdgeInsets.symmetric(horizontal: 2),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          width: 0.7,
          color: tint == null
              ? theme.colors.hairline.withValues(alpha: dark ? 0.55 : 0.42)
              : tint.withValues(alpha: dark ? 0.42 : 0.34),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
        child: child,
      ),
    ),
  );
}

Color _paletteModuleTint(
  String id,
  Color accent,
  bool dark, {
  KitShellArchetype archetype = KitShellArchetype.denial,
}) {
  if (archetype == KitShellArchetype.hyprpanel) {
    // Exact Catppuccin Mocha / Latte module hues from
    // Catppuccin Mocha / Latte pastel module tokens.
    return switch (id) {
      'system' => dark ? const Color(0xfff9e2af) : const Color(0xffdf8e1d),
      'workspaces' => dark ? const Color(0xffcba6f7) : const Color(0xff8839ef),
      'app' || 'clock' => dark ? const Color(0xfff5c2e7) : const Color(0xffea76cb),
      'wifi' => dark ? const Color(0xffcba6f7) : const Color(0xff8839ef),
      'bluetooth' => dark ? const Color(0xff89dceb) : const Color(0xff04a5e5),
      'volume' => dark ? const Color(0xfff38ba8) : const Color(0xffd20f39),
      'battery' => dark ? const Color(0xfff9e2af) : const Color(0xffdf8e1d),
      'notifications' => dark ? const Color(0xffb4befe) : const Color(0xff7287fd),
      'controlcenter' => dark ? const Color(0xfffab387) : const Color(0xfffe640b),
      'search' => dark ? const Color(0xff94e2d5) : const Color(0xff179299),
      'tray' => dark ? const Color(0xff89b4fa) : const Color(0xff1e66f5),
      _ => dark ? const Color(0xffcba6f7) : const Color(0xff8839ef),
    };
  }
  const offsets = <String, double>{
    'system': 0,
    'workspaces': 28,
    'app': 64,
    'clock': 110,
    'wifi': 168,
    'bluetooth': 205,
    'volume': 248,
    'battery': 132,
    'notifications': 315,
    'controlcenter': 280,
    'tray': 45,
    'keyboard': 190,
    'clipboard': 85,
  };
  final shift = offsets[id] ?? ((id.hashCode.abs() % 6) * 58.0);
  final hsl = HSLColor.fromColor(accent);
  final hue = (hsl.hue + shift) % 360.0;
  final sat = hsl.saturation.clamp(0.45, 0.78).toDouble();
  final light = dark ? 0.68 : 0.44;
  return HSLColor.fromAHSL(1.0, hue, sat, light).toColor();
}

final _micProvider = Provider.autoDispose<List<String>>((ref) {
  void changed() => ref.invalidateSelf();
  micWatch.addListener(changed);
  ref.onDispose(() => micWatch.removeListener(changed));
  return micWatch.value;
});

final _textInputActiveProvider = StreamProvider.autoDispose<DenialTextInputState>(
  (ref) => ref.watch(denialBridgeProvider).textInputStates,
);

String _layoutBadge(String layout, DenialTextInputState? textInput) {
  final clean = layout.trim();
  if (clean.isEmpty) return textInput?.inputMethod == true ? 'IME' : 'KB';
  final short = clean.length <= 3 ? clean : clean.substring(0, 2);
  return short.toUpperCase();
}

final _trayNamesProvider = Provider.autoDispose<Map<String, TrayIdentity>>((
  ref,
) {
  void changed() => ref.invalidateSelf();
  trayNames.addListener(changed);
  ref.onDispose(() => trayNames.removeListener(changed));
  return trayNames.value;
});

final _trayUsageProvider = Provider.autoDispose<Map<String, int>>((ref) {
  void changed() => ref.invalidateSelf();
  trayUsage.addListener(changed);
  ref.onDispose(() => trayUsage.removeListener(changed));
  return trayUsage.counts;
});

final _trayArrangeModeProvider = Provider.autoDispose<bool>((ref) {
  final state = shellSurfaceRuntime.trayState();
  void changed() => ref.invalidateSelf();
  state.addListener(changed);
  ref.onDispose(() => state.removeListener(changed));
  return state.arrangeMode;
});

final _trayTempShownProvider = Provider.autoDispose<Map<String, DateTime>>((
  ref,
) {
  final state = shellSurfaceRuntime.trayState();
  void changed() => ref.invalidateSelf();
  state.addListener(changed);
  ref.onDispose(() => state.removeListener(changed));
  return state.tempShown;
});

/// Wraps an optional numeric/text readout beside a bar widget's icon: when
/// [peek] is `false`, renders [readout] directly; when [peek] is `true`,
/// collapses [readout] at rest and glides it open smoothly on pointer hover.
class BarPeekPill extends StatefulWidget {
  const BarPeekPill({
    required this.peek,
    required this.icon,
    required this.readout,
    this.open = false,
    this.gap = 4,
    super.key,
  });

  final bool peek;
  final bool open;
  final double gap;
  final Widget icon;
  final Widget? readout;

  @override
  State<BarPeekPill> createState() => _BarPeekPillState();
}

class _BarPeekPillState extends State<BarPeekPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final readout = widget.readout;
    if (readout == null) return widget.icon;
    if (!widget.peek) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          widget.icon,
          SizedBox(width: widget.gap),
          readout,
        ],
      );
    }
    final show = _hovered || widget.open;
    final dur = KitMotion.duration(context, KitMotion.enter);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          widget.icon,
          ClipRect(
            child: AnimatedSize(
              duration: dur,
              curve: KitMotion.outCubic,
              alignment: Alignment.centerLeft,
              child: AnimatedOpacity(
                duration: dur,
                curve: KitMotion.outCubic,
                opacity: show ? 1.0 : 0.0,
                child: show
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          SizedBox(width: widget.gap),
                          readout,
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact Caffeine / idle-inhibitor bar module (`BarPart.caffeine`).
///
/// Shows cup/bolt icon plus live remaining countdown when timed, toggles or
/// opens [CaffeinePopover] on tap, and toggles directly on middle-click.
class BarCaffeinePill extends ConsumerWidget {
  const BarCaffeinePill({
    required this.ink,
    this.onTap,
    this.onToggle,
    this.open = false,
    this.peek = false,
    this.horizontal = true,
    this.crossExtent = BarTokens.height,
    this.showCountdown = true,
    super.key,
  });

  final Color ink;
  final VoidCallback? onTap;
  final VoidCallback? onToggle;
  final bool open;
  final bool peek;
  final bool horizontal;
  final double crossExtent;
  final bool showCountdown;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final caffeine = ref.watch(caffeineProvider);
    final active = caffeine.active;
    final countdown = showCountdown && caffeine.isTimed
        ? caffeine.formattedRemaining
        : '';
    final glyphColor = active ? macOrange : ink.withValues(alpha: 0.78);
    final tooltip = active
        ? (countdown.isNotEmpty
              ? '${context.tr('Keep Awake')} ($countdown)'
              : context.tr('Keep Awake'))
        : context.tr('Keep Awake');

    void toggle() {
      if (onToggle != null) {
        onToggle!();
      } else {
        unawaited(ref.read(caffeineProvider.notifier).toggle());
      }
    }

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        if (event.kind == PointerDeviceKind.mouse &&
            (event.buttons & kMiddleMouseButton) != 0) {
          toggle();
        }
      },
      child: countdown.isNotEmpty && horizontal
          ? BarButton(
              ink: ink,
              open: open,
              onTap: onTap ?? toggle,
              tooltip: tooltip,
              padding: const EdgeInsets.symmetric(horizontal: 7),
              child: BarPeekPill(
                peek: peek,
                open: open,
                icon: BarGlyph(
                  active ? BarIcons.boltFill : BarIcons.bolt,
                  size: BarTokens.statusIconSize - 1,
                  color: glyphColor,
                ),
                readout: Text(
                  countdown,
                  style: BarType.caption.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: active ? macOrange : ink,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ),
            )
          : BarStatusCell(
              ink: ink,
              width: horizontal ? BarTokens.statusCellWidth : crossExtent,
              open: open,
              onTap: onTap ?? toggle,
              tooltip: tooltip,
              child: BarGlyph(
                active ? BarIcons.boltFill : BarIcons.bolt,
                size: BarTokens.statusIconSize,
                color: glyphColor,
              ),
            ),
    );
  }
}

/// Compact system vitals bar pill (`BarPart.vitals`) displaying configured
/// metrics (`cpu`, `ram`, `gpu`, `temp`, `net`) with optional icons.
class BarVitalsPill extends ConsumerWidget {
  const BarVitalsPill({
    required this.services,
    required this.settings,
    required this.ink,
    this.onTap,
    this.open = false,
    this.horizontal = true,
    this.crossExtent = BarTokens.height,
    this.metrics,
    this.showIcons,
    super.key,
  });

  final ShellServices services;
  final BarSettings settings;
  final Color ink;
  final VoidCallback? onTap;
  final bool open;
  final bool horizontal;
  final double crossExtent;
  final List<String>? metrics;
  final bool? showIcons;

  static String _compactRate(double bytesPerSec) {
    final v = bytesPerSec < 0 ? 0.0 : bytesPerSec;
    if (v < 1024) return '${v.round()}B';
    if (v < 1024 * 1024) return '${(v / 1024).round()}K';
    return '${(v / (1024 * 1024)).toStringAsFixed(1)}M';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeMetrics = (metrics == null || metrics!.isEmpty)
        ? settings.vitalsMetrics
        : metrics!;
    final icons = showIcons ?? settings.vitalsShowIcons;
    final telemetry = ref.watch(systemTelemetryProvider);
    final cpuSeries = activeMetrics.contains('cpu')
        ? ref.watch(services.cpu)
        : null;
    final gpus = activeMetrics.contains('gpu')
        ? ref.watch(services.gpus)
        : const <GpuLoad>[];

    final cpuLoad = telemetry.cpuUsage ?? cpuSeries?.current;
    final tempC = telemetry.temperatureC ?? cpuSeries?.temperatureC;
    final memRatio = telemetry.memory.ramTotalBytes > 0
        ? telemetry.memory.ramUsageRatio
        : null;
    final gpuLoad = gpus.isNotEmpty ? gpus.first.series.current : null;

    final segments = <(IconData, String, Color?)>[];
    for (final metric in activeMetrics) {
      switch (metric) {
        case 'cpu':
          segments.add((
            BarIcons.cpu,
            cpuLoad == null ? '--' : '${(cpuLoad * 100).round()}%',
            (cpuLoad ?? 0) > 0.85 ? macRed : null,
          ));
        case 'ram':
          segments.add((
            BarIcons.rectangleStack,
            memRatio == null ? '--' : '${(memRatio * 100).round()}%',
            (memRatio ?? 0) > 0.9 ? macOrange : null,
          ));
        case 'gpu':
          if (gpus.isNotEmpty) {
            segments.add((
              BarIcons.display,
              gpuLoad == null ? '--' : '${(gpuLoad * 100).round()}%',
              (gpuLoad ?? 0) > 0.85 ? macOrange : null,
            ));
          }
        case 'temp':
          segments.add((
            BarIcons.sunMax,
            tempC == null ? '--' : '${tempC.round()}°',
            (tempC ?? 0) > 80 ? macRed : null,
          ));
        case 'net':
          segments.add((
            BarIcons.arrowDown,
            '↓${_compactRate(telemetry.totalRxBytesPerSec)}',
            null,
          ));
      }
    }
    if (segments.isEmpty) {
      segments.add((
        BarIcons.cpu,
        cpuLoad == null ? '--' : '${(cpuLoad * 100).round()}%',
        null,
      ));
    }

    if (!horizontal) {
      final first = segments.first;
      return BarStatusCell(
        ink: ink,
        width: crossExtent,
        open: open,
        onTap: onTap,
        tooltip: context.tr('System Vitals'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icons)
              BarGlyph(first.$1, size: 12, color: first.$3 ?? ink),
            Text(
              first.$2,
              maxLines: 1,
              style: BarType.caption.copyWith(
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
                color: first.$3 ?? ink,
                fontFeatures: const <FontFeature>[
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final peek = settings.widgetPeek;
    final readoutRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var i = 0; i < segments.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: 7),
          if (icons && (!peek || i > 0)) ...<Widget>[
            BarGlyph(
              segments[i].$1,
              size: 12,
              color: segments[i].$3 ?? ink.withValues(alpha: 0.82),
            ),
            const SizedBox(width: 3),
          ],
          Text(
            segments[i].$2,
            style: BarType.caption.copyWith(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: segments[i].$3 ?? ink,
              fontFeatures: const <FontFeature>[
                FontFeature.tabularFigures(),
              ],
            ),
          ),
        ],
      ],
    );
    return BarButton(
      ink: ink,
      open: open,
      onTap: onTap,
      tooltip: context.tr('System Vitals'),
      padding: const EdgeInsets.symmetric(horizontal: 7),
      child: peek
          ? BarPeekPill(
              peek: true,
              open: open,
              gap: 3,
              icon: BarGlyph(
                segments.first.$1,
                size: 12,
                color: segments.first.$3 ?? ink.withValues(alpha: 0.82),
              ),
              readout: readoutRow,
            )
          : readoutRow,
    );
  }
}

/// Compact MPRIS media track pill (`BarPart.media`) with click play/pause,
/// middle-click next track, and optional scroll previous/next track.
class BarMediaPill extends ConsumerStatefulWidget {
  const BarMediaPill({
    required this.services,
    required this.ink,
    this.onTap,
    this.open = false,
    this.secondaryOpen = false,
    this.visibility = BarStatusVisibility.always,
    this.peek = false,
    this.horizontal = true,
    this.crossExtent = BarTokens.height,
    this.maxWidth = 170,
    this.showArtist = false,
    this.scrollSeek = true,
    super.key,
  });

  final ShellServices services;
  final Color ink;
  final VoidCallback? onTap;
  final bool open;
  final bool secondaryOpen;
  final BarStatusVisibility visibility;
  final bool peek;
  final bool horizontal;
  final double crossExtent;
  final double maxWidth;
  final bool showArtist;
  final bool scrollSeek;

  @override
  ConsumerState<BarMediaPill> createState() => _BarMediaPillState();
}

class _BarMediaPillState extends ConsumerState<BarMediaPill> {
  DateTime _lastScroll = DateTime(0);

  @override
  Widget build(BuildContext context) {
    if (widget.visibility == BarStatusVisibility.never) {
      return const SizedBox.shrink();
    }
    final playback = ref.watch(widget.services.media).value;
    final commands = ref.watch(widget.services.mediaCommands);
    final hasTrack = playback != null && playback.title.isNotEmpty;
    if (widget.visibility == BarStatusVisibility.whenActive &&
        !hasTrack &&
        !widget.open) {
      return const SizedBox.shrink();
    }
    final playing = playback?.playing ?? false;
    final ink = widget.ink;

    void openMediaVisibilityMenu(Offset globalPos) {
      showStatusVisibilityContextMenu(
        ref: ref,
        panelId: 'status-item-menu:media',
        at: globalPos,
        vertical: !widget.horizontal,
        current: widget.visibility,
        onSelect: (mode) => ref
            .read(barSettingsProvider.notifier)
            .save((s) => s.withMediaVisibility(mode)),
      );
    }

    final label = !hasTrack
        ? ''
        : (widget.showArtist && playback.artistLabel.isNotEmpty
              ? '${playback.title} · ${playback.artistLabel}'
              : playback.title);

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        if (event.kind == PointerDeviceKind.mouse &&
            (event.buttons & kMiddleMouseButton) != 0 &&
            (playback?.canGoNext ?? false)) {
          unawaited(commands.next());
        }
      },
      onPointerSignal: (event) {
        if (!widget.scrollSeek || event is! PointerScrollEvent || !hasTrack) {
          return;
        }
        final dy = event.scrollDelta.dy;
        if (dy == 0) return;
        final now = DateTime.now();
        if (now.difference(_lastScroll) < const Duration(milliseconds: 350)) {
          return;
        }
        _lastScroll = now;
        if (dy < 0 && playback.canGoPrevious) {
          unawaited(commands.previous());
        } else if (dy > 0 && playback.canGoNext) {
          unawaited(commands.next());
        }
      },
      child: !hasTrack || !widget.horizontal
          ? BarStatusCell(
              ink: ink,
              width: widget.horizontal
                  ? BarTokens.statusCellWidth
                  : widget.crossExtent,
              open: widget.open,
              secondaryOpen: widget.secondaryOpen,
              onTap: widget.onTap ?? () => unawaited(commands.playPause()),
              onSecondaryTapAt: openMediaVisibilityMenu,
              tooltip: hasTrack ? label : context.tr('Media'),
              child: AnimatedPlayPauseGlyph(
                playing: playing,
                size: BarTokens.statusIconSize - 1,
                color: hasTrack ? ink : ink.withValues(alpha: 0.45),
              ),
            )
          : BarButton(
              ink: ink,
              open: widget.open,
              secondaryOpen: widget.secondaryOpen,
              onTap: widget.onTap ?? () => unawaited(commands.playPause()),
              onSecondaryTapAt: openMediaVisibilityMenu,
              tooltip: label,
              padding: const EdgeInsets.symmetric(horizontal: 7),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: widget.maxWidth),
                child: BarPeekPill(
                  peek: widget.peek,
                  open: widget.open,
                  gap: 5,
                  icon: AnimatedPlayPauseGlyph(
                    playing: playing,
                    size: 12.5,
                    color: ink,
                  ),
                  readout: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: (widget.maxWidth - 28).clamp(40.0, 400.0),
                    ),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.caption.copyWith(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

/// Compact clipboard history bar pill (`BarPart.clipboard`) displaying an
/// optional entry count badge and opening [ClipboardRichPopover].
class BarClipboardPill extends ConsumerWidget {
  const BarClipboardPill({
    required this.ink,
    this.onTap,
    this.open = false,
    this.peek = false,
    this.horizontal = true,
    this.crossExtent = BarTokens.height,
    this.showCount = true,
    super.key,
  });

  final Color ink;
  final VoidCallback? onTap;
  final bool open;
  final bool peek;
  final bool horizontal;
  final double crossExtent;
  final bool showCount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(barClipboardProvider);
    final count = state.entries.length;
    final paused = state.paused;
    final glyphColor = paused ? ink.withValues(alpha: 0.55) : ink;

    if (showCount && count > 0 && horizontal) {
      return BarButton(
        ink: ink,
        open: open,
        onTap: onTap,
        tooltip: paused
            ? '${context.tr('Clipboard History')} (${context.tr('Paused')})'
            : context.tr('Clipboard History'),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: BarPeekPill(
          peek: peek,
          open: open,
          icon: BarGlyph(
            BarIcons.clipboard,
            size: BarTokens.statusIconSize - 1,
            color: glyphColor,
          ),
          readout: Text(
            '$count',
            style: BarType.caption.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: glyphColor,
              fontFeatures: const <FontFeature>[
                FontFeature.tabularFigures(),
              ],
            ),
          ),
        ),
      );
    }

    return BarStatusCell(
      ink: ink,
      width: horizontal ? BarTokens.statusCellWidth : crossExtent,
      open: open,
      onTap: onTap,
      tooltip: context.tr('Clipboard History'),
      child: BarGlyph(
        BarIcons.clipboard,
        size: BarTokens.statusIconSize - 1,
        color: glyphColor,
      ),
    );
  }
}

/// Dedicated microphone & screen-recording privacy indicator pill
/// (`BarPart.privacy`).
class BarPrivacyPill extends ConsumerWidget {
  const BarPrivacyPill({
    required this.ink,
    this.alwaysShow = false,
    this.onTap,
    this.horizontal = true,
    this.crossExtent = BarTokens.height,
    super.key,
  });

  final Color ink;
  final bool alwaysShow;
  final VoidCallback? onTap;
  final bool horizontal;
  final double crossExtent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!micWatch.wanted) {
      scheduleMicrotask(() => micWatch.setRunning(true));
    }
    final micUsers = ref.watch(_micProvider);
    final recording = ref.watch(
      screenRecordingProvider.select((state) => state.recording),
    );
    final micActive = micUsers.isNotEmpty;
    if (!micActive && !recording && !alwaysShow) {
      return const SizedBox.shrink();
    }

    final style = KitStyle.of(context);
    final tooltipParts = <String>[
      if (micActive)
        '${context.tr('Microphone in use')}: ${micUsers.join(', ')}',
      if (recording) context.tr('Screen recording active'),
    ];
    final tooltip = tooltipParts.isEmpty
        ? context.tr('Privacy')
        : tooltipParts.join(' · ');

    return BarStatusCell(
      ink: ink,
      width: horizontal ? (micActive && recording ? 28 : 20) : crossExtent,
      onTap: onTap ??
          (recording
              ? () => ref.read(screenRecordingProvider.notifier).toggle()
              : null),
      tooltip: tooltip,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          if (micActive)
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: macOrange,
                borderRadius: style.disc(7),
              ),
            ),
          if (micActive && recording) const SizedBox(width: 4),
          if (recording)
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: macRed,
                borderRadius: style.disc(7),
              ),
            ),
          if (!micActive && !recording)
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: ink.withValues(alpha: 0.25),
                borderRadius: style.disc(6),
              ),
            ),
        ],
      ),
    );
  }
}

enum _CcMorphMode { none, volume, brightness }

/// Control Centre menu bar slot that smoothly morphs into the live Sound glyph
/// during volume adjustments (when Sound is `Show When Active`) and into the
/// live Display glyph during brightness adjustments (when the Dynamic Island is
/// off), matching macOS Tahoe with zero icon shift.
class _ControlCentreSlot extends ConsumerStatefulWidget {
  const _ControlCentreSlot({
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
    required this.onControlCenter,
    required this.onControlCenterSecondaryTapAt,
    required this.onVolume,
    required this.onVolumeSecondaryTapAt,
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
  final VoidCallback onControlCenter;
  final ValueChanged<Offset> onControlCenterSecondaryTapAt;
  final VoidCallback onVolume;
  final ValueChanged<Offset> onVolumeSecondaryTapAt;

  @override
  ConsumerState<_ControlCentreSlot> createState() => _ControlCentreSlotState();
}

class _ControlCentreSlotState extends ConsumerState<_ControlCentreSlot> {
  final DateTime _born = DateTime.now();
  late final IslandLevelGate _volumeGate = IslandLevelGate(
    born: _born,
    startup: const Duration(seconds: 2),
  );
  late final IslandLevelGate _brightnessGate = IslandLevelGate(
    born: _born,
    startup: const Duration(seconds: 2),
  );
  bool? _lastAudioMuted;
  _CcMorphMode _morph = _CcMorphMode.none;
  Timer? _pulseTimer;
  BarHudKind? _lastActiveHud;

  void _onHudActiveChanged() {
    final cur = BarHudHost.activeKind.value;
    // When the HUD begins dissolving (activeKind transitions non-null -> null),
    // release the local `_morph` hold immediately so the pill wash extinguishes
    // in lockstep with the HUD while `BarHudHost.morphKind` holds the morphed
    // icon until the HUD finishes dissolving.
    if (_lastActiveHud != null && cur == null && _morph != _CcMorphMode.none) {
      _pulseTimer?.cancel();
      if (mounted) setState(() => _morph = _CcMorphMode.none);
    }
    _lastActiveHud = cur;
  }

  @override
  void initState() {
    super.initState();
    _lastActiveHud = BarHudHost.activeKind.value;
    BarHudHost.activeKind.addListener(_onHudActiveChanged);
  }

  void _triggerPulse(_CcMorphMode mode) {
    if (!mounted) return;
    _pulseTimer?.cancel();
    if (_morph != mode) setState(() => _morph = mode);
    final holdMs = widget.settings.islandHudHoldMs.clamp(1600, 4000);
    _pulseTimer = Timer(Duration(milliseconds: holdMs), () {
      if (mounted && _morph != _CcMorphMode.none) {
        setState(() => _morph = _CcMorphMode.none);
      }
    });
  }

  @override
  void didUpdateWidget(_ControlCentreSlot old) {
    super.didUpdateWidget(old);
    if (!widget.morphVolume && _morph == _CcMorphMode.volume) {
      _pulseTimer?.cancel();
      _morph = _CcMorphMode.none;
    }
    if (!widget.morphBrightness && _morph == _CcMorphMode.brightness) {
      _pulseTimer?.cancel();
      _morph = _CcMorphMode.none;
    }
  }

  @override
  void dispose() {
    BarHudHost.activeKind.removeListener(_onHudActiveChanged);
    _pulseTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    ref.listen<bool>(widget.services.volumeAvailable, (_, next) {
      if (!next) _volumeGate.feed(null, now);
    });
    ref.listen<double>(widget.services.volume, (prev, next) {
      if (!ref.read(widget.services.volumeAvailable)) {
        _volumeGate.feed(null, DateTime.now());
        return;
      }
      final changed = _volumeGate.feed(next, DateTime.now(), from: prev);
      if (changed && widget.morphVolume) {
        _triggerPulse(_CcMorphMode.volume);
      }
    });
    ref.listen<AsyncValue<AudioLevelState>>(audioLevelStateProvider, (
      _,
      nextAsync,
    ) {
      final state = nextAsync.value;
      if (state == null) return;
      final prevMuted = _lastAudioMuted;
      _lastAudioMuted = state.muted;
      if (state.completesRead) return;
      final mutedChanged = prevMuted != null && prevMuted != state.muted;
      if ((state.fromKey || mutedChanged) && widget.morphVolume) {
        _triggerPulse(_CcMorphMode.volume);
      }
    });
    final monId = widget.monitorId;
    if (monId != null) {
      ref.listen<({double? level, bool loading})>(
        displayBrightnessProvider.select(
          (state) => (
            level: state.levels[monId],
            loading: state.loading.contains(monId),
          ),
        ),
        (prev, next) {
          final changed = _brightnessGate.feed(
            next.level,
            DateTime.now(),
            from: prev == null || prev.loading ? null : prev.level,
            loading: next.loading,
          );
          if (changed && next.level != null && widget.morphBrightness) {
            _triggerPulse(_CcMorphMode.brightness);
          }
        },
      );
    }

    return ValueListenableBuilder<BarHudKind?>(
      valueListenable: BarHudHost.morphKind,
      builder: (context, morphHud, _) => ValueListenableBuilder<BarHudKind?>(
        valueListenable: BarHudHost.activeKind,
        builder: (context, litHud, _) => ValueListenableBuilder<BarHudSnapshot?>(
          valueListenable: BarHudHost.snapshot,
          builder: (context, hudSnap, _) {
            final showVolume =
                widget.morphVolume &&
                (_morph == _CcMorphMode.volume ||
                    widget.volumeOpen ||
                    morphHud == BarHudKind.volume);
            final showBrightness =
                !showVolume &&
                widget.morphBrightness &&
                (_morph == _CcMorphMode.brightness ||
                    morphHud == BarHudKind.brightness);
            final volume = showVolume ? ref.watch(widget.services.volume) : 0.0;
            final hwMuted = showVolume
                ? ref.watch(
                    audioLevelStateProvider.select(
                      (s) => s.value?.muted ?? false,
                    ),
                  )
                : false;
            final useHudSnap =
                showVolume &&
                morphHud == BarHudKind.volume &&
                hudSnap?.kind == BarHudKind.volume &&
                hudSnap?.level != null;
            final effectiveVol = useHudSnap
                ? hudSnap!.level!
                : (hwMuted ? 0.0 : volume);
            final effectiveMuted = useHudSnap
                ? hudSnap!.muted
                : (hwMuted || volume <= 0.001);
            final audible = showVolume
                ? ref.watch(widget.services.volumeAvailable)
                : true;
            final headphones = showVolume
                ? ref.watch(
                    audioDevicesProvider.select((state) {
                      final active = state.activeDevice;
                      return active != null &&
                          outputDeviceIcon(active) == BarIcons.headphones;
                    }),
                  )
                : false;
            final tooltip = showVolume
                ? (audible
                      ? '${context.tr('Sound')} ${(effectiveVol * 100).round()}%'
                      : '${context.tr('Sound')}: ${context.tr('Unavailable')}')
                : showBrightness
                ? context.tr('Display')
                : context.tr('Control Centre');

            final visual = showVolume
                ? ControlCentreVisual.volume
                : showBrightness
                ? ControlCentreVisual.brightness
                : ControlCentreVisual.controlCentre;

            // Pill wash lights up while the HUD is active (`litHud`) and turns
            // off right as the HUD starts dissolving, while `visual` stays
            // morphed until dissolution finishes — matching macOS 26 Tahoe.
            final lit =
                widget.controlCenterOpen ||
                widget.volumeOpen ||
                (widget.morphVolume &&
                    (_morph == _CcMorphMode.volume ||
                        litHud == BarHudKind.volume)) ||
                (widget.morphBrightness &&
                    (_morph == _CcMorphMode.brightness ||
                        litHud == BarHudKind.brightness));

            final brightnessLevel = showBrightness
                ? (morphHud == BarHudKind.brightness &&
                          hudSnap?.kind == BarHudKind.brightness &&
                          hudSnap?.level != null
                      ? hudSnap!.level!
                      : (monId != null
                            ? (ref.watch(
                                    displayBrightnessProvider.select(
                                      (s) => s.levels[monId],
                                    ),
                                  ) ??
                                  0.75)
                            : 0.75))
                : 0.75;

            return BarStatusCell(
              key: widget.controlCenterKey,
              ink: widget.ink,
              width: widget.width,
              onTap: showVolume ? widget.onVolume : widget.onControlCenter,
              onSecondaryTapAt: showVolume
                  ? widget.onVolumeSecondaryTapAt
                  : widget.onControlCenterSecondaryTapAt,
              open: lit,
              secondaryOpen: showVolume
                  ? widget.volumeSecondaryOpen
                  : widget.controlCenterSecondaryOpen,
              tooltip: tooltip,
              child: Center(
                child: ControlCentreMorphIcon(
                  visual: visual,
                  volume: effectiveVol,
                  muted: effectiveMuted,
                  headphones: headphones,
                  audible: audible,
                  ink: widget.ink,
                  glyphSize: BarTokens.statusGlyphSize,
                  iconSize: BarTokens.statusIconSize,
                  brightnessLevel: brightnessLevel,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Standalone transient Sound icon used when Sound is `Show When Active` while
/// the Control Centre icon itself is hidden from the menu bar.
class _TransientVolumeCell extends ConsumerStatefulWidget {
  const _TransientVolumeCell({
    required this.services,
    required this.settings,
    required this.ink,
    required this.width,
    required this.volumeKey,
    required this.open,
    required this.secondaryOpen,
    required this.onTap,
    required this.onSecondaryTapAt,
  });

  final ShellServices services;
  final BarSettings settings;
  final Color ink;
  final double width;
  final GlobalKey? volumeKey;
  final bool open;
  final bool secondaryOpen;
  final VoidCallback onTap;
  final ValueChanged<Offset> onSecondaryTapAt;

  @override
  ConsumerState<_TransientVolumeCell> createState() =>
      _TransientVolumeCellState();
}

class _TransientVolumeCellState extends ConsumerState<_TransientVolumeCell> {
  bool _pulse = false;
  bool? _lastMuted;
  Timer? _timer;

  void _trigger() {
    if (!mounted) return;
    _timer?.cancel();
    if (!_pulse) setState(() => _pulse = true);
    final holdMs = widget.settings.islandHudHoldMs.clamp(1600, 4000);
    _timer = Timer(Duration(milliseconds: holdMs), () {
      if (mounted && _pulse) setState(() => _pulse = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<double>(widget.services.volume, (prev, next) {
      if (prev != null && (next - prev).abs() > 0.0005) {
        _trigger();
      }
    });
    ref.listen<AsyncValue<AudioLevelState>>(audioLevelStateProvider, (
      _,
      nextAsync,
    ) {
      final state = nextAsync.value;
      if (state == null) return;
      final prevMuted = _lastMuted;
      _lastMuted = state.muted;
      if (state.completesRead) return;
      final mutedChanged = prevMuted != null && prevMuted != state.muted;
      if (state.fromKey || mutedChanged) _trigger();
    });
    final active = _pulse || widget.open;
    if (!active) return const SizedBox.shrink();
    final volume = ref.watch(widget.services.volume);
    final hwMuted = ref.watch(
      audioLevelStateProvider.select((s) => s.value?.muted ?? false),
    );
    final effectiveVol = hwMuted ? 0.0 : volume;
    final audible = ref.watch(widget.services.volumeAvailable);
    final headphones = ref.watch(
      audioDevicesProvider.select((state) {
        final dev = state.activeDevice;
        return dev != null && outputDeviceIcon(dev) == BarIcons.headphones;
      }),
    );
    return BarStatusCell(
      key: widget.volumeKey,
      ink: widget.ink,
      width: widget.width,
      onTap: widget.onTap,
      onSecondaryTapAt: widget.onSecondaryTapAt,
      open: widget.open,
      secondaryOpen: widget.secondaryOpen,
      tooltip: audible
          ? '${context.tr('Sound')} ${(effectiveVol * 100).round()}%'
          : '${context.tr('Sound')}: ${context.tr('Unavailable')}',
      child: headphones
          ? BarGlyph(
              BarIcons.headphones,
              size: BarTokens.statusIconSize,
              color: audible ? widget.ink : widget.ink.withValues(alpha: 0.45),
            )
          : AnimatedVolumeGlyph(
              volume: effectiveVol,
              muted: hwMuted || effectiveVol <= 0.001,
              size: BarTokens.statusIconSize,
              color: audible ? widget.ink : widget.ink.withValues(alpha: 0.45),
            ),
    );
  }
}
