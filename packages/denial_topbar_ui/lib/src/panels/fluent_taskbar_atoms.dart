/// Generic reusable Fluent Taskbar atoms:
/// - `taskbar.widgets_button` (live Weather glyph + temp + condition -> Widgets Board)
/// - `taskbar.search_pill` (rounded Fluent search pill -> Launcher / Start Menu)
/// - `taskbar.task_view` (overlapping windows glyph -> Workspace Overview)
/// - `taskbar.ime` (live keyboard / IME indicator -> toggle IM / next layout)
/// - `taskbar.quick_pill` (unified Wi-Fi + Volume + Battery capsule -> Primary Panel)
/// - `taskbar.clock_stacked` (2-line stacked time & date + unread badge -> Notifications)
/// - `taskbar.show_desktop` (thin right-edge hover sliver -> Show Desktop)
library;

import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart' show kitOpenPanel;
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../surface/shell_bar_status_atoms.dart'
    show ShellBusTopicView, formatKeyboardBadge;
import 'fluent_taskbar_model.dart'
    show formatFluentImeBadge, formatFluentTaskbarClock;
import 'weather_forecast_views.dart' show weatherIconAndLabelForWmo;

void _dispatch(ShellActionEnvelope env) => unawaited(shellActions.dispatch(env));

String? _resolvedSurfaceIdForSlot(String slot) {
  final activeId = shellManifestRegistry.activeOverrideId ?? kitPreset.value;
  return shellManifestRegistry.resolveSurfaceForSlot(activeId, slot)?.id;
}

void _toggleSlotOrFallback(
  String slot, {
  String? fallbackActionId,
  Map<String, Object?> extraParams = const <String, Object?>{},
}) {
  final sid = _resolvedSurfaceIdForSlot(slot);
  if (sid != null && sid.isNotEmpty) {
    _dispatch(
      ShellActionEnvelope(
        id: 'surface.toggle',
        params: <String, Object?>{'surfaceId': sid, ...extraParams},
      ),
    );
    return;
  }
  if (fallbackActionId != null) {
    _dispatch(ShellActionEnvelope(id: fallbackActionId));
  }
}

Color _weatherGlyphColor(int wmoCode, Color fallback) {
  if (wmoCode == 0) return const Color(0xffffb900);
  if (wmoCode <= 2) return const Color(0xfff5b942);
  if (wmoCode <= 48) return const Color(0xff9bb0c9);
  if (wmoCode <= 67 || (wmoCode >= 80 && wmoCode <= 82)) {
    return const Color(0xff4da6ff);
  }
  if (wmoCode <= 77 || wmoCode == 85 || wmoCode == 86) {
    return const Color(0xffb5e3ff);
  }
  if (wmoCode >= 95) return const Color(0xffffc83d);
  return fallback;
}

String _shortCondition(String raw, bool zh) {
  if (!zh) return raw;
  final l = raw.toLowerCase();
  if (l.contains('clear')) return '晴';
  if (l.contains('partly')) return '多云';
  if (l.contains('overcast') || l.contains('cloud')) return '阴';
  if (l.contains('fog')) return '雾';
  if (l.contains('drizzle')) return '毛毛雨';
  if (l.contains('thunder')) return '雷暴';
  if (l.contains('snow')) return '雪';
  if (l.contains('rain') || l.contains('shower')) return '雨';
  return raw;
}

class TaskbarWidgetsButtonAtom extends StatelessWidget {
  const TaskbarWidgetsButtonAtom({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final accent = KitStyle.of(context).accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final zh = kitIsChinese(context);

    return ValueListenableBuilder<String?>(
      valueListenable: kitOpenPanel,
      builder: (context, openId, _) {
        final targetId = _resolvedSurfaceIdForSlot('widgetsPanel');
        final active = openId != null && targetId != null && openId == targetId;
        return ShellBusTopicView(
          topics: const <String>['weather'],
          builder: (context, snap) {
            final w = (snap['weather'] as Map?)?.cast<String, Object?>() ??
                const <String, Object?>{};
            final available = w['available'] == true && w['tempC'] is num;
            final tempC = available ? (w['tempC'] as num).round() : null;
            final code =
                w['wmoCode'] is num ? (w['wmoCode'] as num).toInt() : 1;
            final (icon, rawCond) = weatherIconAndLabelForWmo(code);
            final cond = available
                ? _shortCondition(
                    (w['condition']?.toString() ?? rawCond).trim(),
                    zh,
                  )
                : (zh ? '小组件' : 'Widgets');
            final glyphColor = available
                ? _weatherGlyphColor(code, accent)
                : const Color(0xfff5b942);

            return Pressable(
              onTap: () => _toggleSlotOrFallback('widgetsPanel'),
              scale: 0.97,
              wash: true,
              shape: BorderRadius.circular(4),
              child: Container(
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: active
                      ? theme.colors.textPrimary.withValues(
                          alpha: dark ? 0.12 : 0.08,
                        )
                      : null,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      available ? icon : KitIcons.cloudSunFill,
                      size: 18,
                      color: glyphColor,
                    ),
                    const SizedBox(width: 8),
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          tempC != null ? '$tempC°C' : (zh ? '天气' : 'Weather'),
                          maxLines: 1,
                          style: KitTypography.caption.copyWith(
                            fontSize: 11.8,
                            height: 1.15,
                            fontWeight: FontWeight.w600,
                            color: theme.colors.textPrimary,
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                        Text(
                          cond,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: KitTypography.caption.copyWith(
                            fontSize: 10.5,
                            height: 1.15,
                            color: theme.colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class TaskbarSearchPillAtom extends StatelessWidget {
  const TaskbarSearchPillAtom({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final accent = KitStyle.of(context).accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final zh = kitIsChinese(context);

    return ValueListenableBuilder<String?>(
      valueListenable: kitOpenPanel,
      builder: (context, openId, _) {
        final targetId = _resolvedSurfaceIdForSlot('launcherPanel');
        final active = openId != null && targetId != null && openId == targetId;
        final fill = dark
            ? const Color(0xffffffff).withValues(alpha: active ? 0.13 : 0.085)
            : const Color(0xffffffff).withValues(alpha: active ? 0.96 : 0.84);
        final border = active
            ? accent.withValues(alpha: 0.72)
            : theme.colors.textPrimary.withValues(alpha: dark ? 0.14 : 0.11);

        return Pressable(
          onTap: () => _toggleSlotOrFallback(
            'launcherPanel',
            fallbackActionId: 'window.toggle_launcher',
            extraParams: const <String, Object?>{'autoFocusSearch': true},
          ),
          scale: 0.975,
          wash: true,
          shape: BorderRadius.circular(16),
          semanticLabel: zh ? '搜索应用、设置和文档' : 'Search apps, settings, and files',
          child: Container(
            height: 32,
            width: 168,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: border, width: active ? 1.1 : 0.8),
              boxShadow: dark
                  ? null
                  : <BoxShadow>[
                      BoxShadow(
                        color: const Color(0xff000000).withValues(alpha: 0.05),
                        blurRadius: 2,
                        offset: const Offset(0, 1),
                      ),
                    ],
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  KitIcons.search,
                  size: 13.5,
                  color: active
                      ? accent
                      : theme.colors.textPrimary.withValues(alpha: 0.82),
                ),
                const SizedBox(width: 9),
                Text(
                  zh ? '搜索' : 'Search',
                  style: KitTypography.caption.copyWith(
                    fontSize: 12.2,
                    fontWeight: FontWeight.w400,
                    color: theme.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class TaskbarTaskViewAtom extends StatelessWidget {
  const TaskbarTaskViewAtom({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return Pressable(
      onTap: () =>
          _dispatch(const ShellActionEnvelope(id: 'workspaces.toggle_overview')),
      scale: Pressable.small,
      wash: true,
      shape: BorderRadius.circular(4),
      child: SizedBox(
        width: 36,
        height: 36,
        child: Center(
          child: CustomPaint(
            size: const Size(17, 15),
            painter: _TaskViewIconPainter(
              front: theme.colors.textPrimary.withValues(alpha: 0.92),
              back: theme.colors.textPrimary.withValues(alpha: 0.48),
            ),
          ),
        ),
      ),
    );
  }
}

class _TaskViewIconPainter extends CustomPainter {
  const _TaskViewIconPainter({required this.front, required this.back});

  final Color front;
  final Color back;

  @override
  void paint(Canvas canvas, Size size) {
    final backRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0.5, 0.5, size.width * 0.68, size.height * 0.72),
      const Radius.circular(2.5),
    );
    final frontRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        size.width * 0.30,
        size.height * 0.26,
        size.width * 0.68,
        size.height * 0.72,
      ),
      const Radius.circular(2.5),
    );
    canvas.drawRRect(
      backRect,
      Paint()
        ..color = back
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    canvas.drawRRect(
      frontRect,
      Paint()
        ..color = front.withValues(alpha: 0.18)
        ..style = PaintingStyle.fill,
    );
    canvas.drawRRect(
      frontRect,
      Paint()
        ..color = front
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.45,
    );
  }

  @override
  bool shouldRepaint(_TaskViewIconPainter old) =>
      old.front != front || old.back != back;
}

class TaskbarImeAtom extends StatelessWidget {
  const TaskbarImeAtom({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final zh = kitIsChinese(context);
    return ShellBusTopicView(
      topics: const <String>['keyboard'],
      builder: (context, snap) {
        final kb = (snap['keyboard'] as Map?)?.cast<String, Object?>() ??
            const <String, Object?>{};
        final rawBadge = formatKeyboardBadge(kb);
        final label = formatFluentImeBadge(rawBadge, zh: zh);
        final imeAvail = kb['imeAvailable'] == true;
        return Pressable(
          onTap: () => _dispatch(
            ShellActionEnvelope(
              id: imeAvail ? 'keyboard.toggle_im' : 'keyboard.next_layout',
            ),
          ),
          scale: Pressable.small,
          wash: true,
          shape: BorderRadius.circular(4),
          semanticLabel: zh ? '切换输入法 ($label)' : 'Switch input method ($label)',
          child: SizedBox(
            height: 38,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Center(
                child: Text(
                  label,
                  style: KitTypography.caption.copyWith(
                    fontSize: zh && label.length == 1 ? 13 : 12,
                    fontWeight: FontWeight.w500,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class TaskbarQuickPillAtom extends ConsumerWidget {
  const TaskbarQuickPillAtom({required this.services, super.key});

  final ShellServices services;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final wifiOn = ref.watch(
      networkConnectivityProvider.select((s) => s.snapshot.wirelessEnabled),
    );
    final volume = ref.watch(services.volume);
    final volMuted = ref.watch(services.muted);
    final battery = ref.watch(services.battery);
    final pct = battery.capacity;

    final volIcon = (volMuted || volume <= 0.01)
        ? KitIcons.volumeMute
        : volume < 0.45
        ? KitIcons.volumeDown
        : KitIcons.volumeUp;
    final batIcon = battery.charging
        ? KitIcons.boltFill
        : pct == null
        ? null
        : pct <= 20
        ? KitIcons.batteryEmpty
        : pct <= 75
        ? KitIcons.battery75
        : KitIcons.batteryFull;

    return ValueListenableBuilder<String?>(
      valueListenable: kitOpenPanel,
      builder: (context, openId, _) {
        final targetId = _resolvedSurfaceIdForSlot('primaryPanel');
        final active = openId != null && targetId != null && openId == targetId;
        final volAvail = ref.watch(services.volumeAvailable);
        return Listener(
          onPointerSignal: (event) {
            if (!volAvail || event is! PointerScrollEvent) return;
            final step = event.scrollDelta.dy < 0 ? 0.04 : -0.04;
            final next = (volume + step).clamp(0.0, 1.0);
            services.beginVolumeInteraction();
            if (volMuted && next > 0.001) services.setMuted(false);
            services.setVolume(next);
            services.commitVolume(next);
          },
          child: Pressable(
            onTap: () => _toggleSlotOrFallback('primaryPanel'),
            scale: 0.97,
            wash: true,
            shape: BorderRadius.circular(4),
            child: Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 9),
              decoration: BoxDecoration(
                color: active
                    ? theme.colors.textPrimary.withValues(
                        alpha: dark ? 0.14 : 0.09,
                      )
                    : null,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    wifiOn ? KitIcons.wifi : KitIcons.wifiSlash,
                    size: 14.5,
                    color: theme.colors.textPrimary,
                  ),
                  const SizedBox(width: 8),
                  Icon(volIcon, size: 14.5, color: theme.colors.textPrimary),
                  if (batIcon != null) ...<Widget>[
                    const SizedBox(width: 8),
                    Icon(
                      batIcon,
                      size: 14.5,
                      color: battery.charging
                          ? const Color(0xff30d158)
                          : theme.colors.textPrimary,
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class TaskbarClockStackedAtom extends ConsumerWidget {
  const TaskbarClockStackedAtom({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final onAccent = style.onAccent(theme);
    final dark = theme.brightness == Brightness.dark;
    final now = ref.watch(clockProvider).value ?? DateTime.now();
    final unread = ref.watch(
      desktopNotificationsProvider.select((s) => s.unreadCount),
    );
    final dnd = ref.watch(
      desktopNotificationsProvider.select((s) => s.doNotDisturb),
    );

    // Windows 11 matches the regional short date: `M/d/yyyy` in en-US and
    // `yyyy/M/d` in zh-CN.
    final zhLocale = kitIsChinese(context);
    final clock = formatFluentTaskbarClock(now, zh: zhLocale);
    final dateStr = clock.date;

    return ValueListenableBuilder<String?>(
      valueListenable: kitOpenPanel,
      builder: (context, openId, _) {
        final targetId = _resolvedSurfaceIdForSlot('notificationPanel');
        final active = openId != null && targetId != null && openId == targetId;
        return Pressable(
          onTap: () => _toggleSlotOrFallback('notificationPanel'),
          scale: 0.97,
          wash: true,
          shape: BorderRadius.circular(4),
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: active
                  ? theme.colors.textPrimary.withValues(
                      alpha: dark ? 0.14 : 0.09,
                    )
                  : null,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Text(
                      clock.time,
                      style: KitTypography.caption.copyWith(
                        fontSize: 12,
                        height: 1.18,
                        fontWeight: FontWeight.w500,
                        color: theme.colors.textPrimary,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                    Text(
                      dateStr,
                      style: KitTypography.caption.copyWith(
                        fontSize: 11,
                        height: 1.18,
                        fontWeight: FontWeight.w400,
                        color: theme.colors.textPrimary.withValues(alpha: 0.86),
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 8),
                if (dnd)
                  Icon(
                    KitIcons.bellSlash,
                    size: 13.5,
                    color: theme.colors.textSecondary,
                  )
                else if (unread > 0)
                  Container(
                    constraints: const BoxConstraints(minWidth: 16),
                    height: 16,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      unread > 99 ? '99+' : '$unread',
                      style: KitTypography.caption.copyWith(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: onAccent,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  )
                else
                  Icon(
                    KitIcons.bell,
                    size: 13.5,
                    color: theme.colors.textPrimary.withValues(alpha: 0.78),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class TaskbarShowDesktopAtom extends StatefulWidget {
  const TaskbarShowDesktopAtom({super.key});

  @override
  State<TaskbarShowDesktopAtom> createState() => _TaskbarShowDesktopAtomState();
}

class _TaskbarShowDesktopAtomState extends State<TaskbarShowDesktopAtom> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () =>
            _dispatch(const ShellActionEnvelope(id: 'window.toggle_desktop')),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 6,
          height: 40,
          decoration: BoxDecoration(
            color: _hovered
                ? theme.colors.textPrimary.withValues(alpha: 0.14)
                : null,
            border: Border(
              left: BorderSide(
                color: theme.colors.textPrimary.withValues(
                  alpha: _hovered ? 0.50 : 0.0,
                ),
                width: 0.9,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
