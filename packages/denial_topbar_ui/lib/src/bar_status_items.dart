import 'package:denial_design/kit_glyphs.dart'
    show AnimatedVolumeGlyph, WifiGlyph;
import 'package:denial_design/kit_icons.dart' show BarGlyph, BarIcons;
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_services/night_light.dart';
import 'package:denial_services/signal.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_hud.dart' show BarHudHost, BarHudKind, BarHudSnapshot;
import 'bar_menu.dart';
import 'bar_preferences.dart';
import 'bar_settings.dart';
import 'bar_status_cc_slot.dart';
import 'bar_status_cell.dart';
import 'bar_status_menus.dart';
import 'bar_tokens.dart';
import 'island/island_parts.dart' show BatteryGlyph;
import 'l10n.dart';
import 'panels/popovers.dart' show audioLevelStateProvider, outputDeviceIcon;

/// Returns a secondary-click handler offering "Remove" for binary status items.
ValueChanged<Offset> barStatusRemoveMenu(
  WidgetRef ref, {
  required String id,
  required bool foldOwnsShiftMenu,
  required bool horizontal,
}) => (Offset globalPos) {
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

/// Returns a secondary-click handler offering 3-way visibility modes.
ValueChanged<Offset> barStatusVisibilityMenu(
  WidgetRef ref, {
  required String id,
  required bool foldOwnsShiftMenu,
  required bool horizontal,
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
    onSelect: (mode) =>
        ref.read(barSettingsProvider.notifier).save((s) => apply(s, mode)),
  );
};

/// Menu bar Wi-Fi status item.
class BarWifiStatusItem extends ConsumerWidget {
  const BarWifiStatusItem({
    required this.services,
    required this.ink,
    required this.width,
    required this.open,
    required this.secondaryOpen,
    required this.splitBadge,
    required this.splitTint,
    required this.dark,
    required this.onTap,
    required this.onSecondaryTapAt,
    this.anchorKey,
    super.key,
  });

  final ShellServices services;
  final Color ink;
  final double width;
  final GlobalKey? anchorKey;
  final bool open;
  final bool secondaryOpen;
  final bool splitBadge;
  final Color splitTint;
  final bool dark;
  final VoidCallback onTap;
  final ValueChanged<Offset> onSecondaryTapAt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wifi = ref.watch(services.connectedWifi);
    if (splitBadge) {
      return HyprSplitBadge(
        key: anchorKey,
        tint: splitTint,
        label: wifi?.ssid ?? context.tr('Off'),
        tooltip: wifi?.ssid ?? 'Wi-Fi',
        open: open,
        onTap: onTap,
        onSecondaryTapAt: onSecondaryTapAt,
        icon: BarGlyph(
          wifi == null ? BarIcons.wifiSlash : BarIcons.wifi,
          size: 13,
          color: dark ? const Color(0xff1e1e2e) : const Color(0xffffffff),
        ),
      );
    }
    return BarStatusCell(
      key: anchorKey,
      ink: ink,
      width: width,
      onTap: onTap,
      onSecondaryTapAt: onSecondaryTapAt,
      secondaryOpen: secondaryOpen,
      tooltip: wifi?.ssid ?? 'Wi-Fi',
      open: open,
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
  }
}

/// Menu bar Bluetooth status item.
class BarBluetoothStatusItem extends ConsumerWidget {
  const BarBluetoothStatusItem({
    required this.ink,
    required this.width,
    required this.open,
    required this.secondaryOpen,
    required this.splitBadge,
    required this.splitTint,
    required this.dark,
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
  final bool splitBadge;
  final Color splitTint;
  final bool dark;
  final VoidCallback onTap;
  final ValueChanged<Offset> onSecondaryTapAt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final powered = ref.watch(
      bluetoothProvider.select((state) => state.powered),
    );
    if (splitBadge) {
      return HyprSplitBadge(
        key: anchorKey,
        tint: splitTint,
        label: context.tr(powered ? 'On' : 'Off'),
        tooltip: context.tr('Bluetooth'),
        open: open,
        onTap: onTap,
        onSecondaryTapAt: onSecondaryTapAt,
        icon: BarGlyph(
          BarIcons.bluetooth,
          size: 13,
          color: dark ? const Color(0xff1e1e2e) : const Color(0xffffffff),
        ),
      );
    }
    return BarStatusCell(
      key: anchorKey,
      ink: ink,
      width: width,
      onTap: onTap,
      onSecondaryTapAt: onSecondaryTapAt,
      secondaryOpen: secondaryOpen,
      tooltip: context.tr('Bluetooth'),
      open: open,
      child: BarGlyph(
        BarIcons.bluetooth,
        size: BarTokens.statusIconSize,
        color: ink.withValues(alpha: powered ? 1 : 0.45),
      ),
    );
  }
}

/// Menu bar Sound / Volume status item (including transient whenActive mode).
class BarVolumeStatusItem extends ConsumerWidget {
  const BarVolumeStatusItem({
    required this.services,
    required this.settings,
    required this.ink,
    required this.width,
    required this.open,
    required this.secondaryOpen,
    required this.transientStandalone,
    required this.splitBadge,
    required this.splitTint,
    required this.dark,
    required this.onTap,
    required this.onSecondaryTapAt,
    this.anchorKey,
    super.key,
  });

  final ShellServices services;
  final BarSettings settings;
  final Color ink;
  final double width;
  final GlobalKey? anchorKey;
  final bool open;
  final bool secondaryOpen;
  final bool transientStandalone;
  final bool splitBadge;
  final Color splitTint;
  final bool dark;
  final VoidCallback onTap;
  final ValueChanged<Offset> onSecondaryTapAt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (transientStandalone) {
      return BarTransientVolumeCell(
        services: services,
        settings: settings,
        ink: ink,
        width: width,
        volumeKey: anchorKey,
        open: open,
        secondaryOpen: secondaryOpen,
        onTap: onTap,
        onSecondaryTapAt: onSecondaryTapAt,
      );
    }

    final volume = ref.watch(services.volume);
    final audible = ref.watch(services.volumeAvailable);
    final hwMuted = ref.watch(
      audioLevelStateProvider.select((s) => s.value?.muted ?? false),
    );
    final effectiveVol = hwMuted ? 0.0 : volume;
    final headphones = ref.watch(
      audioDevicesProvider.select((state) {
        final active = state.activeDevice;
        return active != null && outputDeviceIcon(active) == BarIcons.headphones;
      }),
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
      child: splitBadge
          ? HyprSplitBadge(
              key: anchorKey,
              tint: splitTint,
              label: audible ? '${(volume * 100).round()}%' : '--',
              tooltip: audible
                  ? '${context.tr('Sound')} ${(volume * 100).round()}%'
                  : '${context.tr('Sound')}: ${context.tr('Unavailable')}',
              open: open,
              onTap: onTap,
              onSecondaryTapAt: onSecondaryTapAt,
              icon: BarGlyph(
                headphones
                    ? BarIcons.headphones
                    : volume <= 0.001
                    ? BarIcons.speakerSlashFill
                    : (volume < 0.34
                          ? BarIcons.volumeDown
                          : BarIcons.volumeUp),
                size: 13,
                color: dark ? const Color(0xff1e1e2e) : const Color(0xffffffff),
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
                        key: anchorKey,
                        ink: ink,
                        width: width,
                        onTap: onTap,
                        onSecondaryTapAt: onSecondaryTapAt,
                        secondaryOpen: secondaryOpen,
                        tooltip: audible
                            ? '${context.tr('Sound')} ${(shownVol * 100).round()}%'
                            : '${context.tr('Sound')}: ${context.tr('Unavailable')}',
                        open: open || hudKind == BarHudKind.volume,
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
  }
}

/// Menu bar Battery status item with scroll brightness adjustment.
class BarBatteryStatusItem extends ConsumerWidget {
  const BarBatteryStatusItem({
    required this.services,
    required this.settings,
    required this.ink,
    required this.width,
    required this.percent,
    required this.monitorId,
    required this.open,
    required this.secondaryOpen,
    required this.splitBadge,
    required this.splitTint,
    required this.dark,
    required this.onTap,
    required this.onSecondaryTapAt,
    this.anchorKey,
    super.key,
  });

  final ShellServices services;
  final BarSettings settings;
  final Color ink;
  final double width;
  final bool percent;
  final int? monitorId;
  final GlobalKey? anchorKey;
  final bool open;
  final bool secondaryOpen;
  final bool splitBadge;
  final Color splitTint;
  final bool dark;
  final VoidCallback onTap;
  final ValueChanged<Offset> onSecondaryTapAt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final battery = ref.watch(services.battery);
    final plugged = ref.watch(
      upowerProvider.select((state) => state.snapshot?.onBattery == false),
    );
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
      child: splitBadge
          ? HyprSplitBadge(
              key: anchorKey,
              tint: splitTint,
              label: '${battery.capacity ?? 0}%',
              tooltip: '${context.tr('Battery')} ${battery.capacity ?? 0}%',
              open: open,
              onTap: onTap,
              onSecondaryTapAt: onSecondaryTapAt,
              icon: BarGlyph(
                (battery.charging || battery.held || plugged)
                    ? BarIcons.boltFill
                    : BarIcons.battery75,
                size: 13,
                color: dark ? const Color(0xff1e1e2e) : const Color(0xffffffff),
              ),
            )
          : BarStatusCell(
              key: anchorKey,
              ink: ink,
              width: width,
              onTap: onTap,
              onSecondaryTapAt: onSecondaryTapAt,
              secondaryOpen: secondaryOpen,
              tooltip: battery.held && !battery.charging
                  ? '${context.tr('Battery')} ${battery.capacity ?? 0}%, ${context.tr('Not Charging')}'
                  : '${context.tr('Battery')} ${battery.capacity ?? 0}%',
              open: open,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (percent)
                    Padding(
                      padding: const EdgeInsets.only(right: 5),
                      child: Text(
                        '${battery.capacity ?? 0}%',
                        style: BarType.batteryPercent.copyWith(color: ink),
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
  }
}

/// Menu bar Display / Night Light status item.
class BarDisplayStatusItem extends StatelessWidget {
  const BarDisplayStatusItem({
    required this.settings,
    required this.ink,
    required this.width,
    required this.open,
    required this.secondaryOpen,
    required this.onTap,
    required this.onSecondaryTapAt,
    this.anchorKey,
    super.key,
  });

  final BarSettings settings;
  final Color ink;
  final double width;
  final GlobalKey? anchorKey;
  final bool open;
  final bool secondaryOpen;
  final VoidCallback? onTap;
  final ValueChanged<Offset> onSecondaryTapAt;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: NightLight.enabled,
      builder: (context, nightOn, _) {
        if (settings.displayVisibility == BarStatusVisibility.whenActive &&
            !nightOn &&
            !open) {
          return const SizedBox.shrink();
        }
        return BarStatusCell(
          key: anchorKey,
          ink: ink,
          width: width,
          onTap: onTap,
          onSecondaryTapAt: onSecondaryTapAt,
          secondaryOpen: secondaryOpen,
          tooltip: context.tr('Display'),
          open: open,
          child: BarGlyph(
            nightOn ? BarIcons.sunMaxFill : BarIcons.sunMax,
            size: BarTokens.statusIconSize,
            color: ink,
          ),
        );
      },
    );
  }
}
