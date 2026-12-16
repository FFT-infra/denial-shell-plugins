/// Generic declarative Fluent Quick Settings atoms (`qs.fluent_sliders`,
/// `qs.battery_footer`).
///
/// Driven cleanly by `atomOptions` and [KitStyle] tokens with zero preset-name
/// conditionals so any preset or extension pack can compose them.
library;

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
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_services/caffeine.dart';
import 'package:denial_services/night_light.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shell_power_profiles.dart';
import '../surface/shell_bar_status_atoms.dart' show ShellBusTopicView;
import '../surface/shell_cc_tile_atom.dart' show pushShellSubpageFromTile;

void _dispatch(ShellActionEnvelope env) => unawaited(shellActions.dispatch(env));

VoidCallback? _subpageOpener(BuildContext context, String subpageId) {
  final sid = KitModPanelScope.of(context).surfaceId ?? '';
  if (sid.isEmpty) return null;
  return () => pushShellSubpageFromTile(context, subpageId);
}

void _openSettings([String? page, String? tab, String? focusId]) {
  _dispatch(const ShellActionEnvelope(id: 'surface.close'));
  _dispatch(
    ShellActionEnvelope(
      id: 'dialog.open',
      params: <String, Object?>{
        'kind': 'settings',
        if (page != null && page.isNotEmpty) 'page': page,
        if (tab != null && tab.isNotEmpty) 'tab': tab,
        if (focusId != null && focusId.isNotEmpty) 'focusId': focusId,
      },
    ),
  );
}

void _toggleSurfaceEditing(BuildContext context) {
  final cb = KitModPanelScope.of(context);
  final sid = cb.surfaceId ?? '';
  if (sid.isEmpty) return;
  final out = cb.output?.name ?? '';
  final editing = shellSurfaceRuntime.isEditing(out, sid);
  _dispatch(
    ShellActionEnvelope(
      id: 'surface.set_editing',
      params: <String, Object?>{'editing': !editing},
      target: ShellActionTarget(
        surfaceId: sid,
        outputName: out.isEmpty ? null : out,
      ),
    ),
  );
}

/// 3-column (configurable) Fluent Quick Settings grid where each tile renders a
/// 46px rounded rectangular button (`radius: 6`, split right `>` chevron on
/// expandable tiles) with its label centered cleanly below the rectangle.
class FluentQuickSettingsGridAtom extends ConsumerWidget {
  const FluentQuickSettingsGridAtom({
    required this.services,
    required this.options,
    super.key,
  });

  final ShellServices services;
  final Map<String, Object?> options;

  static const List<String> _defaultItems = <String>[
    'wifi',
    'bluetooth',
    'focus',
    'nightlight',
    'powermode',
    'vpn',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cols = ((options['columns'] as num?)?.round() ?? 3).clamp(2, 4);
    final rawItems = options['items'];
    final items = rawItems is List && rawItems.isNotEmpty
        ? <String>[
            for (final item in rawItems)
              if (item != null && item.toString().trim().isNotEmpty)
                item.toString().trim().toLowerCase(),
          ]
        : _defaultItems;

    final rows = <List<String>>[];
    for (var i = 0; i < items.length; i += cols) {
      final end = (i + cols).clamp(0, items.length);
      rows.add(items.sublist(i, end));
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (var r = 0; r < rows.length; r++) ...<Widget>[
          if (r > 0) const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (var c = 0; c < cols; c++) ...<Widget>[
                if (c > 0) const SizedBox(width: 10),
                Expanded(
                  child: c < rows[r].length
                      ? _buildTileById(context, ref, rows[r][c])
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildTileById(BuildContext context, WidgetRef ref, String id) {
    final zh = kitIsChinese(context);
    switch (id) {
      case 'wifi':
        final on = ref.watch(
          networkConnectivityProvider.select((s) => s.snapshot.wirelessEnabled),
        );
        final ssid = ref.watch(services.connectedWifi)?.ssid ?? '';
        return _FluentQuickTile(
          icon: on ? KitIcons.wifi : KitIcons.wifiSlash,
          label: on && ssid.isNotEmpty ? ssid : 'Wi-Fi',
          active: on,
          onToggle: () => unawaited(
            ref
                .read(networkConnectivityProvider.notifier)
                .setWirelessEnabled(!on),
          ),
          onExpand: _subpageOpener(context, 'wifi'),
        );
      case 'bluetooth':
        final bt = ref.watch(bluetoothProvider);
        return _FluentQuickTile(
          icon: KitIcons.bluetooth,
          label: zh ? '蓝牙' : 'Bluetooth',
          active: bt.powered,
          enabled: bt.available,
          onToggle: () => ref.read(bluetoothProvider.notifier).togglePower(),
          onExpand: _subpageOpener(context, 'bluetooth'),
        );
      case 'focus':
      case 'dnd':
        final dnd = ref.watch(
          desktopNotificationsProvider.select((s) => s.doNotDisturb),
        );
        return _FluentQuickTile(
          icon: KitIcons.moonFill,
          label: zh ? '勿扰专注' : 'Focus',
          active: dnd,
          onToggle: () => ref
              .read(desktopNotificationsProvider.notifier)
              .toggleDoNotDisturb(),
        );
      case 'nightlight':
        return ValueListenableBuilder<bool>(
          valueListenable: NightLight.enabled,
          builder: (context, on, _) => _FluentQuickTile(
            icon: KitIcons.sunMaxFill,
            label: zh ? '夜览' : 'Night light',
            active: on,
            onToggle: () => unawaited(NightLight.toggle()),
          ),
        );
      case 'powermode':
        final power = ref.watch(desktopPowerModesProvider);
        final available =
            ref.watch(availablePowerProfilesProvider).asData?.value ??
            const <String>[];
        final profile = power.systemProfile;
        final label = switch (profile) {
          PowerProfile.powerSave => zh ? '省电模式' : 'Energy saver',
          PowerProfile.performance => zh ? '高性能' : 'Performance',
          _ => zh ? '电源模式' : 'Power mode',
        };
        return _FluentQuickTile(
          icon: KitIcons.boltFill,
          label: label,
          active: profile != PowerProfile.balanced,
          enabled: power.systemAvailable && !power.systemChanging,
          onToggle: () {
            final next = nextAvailablePowerProfile(profile, available);
            unawaited(
              ref
                  .read(desktopPowerModesProvider.notifier)
                  .selectSystemProfile(next),
            );
          },
          onExpand: _subpageOpener(context, 'powermode'),
        );
      case 'caffeine':
        final active = ref.watch(caffeineProvider.select((s) => s.active));
        return _FluentQuickTile(
          icon: KitIcons.flameFill,
          label: zh ? '保持唤醒' : 'Awake',
          active: active,
          onToggle: () =>
              unawaited(ref.read(caffeineProvider.notifier).toggle()),
          onExpand: _subpageOpener(context, 'caffeine'),
        );
      case 'vpn':
      default:
        return ShellBusTopicView(
          topics: const <String>['vpn'],
          builder: (context, snap) {
            final vpn = (snap['vpn'] as Map?)?.cast<String, Object?>() ??
                const <String, Object?>{};
            final connected = vpn['connected'] == true;
            final activeName = (vpn['activeName']?.toString() ?? '').trim();
            return _FluentQuickTile(
              icon: KitIcons.lockShieldFill,
              label: connected && activeName.isNotEmpty ? activeName : 'VPN',
              active: connected,
              onToggle: () => _dispatch(const ShellActionEnvelope(id: 'vpn.toggle')),
            );
          },
        );
    }
  }
}

class _FluentQuickTile extends StatelessWidget {
  const _FluentQuickTile({
    required this.icon,
    required this.label,
    required this.active,
    required this.onToggle,
    this.onExpand,
    this.enabled = true,
  });

  final IconData icon;
  final String label;
  final bool active;
  final bool enabled;
  final VoidCallback onToggle;
  final VoidCallback? onExpand;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final onAccent = style.onAccent(theme);
    final dark = theme.brightness == Brightness.dark;

    final fill = active
        ? accent
        : theme.colors.textPrimary.withValues(alpha: dark ? 0.085 : 0.065);
    final border = active
        ? accent.withValues(alpha: 0.45)
        : theme.colors.textPrimary.withValues(alpha: dark ? 0.11 : 0.10);
    final fg = active ? onAccent : theme.colors.textPrimary;
    final divider = fg.withValues(alpha: active ? 0.28 : 0.16);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Opacity(
          opacity: enabled ? 1.0 : 0.48,
          child: Container(
            height: 46,
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: border, width: 0.8),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Pressable(
                    onTap: enabled ? onToggle : null,
                    scale: 0.97,
                    wash: true,
                    shape: BorderRadius.horizontal(
                      left: const Radius.circular(6),
                      right: onExpand == null
                          ? const Radius.circular(6)
                          : Radius.zero,
                    ),
                    child: Center(child: Icon(icon, size: 17, color: fg)),
                  ),
                ),
                if (onExpand != null) ...<Widget>[
                  Container(width: 0.8, height: 22, color: divider),
                  Pressable(
                    onTap: onExpand,
                    scale: 0.95,
                    wash: true,
                    shape: const BorderRadius.horizontal(
                      right: Radius.circular(6),
                    ),
                    child: SizedBox(
                      width: 30,
                      height: 46,
                      child: Icon(
                        KitIcons.chevronRight,
                        size: 11.5,
                        color: fg.withValues(alpha: 0.88),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: KitTypography.caption.copyWith(
            fontSize: 11.5,
            fontWeight: FontWeight.w400,
            color: theme.colors.textPrimary,
          ),
        ),
      ],
    );
  }
}

/// Authentic Fluent Brightness + Volume slider block (`qs.fluent_sliders`)
/// with thin Fluent tracks, circular inner-dot thumbs, mute toggle, and audio
/// output device chevron pushing `'sound'`.
class FluentQuickSettingsSlidersAtom extends ConsumerWidget {
  const FluentQuickSettingsSlidersAtom({
    required this.services,
    required this.options,
    super.key,
  });

  final ShellServices services;
  final Map<String, Object?> options;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final showBrightness = options['showBrightness'] != false;
    final showVolume = options['showVolume'] != false;

    final output = ref.watch(displayLayoutProvider)?.mainOutput;
    final bLevel = output == null
        ? null
        : ref.watch(
            displayBrightnessProvider.select((s) => s.levels[output.monitorId]),
          );
    final hasBrightnessControl =
        showBrightness && output != null && bLevel != null;
    final bVal = (bLevel ?? 1.0).clamp(0.0, 1.0);
    final brightnessNotifier = ref.read(displayBrightnessProvider.notifier);

    final volume = ref.watch(services.volume).clamp(0.0, 1.0);
    final volAvail = ref.watch(services.volumeAvailable);
    final volMuted = ref.watch(services.muted);
    final volIcon = (volMuted || volume <= 0.01)
        ? KitIcons.volumeMute
        : volume < 0.45
        ? KitIcons.volumeDown
        : KitIcons.volumeUp;
    final soundDetail = _subpageOpener(context, 'sound');

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (hasBrightnessControl)
          Row(
            children: <Widget>[
              SizedBox(
                width: 30,
                height: 30,
                child: Center(
                  child: Icon(
                    KitIcons.sunMax,
                    size: 16.5,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _FluentTrackSlider(
                  value: bVal,
                  enabled: true,
                  onChanged: (v) {
                    brightnessNotifier.setLevel(output, v);
                  },
                  onChangeEnd: (v) {
                    brightnessNotifier.commitLevel(output, v);
                  },
                ),
              ),
              const SizedBox(width: 34),
            ],
          ),
        if (hasBrightnessControl && showVolume) const SizedBox(height: 12),
        if (showVolume)
          Row(
            children: <Widget>[
              Pressable(
                onTap: volAvail ? () => services.setMuted(!volMuted) : null,
                scale: Pressable.small,
                wash: true,
                shape: BorderRadius.circular(5),
                child: SizedBox(
                  width: 30,
                  height: 30,
                  child: Center(
                    child: Icon(
                      volIcon,
                      size: 16.5,
                      color: volMuted
                          ? theme.colors.textTertiary
                          : theme.colors.textPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Opacity(
                  opacity: volMuted ? 0.48 : 1.0,
                  child: _FluentTrackSlider(
                    value: volume,
                    enabled: volAvail,
                    onChangeStart: () {
                      services.beginVolumeInteraction();
                      if (volMuted) services.setMuted(false);
                    },
                    onChanged: (v) {
                      if (ref.read(services.muted) && v > 0.001) {
                        services.setMuted(false);
                      }
                      services.setVolume(v);
                    },
                    onChangeEnd: (v) {
                      if (ref.read(services.muted) && v > 0.001) {
                        services.setMuted(false);
                      }
                      services.commitVolume(v);
                    },
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Pressable(
                onTap: soundDetail,
                scale: Pressable.small,
                wash: true,
                shape: BorderRadius.circular(5),
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: Center(
                    child: Icon(
                      KitIcons.chevronRight,
                      size: 12,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _FluentTrackSlider extends StatefulWidget {
  const _FluentTrackSlider({
    required this.value,
    required this.enabled,
    required this.onChanged,
    this.onChangeStart,
    this.onChangeEnd,
  });

  final double value;
  final bool enabled;
  final VoidCallback? onChangeStart;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeEnd;

  @override
  State<_FluentTrackSlider> createState() => _FluentTrackSliderState();
}

class _FluentTrackSliderState extends State<_FluentTrackSlider> {
  bool _hovered = false;
  bool _dragging = false;

  void _updateAt(double localX, double width) {
    if (!widget.enabled || width <= 0) return;
    final next = (localX / width).clamp(0.0, 1.0);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final accent = KitStyle.of(context).accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final trackBg = theme.colors.textPrimary.withValues(
      alpha: dark ? 0.22 : 0.18,
    );
    final thumbOuter = dark ? const Color(0xff383a40) : const Color(0xffffffff);
    final thumbBorder = theme.colors.textPrimary.withValues(
      alpha: dark ? 0.16 : 0.14,
    );
    final innerDotSize = _dragging ? 8.0 : (_hovered ? 12.0 : 10.0);

    final showReadout = _hovered || _dragging;
    final pctText = '${(widget.value.clamp(0.0, 1.0) * 100).round()}';

    return Listener(
      onPointerSignal: (event) {
        if (!widget.enabled || event is! PointerScrollEvent) return;
        final delta = event.scrollDelta.dy < 0 ? 0.04 : -0.04;
        final next = (widget.value + delta).clamp(0.0, 1.0);
        widget.onChangeStart?.call();
        widget.onChanged(next);
        widget.onChangeEnd?.call(next);
      },
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Row(
          children: <Widget>[
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final w = constraints.maxWidth;
                  final v = widget.value.clamp(0.0, 1.0);
                  final thumbRadius = 9.0;
                  final usable = (w - thumbRadius * 2).clamp(
                    1.0,
                    double.infinity,
                  );
                  final thumbCenter = thumbRadius + usable * v;
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart: widget.enabled
                        ? (d) {
                            setState(() => _dragging = true);
                            widget.onChangeStart?.call();
                            _updateAt(d.localPosition.dx - thumbRadius, usable);
                          }
                        : null,
                    onHorizontalDragUpdate: widget.enabled
                        ? (d) =>
                              _updateAt(d.localPosition.dx - thumbRadius, usable)
                        : null,
                    onHorizontalDragEnd: widget.enabled
                        ? (_) {
                            setState(() => _dragging = false);
                            widget.onChangeEnd?.call(widget.value);
                          }
                        : null,
                    onTapDown: widget.enabled
                        ? (d) {
                            widget.onChangeStart?.call();
                            final next =
                                ((d.localPosition.dx - thumbRadius) / usable)
                                    .clamp(0.0, 1.0);
                            widget.onChanged(next);
                            widget.onChangeEnd?.call(next);
                          }
                        : null,
                    child: Opacity(
                      opacity: widget.enabled ? 1.0 : 0.45,
                      child: SizedBox(
                        height: 28,
                        child: Stack(
                          alignment: Alignment.centerLeft,
                          children: <Widget>[
                            Positioned(
                              left: 0,
                              right: 0,
                              child: Container(
                                height: 4,
                                decoration: BoxDecoration(
                                  color: trackBg,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                            Positioned(
                              left: 0,
                              width: thumbCenter.clamp(4.0, w),
                              child: Container(
                                height: 4,
                                decoration: BoxDecoration(
                                  color: accent,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                            Positioned(
                              left: (thumbCenter - thumbRadius).clamp(
                                0.0,
                                (w - thumbRadius * 2).clamp(
                                  0.0,
                                  double.infinity,
                                ),
                              ),
                              child: Container(
                                width: thumbRadius * 2,
                                height: thumbRadius * 2,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: thumbOuter,
                                  border: Border.all(
                                    color: thumbBorder,
                                    width: 0.9,
                                  ),
                                  boxShadow: <BoxShadow>[
                                    BoxShadow(
                                      color: const Color(0xff000000).withValues(
                                        alpha: dark ? 0.35 : 0.16,
                                      ),
                                      blurRadius: 4,
                                      offset: const Offset(0, 1),
                                    ),
                                  ],
                                ),
                                alignment: Alignment.center,
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 120),
                                  width: innerDotSize,
                                  height: innerDotSize,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: accent,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            AnimatedOpacity(
              duration: const Duration(milliseconds: 120),
              opacity: showReadout ? 1.0 : 0.0,
              child: SizedBox(
                width: 28,
                child: Text(
                  pctText,
                  textAlign: TextAlign.right,
                  style: KitTypography.caption.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: theme.colors.textSecondary,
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
    );
  }
}

/// Full-bleed shaded Fluent Quick Settings footer (`qs.battery_footer`) with a
/// 1px hairline top border, live battery readout on left, and Edit + Settings
/// buttons on right.
class FluentBatteryFooterAtom extends ConsumerWidget {
  const FluentBatteryFooterAtom({required this.services, super.key});

  final ShellServices services;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final zh = kitIsChinese(context);
    final battery = ref.watch(services.battery);
    final pct = battery.capacity;
    final batteryDetail = _subpageOpener(context, 'battery');

    final footerTint = dark
        ? const Color(0xff000000).withValues(alpha: 0.24)
        : const Color(0xff000000).withValues(alpha: 0.045);
    final hairline = theme.colors.textPrimary.withValues(
      alpha: dark ? 0.10 : 0.09,
    );

    final batteryIcon = battery.charging
        ? KitIcons.boltFill
        : pct == null
        ? KitIcons.boltFill
        : pct <= 20
        ? KitIcons.batteryEmpty
        : pct <= 75
        ? KitIcons.battery75
        : KitIcons.batteryFull;

    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: footerTint,
        border: Border(top: BorderSide(color: hairline, width: 0.9)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: <Widget>[
          Pressable(
            onTap: batteryDetail,
            scale: Pressable.small,
            wash: true,
            shape: BorderRadius.circular(5),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    batteryIcon,
                    size: 15,
                    color: battery.charging
                        ? const Color(0xff30d158)
                        : theme.colors.textPrimary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    pct != null ? '$pct%' : (zh ? '交流电源' : 'AC Power'),
                    style: KitTypography.caption.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: theme.colors.textPrimary,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
          () {
            final cb = KitModPanelScope.of(context);
            final sid = cb.surfaceId ?? '';
            final out = cb.output?.name ?? '';
            final editing =
                sid.isNotEmpty && shellSurfaceRuntime.isEditing(out, sid);
            return _footerIconButton(
              context: context,
              theme: theme,
              icon: editing ? Icons.check_rounded : Icons.edit_outlined,
              active: editing,
              tooltip: zh ? '编辑快速设置' : 'Edit quick settings',
              onTap: () => _toggleSurfaceEditing(context),
            );
          }(),
          const SizedBox(width: 4),
          _footerIconButton(
            context: context,
            theme: theme,
            icon: KitIcons.gear,
            tooltip: zh ? '设置' : 'Settings',
            onTap: _openSettings,
          ),
        ],
      ),
    );
  }

  Widget _footerIconButton({
    required BuildContext context,
    required ShellThemeData theme,
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    bool active = false,
  }) {
    return Pressable(
      onTap: onTap,
      scale: Pressable.small,
      wash: true,
      shape: BorderRadius.circular(5),
      child: SizedBox(
        width: 32,
        height: 32,
        child: Center(
          child: Icon(
            icon,
            size: 14.5,
            color: active
                ? KitStyle.of(context).accent(theme)
                : theme.colors.textPrimary,
            semanticLabel: tooltip,
          ),
        ),
      ),
    );
  }
}
