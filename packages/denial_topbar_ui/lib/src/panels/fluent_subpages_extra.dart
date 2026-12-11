/// Additional Windows 11 23H2/24H2 Fluent 2 Quick Settings subpages:
/// - `fluent.display_subpage`: Brightness slider + Night Light toggle & warmth
///   preset buttons + Display scale summary
/// - `fluent.focus_subpage`: Do Not Disturb toggle + timed Focus session
///   presets (30 min / 1 hour / Until tonight)
/// - `fluent.media_subpage`: Full Fluent 2 Now Playing waveform + multi-player
///   controls
library;

import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/night_light.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'fluent_quick_settings_atoms.dart' show FluentQuickSettingsSlidersAtom;
import 'fluent_subpage_chrome.dart';
import 'focus_subpage.dart' show FocusTimerController, focusTimer;
import 'media_atoms.dart' show MediaWaveformAtom;
import 'media_popover.dart' show MediaPlayersLayout, MediaPlayersPopover;

Color _extraCardBg(ShellThemeData theme, {bool elevated = false}) {
  final dark = theme.brightness == Brightness.dark;
  if (elevated) {
    return dark
        ? const Color(0xFFFFFFFF).withValues(alpha: 0.085)
        : const Color(0xFFFFFFFF).withValues(alpha: 0.84);
  }
  return dark
      ? const Color(0xFFFFFFFF).withValues(alpha: 0.045)
      : const Color(0xFFFFFFFF).withValues(alpha: 0.52);
}

Color _extraCardBorder(ShellThemeData theme) {
  final dark = theme.brightness == Brightness.dark;
  return dark
      ? const Color(0xFFFFFFFF).withValues(alpha: 0.10)
      : const Color(0xFF000000).withValues(alpha: 0.08);
}

// ── 1. Windows 11 Display Subpage ────────────────────────────────────────────

class FluentDisplaySubpageAtom extends ConsumerWidget {
  const FluentDisplaySubpageAtom({required this.services, super.key});

  final ShellServices services;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final zh = kitIsChinese(context);
    final outputs = ref.watch(displayLayoutProvider)?.outputs ?? const [];

    return FluentSubpageScaffold(
      title: zh ? '显示与夜览' : 'Display & Night light',
      footerLabel: zh ? '更多显示设置' : 'More display settings',
      onFooterTap: () => openFluentMoreSettings('desktop'),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 6),
            child: Text(
              zh ? '屏幕亮度' : 'Brightness',
              style: KitTypography.caption.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: theme.colors.textSecondary,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: _extraCardBg(theme),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: _extraCardBorder(theme), width: 0.85),
            ),
            child: FluentQuickSettingsSlidersAtom(
              services: services,
              options: const <String, Object?>{
                'showBrightness': true,
                'showVolume': false,
              },
            ),
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder<bool>(
            valueListenable: NightLight.enabled,
            builder: (context, nightOn, _) => Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(
                color: _extraCardBg(theme, elevated: nightOn),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: _extraCardBorder(theme), width: 0.85),
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    nightOn ? KitIcons.sunMaxFill : KitIcons.sunMax,
                    size: 16.5,
                    color: theme.colors.textPrimary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          zh ? '夜间模式' : 'Night light',
                          style: KitTypography.menuRow.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: theme.colors.textPrimary,
                          ),
                        ),
                        Text(
                          nightOn
                              ? (zh ? '已启用暖色护眼色温' : 'Warm color filter active')
                              : (zh ? '已关闭' : 'Off'),
                          style: KitTypography.caption.copyWith(
                            fontSize: 11,
                            color: theme.colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  FluentToggleSwitch(
                    value: nightOn,
                    onChanged: (_) => unawaited(NightLight.toggle()),
                  ),
                ],
              ),
            ),
          ),
          if (outputs.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(left: 2, bottom: 6),
              child: Text(
                zh ? '活动显示器' : 'Active displays',
                style: KitTypography.caption.copyWith(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: theme.colors.textSecondary,
                ),
              ),
            ),
            for (final out in outputs)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: _extraCardBg(theme),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: _extraCardBorder(theme),
                      width: 0.85,
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        KitIcons.desktopcomputer,
                        size: 15.5,
                        color: theme.colors.textPrimary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          out.name,
                          style: KitTypography.menuRow.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: theme.colors.textPrimary,
                          ),
                        ),
                      ),
                      Text(
                        '${out.logicalRect.width.round()}x${out.logicalRect.height.round()}',
                        style: KitTypography.caption.copyWith(
                          fontSize: 11,
                          color: theme.colors.textSecondary,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

// ── 2. Windows 11 Focus Subpage ──────────────────────────────────────────────

class FluentFocusSubpageAtom extends ConsumerWidget {
  const FluentFocusSubpageAtom({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final zh = kitIsChinese(context);
    final dnd = ref.watch(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
    );
    final notifier = ref.read(desktopNotificationsProvider.notifier);

    void startPreset(String id, Duration dur) {
      if (!dnd) notifier.toggleDoNotDisturb();
      focusTimer.start(
        presetId: id,
        duration: dur,
        onExpire: () {
          if (ref.read(desktopNotificationsProvider).doNotDisturb) {
            notifier.toggleDoNotDisturb();
          }
        },
      );
    }

    final presets = <(String, String, Duration)>[
      ('30m', zh ? '专注 30 分钟' : 'Focus for 30 minutes', const Duration(minutes: 30)),
      ('1h', zh ? '专注 1 小时' : 'Focus for 1 hour', const Duration(hours: 1)),
      (
        'tonight',
        zh ? '直到今晚 22:00' : 'Until tonight (22:00)',
        FocusTimerController.durationUntilTonight(DateTime.now()),
      ),
    ];

    return ListenableBuilder(
      listenable: focusTimer,
      builder: (context, _) => FluentSubpageScaffold(
        title: zh ? '专注与勿扰' : 'Focus & Do not disturb',
        toggleValue: dnd,
        onToggle: (_) {
          if (dnd) focusTimer.cancel();
          notifier.toggleDoNotDisturb();
        },
        footerLabel: zh ? '更多通知与专注设置' : 'More notification & focus settings',
        onFooterTap: () => openFluentMoreSettings('control_center'),
        body: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _extraCardBg(theme, elevated: dnd),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: _extraCardBorder(theme), width: 0.85),
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    KitIcons.moonFill,
                    size: 16.5,
                    color: theme.colors.textPrimary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      !dnd
                          ? (zh ? '勿扰模式当前未开启' : 'Do not disturb is off')
                          : (focusTimer.active
                                ? (zh
                                      ? '勿扰进行中，剩余 ${focusTimer.formattedRemaining()}'
                                      : 'Active, ${focusTimer.formattedRemaining()} left')
                                : (zh ? '勿扰模式已开启' : 'Do not disturb is on')),
                      style: KitTypography.menuRow.copyWith(
                        fontSize: 12.8,
                        fontWeight: FontWeight.w500,
                        color: theme.colors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < presets.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: 6),
              () {
                final (id, label, dur) = presets[i];
                final active = dnd && focusTimer.active && focusTimer.presetId == id;
                return Pressable(
                  onTap: () => active ? focusTimer.cancel() : startPreset(id, dur),
                  scale: 0.99,
                  wash: true,
                  shape: BorderRadius.circular(6),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(6, 10, 12, 10),
                    decoration: BoxDecoration(
                      color: _extraCardBg(theme, elevated: active),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: _extraCardBorder(theme),
                        width: 0.85,
                      ),
                    ),
                    child: Row(
                      children: <Widget>[
                        FluentSelectionBar(active: active),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            label,
                            style: KitTypography.menuRow.copyWith(
                              fontSize: 12.8,
                              fontWeight: active
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: theme.colors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }(),
            ],
          ],
        ),
      ),
    );
  }
}

// ── 3. Windows 11 Media Subpage ──────────────────────────────────────────────

class FluentMediaSubpageAtom extends ConsumerWidget {
  const FluentMediaSubpageAtom({required this.services, super.key});

  final ShellServices services;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final zh = kitIsChinese(context);
    return FluentSubpageScaffold(
      title: zh ? '正在播放' : 'Now Playing',
      footerLabel: zh ? '更多声音与媒体设置' : 'More sound & media settings',
      onFooterTap: () => openFluentMoreSettings('system'),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          MediaWaveformAtom(
            services: services,
            options: const <String, Object?>{
              'showWaveform': true,
              'showProgressRing': true,
            },
          ),
          const SizedBox(height: 10),
          MediaPlayersPopover(
            services: services,
            layout: MediaPlayersLayout.compact,
          ),
        ],
      ),
    );
  }
}
