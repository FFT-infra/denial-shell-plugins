import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart';
import 'package:denial_services/caffeine.dart';
import 'package:denial_services/night_light.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'shell_power_profiles.dart';
import 'surface/shell_cc_tile_atom.dart' show pushShellSubpageFromTile;

export 'shell_system_bar_atoms.dart';

VoidCallback? _detailOpener(BuildContext context, String subpageId) {
  final sid = KitModPanelScope.of(context).surfaceId ?? '';
  if (sid.isEmpty) return null;
  return () => pushShellSubpageFromTile(context, subpageId);
}

/// Skin-aware toggle atom adapting generically via [styleMode] (`'tile'`,
/// `'pill'`, `'auto'`) and [KitStyle] tokens (`square`, `radiusScale`) with
/// zero preset-name conditionals.
class ShellSkinToggleTile extends StatelessWidget {
  const ShellSkinToggleTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.on,
    required this.compact,
    required this.onToggle,
    this.styleMode = 'auto',
    this.onDetail,
    this.enabled = true,
    super.key,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool on;
  final bool compact;
  final String styleMode;
  final bool enabled;
  final VoidCallback onToggle;
  final VoidCallback? onDetail;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final onAccent = style.onAccent(theme);
    final dark = theme.brightness == Brightness.dark;

    if (compact) {
      return Pressable(
        onTap: enabled ? onToggle : null,
        scale: Pressable.small,
        shape: BorderRadius.circular(style.pill(22)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                icon,
                size: 13.5,
                color: on ? accent : theme.colors.textSecondary,
              ),
              const SizedBox(width: 5),
              Text(
                subtitle.isNotEmpty ? subtitle : title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: KitTypography.menuRow.copyWith(
                  fontSize: 12,
                  color: theme.colors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final isSquare = style.square;
    final isTile = styleMode == 'tile';
    final isPill =
        styleMode == 'pill' ||
        (styleMode == 'auto' && !isSquare && style.corner(20) >= 18);

    final rad = isSquare
        ? 0.0
        : isPill
        ? style.corner(22)
        : style.corner(isTile ? 8 : 13);

    final fill = on
        ? (isSquare
              ? accent.withValues(alpha: 0.24)
              : isPill || isTile
              ? accent
              : accent.withValues(alpha: dark ? 0.26 : 0.18))
        : theme.colors.textPrimary.withValues(alpha: dark ? 0.09 : 0.07);

    final fg = on && (isPill || isTile) && !isSquare
        ? onAccent
        : theme.colors.textPrimary;
    final subFg = on && (isPill || isTile) && !isSquare
        ? onAccent.withValues(alpha: 0.80)
        : theme.colors.textSecondary;

    if (isTile) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            height: 46,
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(rad),
              border: Border.all(
                color: on
                    ? accent.withValues(alpha: 0.35)
                    : theme.colors.textPrimary.withValues(alpha: 0.10),
                width: 0.8,
              ),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Pressable(
                    onTap: enabled ? onToggle : null,
                    scale: 0.97,
                    shape: BorderRadius.circular(rad),
                    child: Center(child: Icon(icon, size: 17, color: fg)),
                  ),
                ),
                if (onDetail != null) ...<Widget>[
                  Container(
                    width: 0.8,
                    height: 22,
                    color: fg.withValues(alpha: 0.22),
                  ),
                  Pressable(
                    onTap: onDetail,
                    scale: 0.95,
                    shape: BorderRadius.circular(rad),
                    child: SizedBox(
                      width: 28,
                      height: 46,
                      child: Icon(
                        KitIcons.chevronRight,
                        size: 12,
                        color: fg.withValues(alpha: 0.85),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle.isNotEmpty && on ? subtitle : title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: KitTypography.caption.copyWith(
              fontSize: 11,
              color: theme.colors.textPrimary,
            ),
          ),
        ],
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(rad),
        border: Border.all(
          color: on
              ? accent.withValues(alpha: isSquare ? 0.85 : 0.28)
              : theme.colors.textPrimary.withValues(alpha: 0.10),
          width: isSquare ? 1.0 : 0.75,
        ),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Pressable(
              onTap: enabled ? onToggle : null,
              scale: 0.98,
              shape: BorderRadius.circular(rad),
              child: Padding(
                padding: EdgeInsets.only(
                  left: 8,
                  right: onDetail != null ? 2 : 8,
                  top: 8,
                  bottom: 8,
                ),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        shape: isSquare ? BoxShape.rectangle : BoxShape.circle,
                        color: on && !isPill
                            ? accent
                            : fg.withValues(alpha: isPill ? 0.16 : 0.10),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        icon,
                        size: 13,
                        color: on && !isPill && !isSquare ? onAccent : fg,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: KitTypography.title.copyWith(
                              fontSize: 12.2,
                              color: fg,
                            ),
                          ),
                          if (subtitle.isNotEmpty)
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: KitTypography.caption.copyWith(
                                fontSize: 10.6,
                                color: subFg,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (onDetail != null)
            Pressable(
              onTap: onDetail,
              scale: 0.94,
              shape: BorderRadius.circular(rad),
              child: Padding(
                padding: const EdgeInsets.only(
                  left: 2,
                  right: 7,
                  top: 9,
                  bottom: 9,
                ),
                child: Icon(KitIcons.chevronRight, size: 11.5, color: subFg),
              ),
            ),
        ],
      ),
    );
  }
}

class ShellWifiToggleAtom extends ConsumerWidget {
  const ShellWifiToggleAtom({
    required this.services,
    required this.compact,
    required this.styleMode,
    super.key,
  });

  final ShellServices services;
  final bool compact;
  final String styleMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(
      networkConnectivityProvider.select((s) => s.snapshot.wirelessEnabled),
    );
    final ssid = ref.watch(services.connectedWifi)?.ssid ?? '';
    final zh = kitIsChinese(context);
    return ShellSkinToggleTile(
      icon: on ? KitIcons.wifi : KitIcons.wifiSlash,
      title: 'Wi-Fi',
      subtitle: on
          ? (ssid.isNotEmpty ? ssid : (zh ? '已开启' : 'On'))
          : (zh ? '已关闭' : 'Off'),
      on: on,
      compact: compact,
      styleMode: styleMode,
      onToggle: () => unawaited(
        ref.read(networkConnectivityProvider.notifier).setWirelessEnabled(!on),
      ),
      onDetail: _detailOpener(context, 'wifi'),
    );
  }
}

class ShellBluetoothToggleAtom extends ConsumerWidget {
  const ShellBluetoothToggleAtom({
    required this.compact,
    required this.styleMode,
    super.key,
  });

  final bool compact;
  final String styleMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bt = ref.watch(bluetoothProvider);
    final zh = kitIsChinese(context);
    final connected = bt.devices.where((d) => d.connected).length;
    final sub = !bt.available
        ? (zh ? '不可用' : 'Unavailable')
        : !bt.powered
        ? (zh ? '已关闭' : 'Off')
        : connected > 0
        ? (zh ? '已连接 $connected 台' : '$connected connected')
        : (zh ? '已开启' : 'On');
    return ShellSkinToggleTile(
      icon: KitIcons.bluetooth,
      title: zh ? '蓝牙' : 'Bluetooth',
      subtitle: sub,
      on: bt.powered,
      enabled: bt.available,
      compact: compact,
      styleMode: styleMode,
      onToggle: () => ref.read(bluetoothProvider.notifier).togglePower(),
      onDetail: _detailOpener(context, 'bluetooth'),
    );
  }
}

class ShellFocusToggleAtom extends ConsumerWidget {
  const ShellFocusToggleAtom({
    required this.compact,
    required this.styleMode,
    super.key,
  });

  final bool compact;
  final String styleMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dnd = ref.watch(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
    );
    final zh = kitIsChinese(context);
    return ShellSkinToggleTile(
      icon: KitIcons.moonFill,
      title: zh ? '专注模式' : 'Focus',
      subtitle: dnd ? (zh ? '勿扰已开' : 'DND On') : (zh ? '未开启' : 'Off'),
      on: dnd,
      compact: compact,
      styleMode: styleMode,
      onToggle: () =>
          ref.read(desktopNotificationsProvider.notifier).toggleDoNotDisturb(),
    );
  }
}

class ShellCaffeineToggleAtom extends ConsumerWidget {
  const ShellCaffeineToggleAtom({
    required this.compact,
    required this.styleMode,
    super.key,
  });

  final bool compact;
  final String styleMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(caffeineProvider.select((s) => s.active));
    final zh = kitIsChinese(context);
    return ShellSkinToggleTile(
      icon: KitIcons.flameFill,
      title: zh ? '防休眠' : 'Caffeine',
      subtitle: active ? (zh ? '保持唤醒' : 'Awake') : (zh ? '未启用' : 'Off'),
      on: active,
      compact: compact,
      styleMode: styleMode,
      onToggle: () => unawaited(ref.read(caffeineProvider.notifier).toggle()),
      onDetail: _detailOpener(context, 'caffeine'),
    );
  }
}

class ShellNightLightToggleAtom extends StatelessWidget {
  const ShellNightLightToggleAtom({
    required this.compact,
    required this.styleMode,
    super.key,
  });

  final bool compact;
  final String styleMode;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    return ValueListenableBuilder<bool>(
      valueListenable: NightLight.enabled,
      builder: (context, on, _) => ShellSkinToggleTile(
        icon: KitIcons.sunMaxFill,
        title: zh ? '夜览' : 'Night Light',
        subtitle: on ? (zh ? '暖色已开' : 'Warm') : (zh ? '关闭' : 'Off'),
        on: on,
        compact: compact,
        styleMode: styleMode,
        onToggle: () => unawaited(NightLight.toggle()),
      ),
    );
  }
}

class ShellPowerModeToggleAtom extends ConsumerWidget {
  const ShellPowerModeToggleAtom({
    required this.compact,
    required this.styleMode,
    super.key,
  });

  final bool compact;
  final String styleMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final power = ref.watch(desktopPowerModesProvider);
    final available =
        ref.watch(availablePowerProfilesProvider).asData?.value ??
        const <String>[];
    final zh = kitIsChinese(context);
    final profile = power.systemProfile;
    final label = switch (profile) {
      PowerProfile.powerSave => zh ? '低功耗' : 'Power Saver',
      PowerProfile.performance => zh ? '高性能' : 'Performance',
      _ => zh ? '平衡' : 'Balanced',
    };
    return ShellSkinToggleTile(
      icon: KitIcons.boltFill,
      title: zh ? '电源模式' : 'Power',
      subtitle: label,
      on: profile == PowerProfile.performance,
      enabled: power.systemAvailable && !power.systemChanging,
      compact: compact,
      styleMode: styleMode,
      onToggle: () {
        final next = nextAvailablePowerProfile(profile, available);
        unawaited(
          ref
              .read(desktopPowerModesProvider.notifier)
              .selectSystemProfile(next),
        );
      },
      onDetail: _detailOpener(context, 'powermode'),
    );
  }
}
