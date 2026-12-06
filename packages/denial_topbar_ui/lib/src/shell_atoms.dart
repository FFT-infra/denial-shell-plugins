import 'dart:async';
import 'dart:io' show Platform;

import 'package:denial_design/kit_controls.dart';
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
import 'package:denial_module_engine/preset_popover_packs.dart';
import 'package:denial_services/caffeine.dart';
import 'package:denial_services/night_light.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bar_audio_spectrum.dart';
import 'shell_info_atoms.dart';
import 'shell_popover_atoms.dart';

bool _shellAtomsRegistered = false;

/// Registers the full library of skin-aware first-class system capability
/// atoms into [kitModAtoms].
///
/// Every atom adapts automatically to the active [KitStyle] / [KitShellArchetype]
/// and binds directly to live Denial SDK & `denial_services` providers, so both
/// shipped Preset Panel Packs and user-authored declarative modules share one
/// native-quality capability layer.
void registerShellAtoms(ShellServices services) {
  if (_shellAtomsRegistered) return;
  _shellAtomsRegistered = true;
  registerShellPopoverAtoms(services);
  kitModAtoms.registerAll(<KitModAtomSpec>[
    KitModAtomSpec(
      id: 'system.header',
      label: 'System Header',
      zhLabel: '系统顶栏头',
      icon: 'person',
      description: 'User, clock, battery badge, settings, and power actions',
      builder: (context, {required host, required options, required compact}) =>
          _SystemHeaderAtom(services: services, options: options),
    ),
    KitModAtomSpec(
      id: 'wifi.toggle',
      label: 'Wi-Fi Toggle',
      zhLabel: 'Wi-Fi 开关',
      icon: 'wifi',
      description: 'Toggle wireless radio, show SSID, and open Wi-Fi subpage',
      builder: (context, {required host, required options, required compact}) =>
          _WifiToggleAtom(
            services: services,
            compact: compact,
            styleMode: options['style']?.toString() ?? 'auto',
          ),
    ),
    KitModAtomSpec(
      id: 'bluetooth.toggle',
      label: 'Bluetooth Toggle',
      zhLabel: '蓝牙开关',
      icon: 'bluetooth',
      description: 'Toggle Bluetooth radio and open Bluetooth devices subpage',
      builder: (context, {required host, required options, required compact}) =>
          _BluetoothToggleAtom(
            compact: compact,
            styleMode: options['style']?.toString() ?? 'auto',
          ),
    ),
    KitModAtomSpec(
      id: 'focus.toggle',
      label: 'Focus / DND',
      zhLabel: '专注模式开关',
      icon: 'moon.fill',
      description: 'Toggle Do Not Disturb notification silencing',
      builder: (context, {required host, required options, required compact}) =>
          _FocusToggleAtom(
            compact: compact,
            styleMode: options['style']?.toString() ?? 'auto',
          ),
    ),
    KitModAtomSpec(
      id: 'caffeine.toggle',
      label: 'Caffeine Switch',
      zhLabel: '防休眠开关',
      icon: 'flame.fill',
      description:
          'Toggle display sleep inhibition lock and open duration page',
      builder: (context, {required host, required options, required compact}) =>
          _CaffeineToggleAtom(
            compact: compact,
            styleMode: options['style']?.toString() ?? 'auto',
          ),
    ),
    KitModAtomSpec(
      id: 'nightlight.toggle',
      label: 'Night Light',
      zhLabel: '护眼夜览',
      icon: 'sun.max.fill',
      description: 'Toggle compositor warm night-light color LUT',
      builder: (context, {required host, required options, required compact}) =>
          _NightLightToggleAtom(
            compact: compact,
            styleMode: options['style']?.toString() ?? 'auto',
          ),
    ),
    KitModAtomSpec(
      id: 'powermode.toggle',
      label: 'Power Mode',
      zhLabel: '电源模式',
      icon: 'bolt.fill',
      description: 'Cycle power profile and open thermal/GPU power subpage',
      builder: (context, {required host, required options, required compact}) =>
          _PowerModeToggleAtom(
            compact: compact,
            styleMode: options['style']?.toString() ?? 'auto',
          ),
    ),
    KitModAtomSpec(
      id: 'audio.slider',
      label: 'Volume Slider',
      zhLabel: '音量滑块',
      icon: 'speaker.wave.3.fill',
      description: 'Live system output volume slider with mute & device page',
      builder: (context, {required host, required options, required compact}) =>
          _AudioSliderAtom(services: services, compact: compact),
    ),
    KitModAtomSpec(
      id: 'display.slider',
      label: 'Brightness Slider',
      zhLabel: '亮度滑块',
      icon: 'sun.max.fill',
      description: 'Main display backlight brightness slider & display page',
      builder: (context, {required host, required options, required compact}) =>
          _DisplaySliderAtom(compact: compact),
    ),
    KitModAtomSpec(
      id: 'media.player',
      label: 'Media Player',
      zhLabel: '媒体播放器',
      icon: 'play.fill',
      description: 'Now-playing track metadata and transport controls',
      builder: (context, {required host, required options, required compact}) =>
          ShellMediaPlayerAtom(services: services, compact: compact),
    ),
    KitModAtomSpec(
      id: 'audio.spectrum',
      label: 'Audio Spectrum',
      zhLabel: '实时音频频谱',
      icon: 'speaker.wave.3',
      description: 'Zero-idle real-time PipeWire audio frequency visualizer',
      builder: (context, {required host, required options, required compact}) =>
          BarAudioSpectrumPill(
            services: services,
            ink: context.shellTheme.colors.textPrimary,
            bandCount:
                (options['bands'] as num?)?.round() ?? (compact ? 10 : 14),
            width:
                (options['width'] as num?)?.toDouble() ?? (compact ? 52 : 96),
            style: options['style'] as String? ?? 'bars',
            hideWhenIdle: options['hideWhenIdle'] is bool
                ? options['hideWhenIdle'] as bool
                : false,
            captureAllAudio: options['captureAllAudio'] is bool
                ? options['captureAllAudio'] as bool
                : false,
            useAccent: options['useAccent'] is bool
                ? options['useAccent'] as bool
                : true,
          ),
    ),
    KitModAtomSpec(
      id: 'vitals.strip',
      label: 'System Vitals',
      zhLabel: '系统性能监测',
      icon: 'cpu',
      description: 'Live CPU, memory, thermal, and root disk metrics',
      builder: (context, {required host, required options, required compact}) =>
          ShellVitalsStripAtom(
            compact: compact,
            detailed: options['detailed'] == true,
          ),
    ),
    KitModAtomSpec(
      id: 'battery.ring',
      label: 'Battery Ring',
      zhLabel: '电池环形仪',
      icon: 'battery.full',
      description: 'Circular battery charge gauge with charging indicator',
      builder: (context, {required host, required options, required compact}) =>
          ShellBatteryRingAtom(services: services, compact: compact),
    ),
    KitModAtomSpec(
      id: 'calendar.month',
      label: 'Calendar Card',
      zhLabel: '日期月历组件',
      icon: 'calendar',
      description: 'Interactive month calendar or compact date badge',
      builder: (context, {required host, required options, required compact}) =>
          ShellCalendarAtom(compact: compact, host: host, options: options),
    ),
    KitModAtomSpec(
      id: 'clock.digital',
      label: 'Digital Clock',
      zhLabel: '数字时钟头',
      icon: 'clock',
      description: 'Tabular digital time and formatted date header',
      builder: (context, {required host, required options, required compact}) =>
          ShellDigitalClockAtom(compact: compact || options['compact'] == true),
    ),
    KitModAtomSpec(
      id: 'clock.analog',
      label: 'Analog Clock',
      zhLabel: '指针时钟表盘',
      icon: 'clock',
      description: 'Live smooth-sweeping analog clock face',
      builder: (context, {required host, required options, required compact}) =>
          ShellAnalogClockAtom(compact: compact),
    ),
    KitModAtomSpec(
      id: 'weather.summary',
      label: 'Weather Summary',
      zhLabel: '天气摘要卡片',
      icon: 'sun.max.fill',
      description: 'Cached local weather summary card',
      builder: (context, {required host, required options, required compact}) =>
          ShellWeatherSummaryAtom(compact: compact),
    ),
    KitModAtomSpec(
      id: 'notifications.feed',
      label: 'Notifications Feed',
      zhLabel: '通知列表流',
      icon: 'bell.fill',
      description:
          'Interactive notification feed with DND switch and clear all',
      builder: (context, {required host, required options, required compact}) =>
          ShellNotificationsFeedAtom(
            services: services,
            showDnd: options['showDnd'] == true,
            maxHeight: (options['maxHeight'] as num?)?.toDouble() ?? 300,
          ),
    ),
    KitModAtomSpec(
      id: 'power.bar',
      label: 'Panel Footer Bar',
      zhLabel: '底部电源与编辑栏',
      icon: 'power.circle',
      description:
          'Battery badge, customize-in-studio, settings, lock, and power',
      builder: (context, {required host, required options, required compact}) =>
          _PowerBarAtom(services: services),
    ),
    KitModAtomSpec(
      id: 'cc.tile_grid',
      label: 'Control Centre Tile Grid',
      zhLabel: '控制中心磁贴网格',
      icon: 'square.grid.2x2',
      description: 'Interactive drag-and-drop macOS Tahoe Control Centre grid with Edit Controls & subpage morphing',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        final native = cb.nativeCcGridBuilder;
        if (native != null) return native(context);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: _WifiToggleAtom(
                    services: services,
                    compact: true,
                    styleMode: 'auto',
                  ),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: _BluetoothToggleAtom(compact: true, styleMode: 'auto'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _AudioSliderAtom(services: services, compact: compact),
          ],
        );
      },
    ),
    KitModAtomSpec(
      id: 'nc.notifications_stack',
      label: 'Notification Stack',
      zhLabel: '通知卡片流',
      icon: 'bell.fill',
      description: 'Native interactive Notification Centre card stack with swipe-to-dismiss & grouping',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        final native = cb.nativeNcFeedBuilder;
        if (native != null) return native(context);
        return kitModAtoms.build(
              context,
              'notifications.feed',
              host: host,
              options: const <String, Object?>{
                'showDnd': false,
                'maxHeight': 260,
              },
              compact: compact,
            ) ??
            const SizedBox.shrink();
      },
    ),
    KitModAtomSpec(
      id: 'nc.widget_grid',
      label: 'Desktop Widget Grid',
      zhLabel: '桌面小组件网格',
      icon: 'rectangle.3.group',
      description: 'Interactive resizable Notification Centre widget gallery grid (Calendar, World Clock, Weather, Custom Widgets)',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        final native = cb.nativeNcWidgetsBuilder;
        if (native != null) return native(context);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            kitModAtoms.build(
                  context,
                  'clock.digital',
                  host: host,
                  options: const <String, Object?>{'compact': true},
                  compact: compact,
                ) ??
                const SizedBox.shrink(),
            const SizedBox(height: 8),
            kitModAtoms.build(
                  context,
                  'calendar.month',
                  host: host,
                  compact: compact,
                ) ??
                const SizedBox.shrink(),
          ],
        );
      },
    ),
    KitModAtomSpec(
      id: 'wifi.subpage',
      label: 'Wi-Fi Networks List',
      zhLabel: 'Wi-Fi 列表页',
      icon: 'wifi',
      description: 'Full interactive Wi-Fi network chooser',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return DeclarativeDetailPopover(
          kind: KitPopoverKind.wifi,
          onBack: cb.onBack,
          onJoinNetwork: cb.onJoinNetwork,
          onSettings: cb.onSettings,
          onSettingsPage: cb.onSettingsPage,
          onClose: cb.onClose,
        );
      },
    ),
    KitModAtomSpec(
      id: 'bluetooth.subpage',
      label: 'Bluetooth Devices List',
      zhLabel: '蓝牙设备列表页',
      icon: 'bluetooth',
      description: 'Full interactive Bluetooth device manager',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return DeclarativeDetailPopover(
          kind: KitPopoverKind.bluetooth,
          onBack: cb.onBack,
          onSettings: cb.onSettings,
          onSettingsPage: cb.onSettingsPage,
          onClose: cb.onClose,
        );
      },
    ),
    KitModAtomSpec(
      id: 'audio.subpage',
      label: 'Audio Outputs List',
      zhLabel: '音频输出列表页',
      icon: 'speaker.wave.3',
      description: 'Full interactive sound output device chooser',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return DeclarativeDetailPopover(
          kind: KitPopoverKind.audio,
          onBack: cb.onBack,
          onSettings: cb.onSettings,
          onSettingsPage: cb.onSettingsPage,
          onClose: cb.onClose,
        );
      },
    ),
    KitModAtomSpec(
      id: 'display.subpage',
      label: 'Display Controls Page',
      zhLabel: '显示设置页',
      icon: 'display',
      description: 'Full interactive display brightness and scale controls',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return DeclarativeDetailPopover(
          kind: KitPopoverKind.display,
          onBack: cb.onBack,
          output: cb.output,
          onSettings: cb.onSettings,
          onSettingsPage: cb.onSettingsPage,
          onClose: cb.onClose,
        );
      },
    ),
    KitModAtomSpec(
      id: 'battery.subpage',
      label: 'Battery Details Page',
      zhLabel: '电池详情页',
      icon: 'battery.100',
      description:
          'Full interactive battery summary, modes, and health details',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return DeclarativeDetailPopover(
          kind: KitPopoverKind.battery,
          onBack: cb.onBack,
          onSettings: cb.onSettings,
          onSettingsPage: cb.onSettingsPage,
          onClose: cb.onClose,
        );
      },
    ),
    KitModAtomSpec(
      id: 'power.subpage',
      label: 'Power Profiles Page',
      zhLabel: '电源性能页',
      icon: 'bolt.fill',
      description:
          'Full interactive CPU/GPU power profiles and session actions',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return DeclarativeDetailPopover(
          kind: KitPopoverKind.power,
          onBack: cb.onBack,
          onConfirmPower: cb.onConfirmPower,
          onSettings: cb.onSettings,
          onSettingsPage: cb.onSettingsPage,
          onClose: cb.onClose,
        );
      },
    ),
    KitModAtomSpec(
      id: 'media.subpage',
      label: 'Now Playing Page',
      zhLabel: '正在播放列表页',
      icon: 'play.circle.fill',
      description: 'Full interactive multi-player Now Playing accordion card',
      builder: (context, {required host, required options, required compact}) {
        final cb = KitModPanelScope.of(context);
        return DeclarativeDetailPopover(
          kind: KitPopoverKind.media,
          onBack: cb.onBack,
          onClose: cb.onClose,
        );
      },
    ),
  ]);
}

// ── Shared skin-aware tile & icon button chrome ─────────────────────────────

class _AtomIconButton extends StatelessWidget {
  const _AtomIconButton({
    required this.icon,
    required this.onTap,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final rad = style.corner(style.square ? 4 : 15);
    return Pressable(
      onTap: onTap,
      scale: Pressable.small,
      shape: BorderRadius.circular(rad),
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: theme.colors.textPrimary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(rad),
          border: style.borderWidth > 0
              ? Border.all(
                  color: theme.colors.textPrimary.withValues(alpha: 0.10),
                  width: 0.75,
                )
              : null,
        ),
        alignment: Alignment.center,
        child: Icon(
          icon,
          size: 14.5,
          color: theme.colors.textPrimary,
          semanticLabel: tooltip,
        ),
      ),
    );
  }
}

/// Skin-aware toggle atom adapting across Fluent tiles (`windows`), M3/GNOME
/// pills, Omarchy flat hairline tiles, and macOS glass cards.
class _SkinToggleTile extends StatelessWidget {
  const _SkinToggleTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.on,
    required this.compact,
    required this.onToggle,
    this.styleMode = 'auto',
    this.onDetail,
    this.enabled = true,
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
    final arch = style.archetype;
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

    final isTile =
        styleMode == 'tile' ||
        (styleMode == 'auto' && arch == KitShellArchetype.windows);
    final isPill =
        styleMode == 'pill' ||
        (styleMode == 'auto' &&
            (arch == KitShellArchetype.gnome ||
                arch == KitShellArchetype.material ||
                arch == KitShellArchetype.noctalia ||
                arch == KitShellArchetype.caelestia));
    final isOmarchy = arch == KitShellArchetype.omarchy;

    final rad = isOmarchy
        ? 0.0
        : isPill
        ? style.corner(22)
        : style.corner(isTile ? 8 : 13);

    final fill = on
        ? (isOmarchy
              ? accent.withValues(alpha: 0.24)
              : isPill || isTile
              ? accent
              : accent.withValues(alpha: dark ? 0.26 : 0.18))
        : theme.colors.textPrimary.withValues(alpha: dark ? 0.09 : 0.07);

    final fg = on && (isPill || isTile) && !isOmarchy
        ? onAccent
        : theme.colors.textPrimary;
    final subFg = on && (isPill || isTile) && !isOmarchy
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
              ? accent.withValues(alpha: isOmarchy ? 0.85 : 0.28)
              : theme.colors.textPrimary.withValues(alpha: 0.10),
          width: isOmarchy ? 1.0 : 0.75,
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
                        shape: isOmarchy ? BoxShape.rectangle : BoxShape.circle,
                        color: on && !isPill
                            ? accent
                            : fg.withValues(alpha: isPill ? 0.16 : 0.10),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        icon,
                        size: 13,
                        color: on && !isPill && !isOmarchy ? onAccent : fg,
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

// ── Concrete skin-aware system atoms ────────────────────────────────────────

class _SystemHeaderAtom extends ConsumerWidget {
  const _SystemHeaderAtom({required this.services, required this.options});

  final ShellServices services;
  final Map<String, Object?> options;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final cb = KitModPanelScope.of(context);
    final battery = ref.watch(services.battery);
    final user = Platform.environment['USER'] ?? 'user';
    final pct = battery.capacity;
    final showBattery = options['showBattery'] == true || pct != null;

    return Row(
      children: <Widget>[
        if (showBattery && pct != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: theme.colors.textPrimary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(
                KitStyle.of(context).corner(14),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  battery.charging ? KitIcons.boltFill : KitIcons.batteryFull,
                  size: 13,
                  color: battery.charging
                      ? const Color(0xff30d158)
                      : theme.colors.textPrimary,
                ),
                const SizedBox(width: 4),
                Text(
                  '$pct%',
                  style: KitTypography.caption.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ],
            ),
          )
        else
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                KitIcons.person,
                size: 15,
                color: theme.colors.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                user,
                style: KitTypography.title.copyWith(
                  fontSize: 13,
                  color: theme.colors.textPrimary,
                ),
              ),
            ],
          ),
        const Spacer(),
        if (cb.onEditPanel != null) ...<Widget>[
          _AtomIconButton(
            icon: KitIcons.paintbrushFill,
            tooltip: kitTr(context, 'Customize Panel'),
            onTap: cb.onEditPanel,
          ),
          const SizedBox(width: 6),
        ],
        if (cb.onSettings != null) ...<Widget>[
          _AtomIconButton(
            icon: KitIcons.gear,
            tooltip: kitTr(context, 'Settings'),
            onTap: cb.onSettings,
          ),
          const SizedBox(width: 6),
        ],
        if (cb.onConfirmPower != null) ...<Widget>[
          _AtomIconButton(
            icon: KitIcons.lockFill,
            tooltip: kitTr(context, 'Lock'),
            onTap: () => cb.onConfirmPower!(SessionPowerAction.lock),
          ),
          const SizedBox(width: 6),
          _AtomIconButton(
            icon: KitIcons.power,
            tooltip: kitTr(context, 'Power'),
            onTap: () => cb.onConfirmPower!(SessionPowerAction.powerOff),
          ),
        ],
      ],
    );
  }
}

class _PowerBarAtom extends ConsumerWidget {
  const _PowerBarAtom({required this.services});

  final ShellServices services;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final cb = KitModPanelScope.of(context);
    final battery = ref.watch(services.battery);
    final pct = battery.capacity;
    return Row(
      children: <Widget>[
        if (pct != null) ...<Widget>[
          Icon(
            battery.charging ? KitIcons.boltFill : KitIcons.batteryFull,
            size: 13.5,
            color: battery.charging
                ? const Color(0xff30d158)
                : theme.colors.textSecondary,
          ),
          const SizedBox(width: 4),
          Text(
            '$pct%',
            style: KitTypography.caption.copyWith(
              fontSize: 11.5,
              color: theme.colors.textSecondary,
            ),
          ),
        ],
        const Spacer(),
        if (cb.onEditPanel != null) ...<Widget>[
          _AtomIconButton(
            icon: KitIcons.paintbrushFill,
            tooltip: kitTr(context, 'Customize Panel'),
            onTap: cb.onEditPanel,
          ),
          const SizedBox(width: 6),
        ],
        if (cb.onSettings != null) ...<Widget>[
          _AtomIconButton(
            icon: KitIcons.gear,
            tooltip: kitTr(context, 'Settings'),
            onTap: cb.onSettings,
          ),
          const SizedBox(width: 6),
        ],
        if (cb.onConfirmPower != null)
          _AtomIconButton(
            icon: KitIcons.power,
            tooltip: kitTr(context, 'Power'),
            onTap: () => cb.onConfirmPower!(SessionPowerAction.powerOff),
          ),
      ],
    );
  }
}

class _WifiToggleAtom extends ConsumerWidget {
  const _WifiToggleAtom({
    required this.services,
    required this.compact,
    required this.styleMode,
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
    final cb = KitModPanelScope.of(context);
    return _SkinToggleTile(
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
      onDetail: cb.onOpenPage != null ? () => cb.onOpenPage!('wifi') : null,
    );
  }
}

class _BluetoothToggleAtom extends ConsumerWidget {
  const _BluetoothToggleAtom({required this.compact, required this.styleMode});

  final bool compact;
  final String styleMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bt = ref.watch(bluetoothProvider);
    final zh = kitIsChinese(context);
    final cb = KitModPanelScope.of(context);
    final connected = bt.devices.where((d) => d.connected).length;
    final sub = !bt.available
        ? (zh ? '不可用' : 'Unavailable')
        : !bt.powered
        ? (zh ? '已关闭' : 'Off')
        : connected > 0
        ? (zh ? '已连接 $connected 台' : '$connected connected')
        : (zh ? '已开启' : 'On');
    return _SkinToggleTile(
      icon: KitIcons.bluetooth,
      title: zh ? '蓝牙' : 'Bluetooth',
      subtitle: sub,
      on: bt.powered,
      enabled: bt.available,
      compact: compact,
      styleMode: styleMode,
      onToggle: () => ref.read(bluetoothProvider.notifier).togglePower(),
      onDetail: cb.onOpenPage != null
          ? () => cb.onOpenPage!('bluetooth')
          : null,
    );
  }
}

class _FocusToggleAtom extends ConsumerWidget {
  const _FocusToggleAtom({required this.compact, required this.styleMode});

  final bool compact;
  final String styleMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dnd = ref.watch(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
    );
    final zh = kitIsChinese(context);
    return _SkinToggleTile(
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

class _CaffeineToggleAtom extends ConsumerWidget {
  const _CaffeineToggleAtom({required this.compact, required this.styleMode});

  final bool compact;
  final String styleMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(caffeineProvider.select((s) => s.active));
    final zh = kitIsChinese(context);
    final cb = KitModPanelScope.of(context);
    return _SkinToggleTile(
      icon: KitIcons.flameFill,
      title: zh ? '防休眠' : 'Caffeine',
      subtitle: active ? (zh ? '保持唤醒' : 'Awake') : (zh ? '未启用' : 'Off'),
      on: active,
      compact: compact,
      styleMode: styleMode,
      onToggle: () => unawaited(ref.read(caffeineProvider.notifier).toggle()),
      onDetail: cb.onOpenPage != null ? () => cb.onOpenPage!('caffeine') : null,
    );
  }
}

class _NightLightToggleAtom extends StatelessWidget {
  const _NightLightToggleAtom({required this.compact, required this.styleMode});

  final bool compact;
  final String styleMode;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    return ValueListenableBuilder<bool>(
      valueListenable: NightLight.enabled,
      builder: (context, on, _) => _SkinToggleTile(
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

class _PowerModeToggleAtom extends ConsumerWidget {
  const _PowerModeToggleAtom({required this.compact, required this.styleMode});

  final bool compact;
  final String styleMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final power = ref.watch(desktopPowerModesProvider);
    final zh = kitIsChinese(context);
    final cb = KitModPanelScope.of(context);
    final profile = power.systemProfile;
    final label = switch (profile) {
      PowerProfile.powerSave => zh ? '低功耗' : 'Power Saver',
      PowerProfile.performance => zh ? '高性能' : 'Performance',
      _ => zh ? '平衡' : 'Balanced',
    };
    return _SkinToggleTile(
      icon: KitIcons.boltFill,
      title: zh ? '电源模式' : 'Power',
      subtitle: label,
      on: profile == PowerProfile.performance,
      enabled: power.systemAvailable && !power.systemChanging,
      compact: compact,
      styleMode: styleMode,
      onToggle: () {
        final next = switch (profile) {
          PowerProfile.powerSave => PowerProfile.balanced,
          PowerProfile.balanced => PowerProfile.performance,
          _ => PowerProfile.powerSave,
        };
        unawaited(
          ref
              .read(desktopPowerModesProvider.notifier)
              .selectSystemProfile(next),
        );
      },
      onDetail: cb.onOpenPage != null
          ? () => cb.onOpenPage!('powermode')
          : null,
    );
  }
}

class _AudioSliderAtom extends ConsumerWidget {
  const _AudioSliderAtom({required this.services, required this.compact});

  final ShellServices services;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final volume = ref.watch(services.volume);
    final available = ref.watch(services.volumeAvailable);
    final cb = KitModPanelScope.of(context);
    final icon = volume <= 0.01 ? KitIcons.volumeMute : KitIcons.volumeUp;
    final pct = '${(volume * 100).round()}%';

    if (compact) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 14, color: theme.colors.textPrimary),
          const SizedBox(width: 5),
          Text(
            pct,
            style: KitTypography.menuRow.copyWith(
              fontSize: 12,
              color: theme.colors.textPrimary,
            ),
          ),
        ],
      );
    }

    return Row(
      children: <Widget>[
        Pressable(
          onTap: available
              ? () => services.setVolume(volume <= 0.01 ? 0.5 : 0.0)
              : null,
          scale: Pressable.small,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Icon(icon, size: 16, color: theme.colors.textPrimary),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: KitSlider(
            value: volume.clamp(0.0, 1.0),
            enabled: available,
            inList: true,
            onChangeStart: services.beginVolumeInteraction,
            onChanged: services.setVolume,
            onChangeEnd: services.commitVolume,
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 34,
          child: Text(
            pct,
            textAlign: TextAlign.right,
            style: KitTypography.caption.copyWith(
              fontSize: 11.5,
              color: theme.colors.textSecondary,
            ),
          ),
        ),
        if (cb.onOpenPage != null) ...<Widget>[
          const SizedBox(width: 4),
          Pressable(
            onTap: () => cb.onOpenPage!('sound'),
            scale: Pressable.small,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                KitIcons.chevronRight,
                size: 12.5,
                color: theme.colors.textSecondary,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _DisplaySliderAtom extends ConsumerWidget {
  const _DisplaySliderAtom({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final cb = KitModPanelScope.of(context);
    final output = ref.watch(displayLayoutProvider)?.mainOutput;
    final level = output == null
        ? null
        : ref.watch(
            displayBrightnessProvider.select((s) => s.levels[output.monitorId]),
          );
    final val = (level ?? 1.0).clamp(0.0, 1.0);
    final pct = '${(val * 100).round()}%';

    if (compact) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(KitIcons.sunMax, size: 14, color: theme.colors.textPrimary),
          const SizedBox(width: 5),
          Text(
            pct,
            style: KitTypography.menuRow.copyWith(
              fontSize: 12,
              color: theme.colors.textPrimary,
            ),
          ),
        ],
      );
    }

    final brightness = ref.read(displayBrightnessProvider.notifier);
    return Row(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(
            KitIcons.sunMax,
            size: 16,
            color: theme.colors.textPrimary,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: KitSlider(
            value: val,
            enabled: output != null && level != null,
            inList: true,
            onChanged: (v) {
              if (output != null) brightness.setLevel(output, v);
            },
            onChangeEnd: (v) {
              if (output != null) brightness.commitLevel(output, v);
            },
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 34,
          child: Text(
            pct,
            textAlign: TextAlign.right,
            style: KitTypography.caption.copyWith(
              fontSize: 11.5,
              color: theme.colors.textSecondary,
            ),
          ),
        ),
        if (cb.onOpenPage != null) ...<Widget>[
          const SizedBox(width: 4),
          Pressable(
            onTap: () => cb.onOpenPage!('display'),
            scale: Pressable.small,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                KitIcons.chevronRight,
                size: 12.5,
                color: theme.colors.textSecondary,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
