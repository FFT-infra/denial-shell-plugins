/// Generic declarative Fluent Calendar + ICS Agenda + Focus Session card
/// (`calendar.focus_card`).
///
/// Binds live to [ShellDataBus] `calendar` topic (Zero-Idle) and the shared
/// [islandTimer] focus countdown, with zero preset-name branching.
library;

import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../island/island_timer.dart';
import '../l10n.dart';
import '../surface/shell_bar_status_atoms.dart' show ShellBusTopicView;
import 'calendar_subscriptions_sheet.dart'
    show CalendarSubscriptionsPane, readCalendarSyncErrors;
import 'calendar_widget.dart'
    show calendarMonthCells, calendarMonthTitle, calendarShortWeekday;
import 'fluent_calendar_agenda_views.dart';

export 'fluent_calendar_agenda_views.dart' show FluentAgendaListAtom;

String _two(int v) => v.toString().padLeft(2, '0');
String _dateKey(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

/// Collapsible month calendar + live ICS Today's Agenda strip + distinct
/// shaded Focus Session countdown footer (`calendar.focus_card`).
class FluentCalendarFocusAtom extends ConsumerStatefulWidget {
  const FluentCalendarFocusAtom({
    this.options = const <String, Object?>{},
    super.key,
  });

  final Map<String, Object?> options;

  @override
  ConsumerState<FluentCalendarFocusAtom> createState() =>
      _FluentCalendarFocusAtomState();
}

class _FluentCalendarFocusAtomState
    extends ConsumerState<FluentCalendarFocusAtom> {
  int _monthOffset = 0;
  DateTime? _selectedDate;
  bool _collapsed = false;
  bool _managingSubscriptions = false;
  int _focusMinutes = 30;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _collapsed = widget.options['collapsed'] == true;
    _focusMinutes =
        ((widget.options['defaultFocusMinutes'] as num?)?.round() ?? 30)
            .clamp(5, 120);
    islandTimer.addListener(_onTimerChanged);
    _syncTicker();
  }

  @override
  void dispose() {
    islandTimer.removeListener(_onTimerChanged);
    _tick?.cancel();
    _tick = null;
    super.dispose();
  }

  void _onTimerChanged() {
    _syncTicker();
    if (mounted) setState(() {});
  }

  void _syncTicker() {
    if (islandTimer.active && !islandTimer.paused) {
      _tick ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else {
      _tick?.cancel();
      _tick = null;
    }
  }

  void _stepMinutes(int delta) {
    setState(() {
      _focusMinutes = (_focusMinutes + delta).clamp(5, 120);
    });
  }

  void _toggleFocusSession() {
    if (islandTimer.active) {
      islandTimer.cancel();
      return;
    }
    islandTimer.start(Duration(minutes: _focusMinutes), DateTime.now());
    final dnd = ref.read(desktopNotificationsProvider).doNotDisturb;
    if (!dnd && widget.options['enableDndOnFocus'] != false) {
      ref.read(desktopNotificationsProvider.notifier).toggleDoNotDisturb();
    }
  }

  String _formatHeaderDate(BuildContext context, DateTime now) {
    final zh = kitIsChinese(context);
    final l10n = context.kitL10n;
    final wd = localizedWeekday(l10n, now.weekday);
    if (zh) return '${now.year}年${now.month}月${now.day}日 $wd';
    final mo = localizedMonth(l10n, now.month);
    return '$wd, $mo ${now.day}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final onAccent = style.onAccent(theme);
    final dark = theme.brightness == Brightness.dark;
    final zh = kitIsChinese(context);

    final (year, month, day) = ref.watch(
      clockProvider.select((async) {
        final d = async.value ?? DateTime.now();
        return (d.year, d.month, d.day);
      }),
    );
    final today = DateTime(year, month, day);
    final shown = DateTime(today.year, today.month + _monthOffset);
    final mondayFirst = widget.options['mondayFirst'] != false;
    final cells = calendarMonthCells(
      shown.year,
      shown.month,
      mondayFirst: mondayFirst,
    );
    final hairline = theme.colors.textPrimary.withValues(
      alpha: dark ? 0.10 : 0.09,
    );

    return ShellBusTopicView(
      topics: const <String>['calendar'],
      builder: (context, snap) {
        final cal = (snap['calendar'] as Map?)?.cast<String, Object?>() ??
            const <String, Object?>{};
        final syncErrors = readCalendarSyncErrors(cal);
        final remoteCount = (cal['remoteEventCount'] as num?)?.round() ?? 0;

        if (_managingSubscriptions) {
          return CalendarSubscriptionsPane(
            syncErrors: syncErrors,
            remoteEventCount: remoteCount,
            onClose: () => setState(() => _managingSubscriptions = false),
          );
        }

        final eventDates = <String>{
          if (cal['eventDates'] is List)
            for (final d in cal['eventDates'] as List)
              if (d is String) d,
        };
        final targetDate = _selectedDate ?? today;
        final targetKey = _dateKey(targetDate);
        final isViewingToday = targetKey == _dateKey(today);
        final rawAgenda = isViewingToday
            ? (cal['todayEvents'] as List? ?? const <Object?>[])
            : <Object?>[
                for (final e in cal['events'] as List? ?? const <Object?>[])
                  if (e is Map && e['dateKey'] == targetKey) e,
              ];
        final agenda = <Map<String, Object?>>[
          for (final item in rawAgenda)
            if (item is Map) item.cast<String, Object?>(),
        ];

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _buildHeaderBar(context, theme, today, dark, zh),
            if (!_collapsed) ...<Widget>[
              Container(height: 0.8, color: hairline),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    _buildMonthNav(context, theme, accent, shown, zh),
                    const SizedBox(height: 8),
                    _buildWeekdayHeader(context, theme, mondayFirst),
                    const SizedBox(height: 4),
                    _buildMonthGrid(
                      theme: theme,
                      accent: accent,
                      onAccent: onAccent,
                      today: today,
                      selected: _selectedDate,
                      cells: cells,
                      eventDates: eventDates,
                    ),
                  ],
                ),
              ),
            ],
            if (widget.options['showAgenda'] != false) ...<Widget>[
              Container(height: 0.8, color: hairline),
              buildFluentAgendaStrip(
                theme: theme,
                accent: accent,
                dark: dark,
                zh: zh,
                targetDate: targetDate,
                isToday: isViewingToday,
                events: agenda,
                hasSyncErrors: syncErrors.isNotEmpty,
                onManageSubscriptions: () =>
                    setState(() => _managingSubscriptions = true),
              ),
            ],
            if (widget.options['showFocusBar'] != false)
              _buildFocusFooter(
                theme: theme,
                accent: accent,
                onAccent: onAccent,
                dark: dark,
                hairline: hairline,
                zh: zh,
              ),
          ],
        );
      },
    );
  }

  Widget _buildHeaderBar(
    BuildContext context,
    ShellThemeData theme,
    DateTime today,
    bool dark,
    bool zh,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Pressable(
              onTap: () => setState(() {
                _monthOffset = 0;
                _selectedDate = null;
              }),
              scale: 0.99,
              child: Text(
                _formatHeaderDate(context, today),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: KitTypography.title.copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: theme.colors.textPrimary,
                ),
              ),
            ),
          ),
          Pressable(
            onTap: () => setState(() => _collapsed = !_collapsed),
            scale: Pressable.small,
            wash: true,
            shape: BorderRadius.circular(5),
            child: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: theme.colors.textPrimary.withValues(
                  alpha: dark ? 0.08 : 0.06,
                ),
                borderRadius: BorderRadius.circular(5),
                border: Border.all(
                  color: theme.colors.textPrimary.withValues(alpha: 0.10),
                  width: 0.8,
                ),
              ),
              alignment: Alignment.center,
              child: Icon(
                _collapsed ? KitIcons.chevronUp : KitIcons.chevronDown,
                size: 11.5,
                color: theme.colors.textPrimary,
                semanticLabel: zh ? '折叠日历' : 'Toggle calendar',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMonthNav(
    BuildContext context,
    ShellThemeData theme,
    Color accent,
    DateTime shown,
    bool zh,
  ) {
    return Row(
      children: <Widget>[
        Text(
          calendarMonthTitle(context, shown.year, shown.month),
          style: KitTypography.title.copyWith(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: theme.colors.textPrimary,
          ),
        ),
        const Spacer(),
        if (_monthOffset != 0)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Pressable(
              onTap: () => setState(() {
                _monthOffset = 0;
                _selectedDate = null;
              }),
              scale: Pressable.small,
              wash: true,
              shape: BorderRadius.circular(5),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                child: Text(
                  zh ? '今天' : 'Today',
                  style: KitTypography.caption.copyWith(
                    fontSize: 11,
                    color: accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        _monthArrowButton(
          theme,
          KitIcons.chevronUp,
          () => setState(() => _monthOffset--),
        ),
        const SizedBox(width: 4),
        _monthArrowButton(
          theme,
          KitIcons.chevronDown,
          () => setState(() => _monthOffset++),
        ),
      ],
    );
  }

  Widget _monthArrowButton(
    ShellThemeData theme,
    IconData icon,
    VoidCallback onTap,
  ) {
    return Pressable(
      onTap: onTap,
      scale: Pressable.small,
      wash: true,
      shape: BorderRadius.circular(5),
      child: SizedBox(
        width: 26,
        height: 26,
        child: Center(
          child: Icon(icon, size: 11.5, color: theme.colors.textSecondary),
        ),
      ),
    );
  }

  Widget _buildWeekdayHeader(
    BuildContext context,
    ShellThemeData theme,
    bool mondayFirst,
  ) {
    return Row(
      children: <Widget>[
        for (var c = 0; c < 7; c++)
          Expanded(
            child: Center(
              child: Text(
                calendarShortWeekday(
                  context,
                  mondayFirst
                      ? DateTime.monday + c
                      : (c == 0 ? DateTime.sunday : c),
                ),
                style: KitTypography.caption.copyWith(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: theme.colors.textSecondary,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildMonthGrid({
    required ShellThemeData theme,
    required Color accent,
    required Color onAccent,
    required DateTime today,
    required DateTime? selected,
    required List<DateTime?> cells,
    required Set<String> eventDates,
  }) {
    final rows = cells.length ~/ 7;
    final todayKey = _dateKey(today);
    final selectedKey = selected == null ? null : _dateKey(selected);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var r = 0; r < rows; r++)
          Row(
            children: <Widget>[
              for (var c = 0; c < 7; c++)
                Expanded(
                  child: () {
                    final date = cells[r * 7 + c];
                    if (date == null) return const SizedBox(height: 34);
                    final key = _dateKey(date);
                    final isToday = key == todayKey;
                    final isSelected = key == selectedKey && !isToday;
                    final hasEvent = eventDates.contains(key);
                    return Pressable(
                      onTap: () => setState(() {
                        _selectedDate = isToday ? null : date;
                      }),
                      scale: 0.94,
                      wash: !isToday,
                      shape: BorderRadius.circular(17),
                      child: SizedBox(
                        height: 34,
                        child: Center(
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isToday ? accent : null,
                              border: isSelected
                                  ? Border.all(color: accent, width: 1.2)
                                  : null,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: <Widget>[
                                Text(
                                  '${date.day}',
                                  style: KitTypography.caption.copyWith(
                                    fontSize: 12,
                                    height: 1.1,
                                    fontWeight: isToday
                                        ? FontWeight.w700
                                        : FontWeight.w400,
                                    color: isToday
                                        ? onAccent
                                        : theme.colors.textPrimary,
                                    fontFeatures: const <FontFeature>[
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                if (hasEvent)
                                  Container(
                                    margin: const EdgeInsets.only(top: 1.5),
                                    width: 3.5,
                                    height: 3.5,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: isToday ? onAccent : accent,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }(),
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildFocusFooter({
    required ShellThemeData theme,
    required Color accent,
    required Color onAccent,
    required bool dark,
    required Color hairline,
    required bool zh,
  }) {
    final active = islandTimer.active;
    final left = active ? islandTimer.remaining(DateTime.now()) : Duration.zero;
    final footerTint = dark
        ? const Color(0xff000000).withValues(alpha: 0.24)
        : const Color(0xff000000).withValues(alpha: 0.045);

    return Container(
      height: 50,
      decoration: BoxDecoration(
        color: footerTint,
        border: Border(top: BorderSide(color: hairline, width: 0.9)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: <Widget>[
          if (!active) ...<Widget>[
            _stepBtn(theme, dark, KitIcons.minus, () => _stepMinutes(-5)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                zh ? '$_focusMinutes 分钟' : '$_focusMinutes mins',
                style: KitTypography.menuRow.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: theme.colors.textPrimary,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
            _stepBtn(theme, dark, KitIcons.plus, () => _stepMinutes(5)),
          ] else ...<Widget>[
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(shape: BoxShape.circle, color: accent),
            ),
            const SizedBox(width: 8),
            Text(
              clockSpan(left),
              style: KitTypography.title.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: theme.colors.textPrimary,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 8),
            Pressable(
              onTap: () =>
                  islandTimer.add(const Duration(minutes: 5), DateTime.now()),
              scale: Pressable.small,
              wash: true,
              shape: BorderRadius.circular(5),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                child: Text(
                  '+5m',
                  style: KitTypography.caption.copyWith(
                    fontSize: 11,
                    color: accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
          const Spacer(),
          Pressable(
            onTap: _toggleFocusSession,
            scale: 0.96,
            wash: true,
            shape: BorderRadius.circular(5),
            child: Container(
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: active
                    ? accent
                    : theme.colors.textPrimary.withValues(
                        alpha: dark ? 0.10 : 0.08,
                      ),
                borderRadius: BorderRadius.circular(5),
                border: Border.all(
                  color: active
                      ? accent.withValues(alpha: 0.4)
                      : theme.colors.textPrimary.withValues(alpha: 0.12),
                  width: 0.8,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    active ? KitIcons.stopFill : KitIcons.playFill,
                    size: 11,
                    color: active ? onAccent : theme.colors.textPrimary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    active
                        ? (zh ? '停止' : 'End session')
                        : (zh ? '专注' : 'Focus'),
                    style: KitTypography.caption.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: active ? onAccent : theme.colors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepBtn(
    ShellThemeData theme,
    bool dark,
    IconData icon,
    VoidCallback onTap,
  ) {
    return Pressable(
      onTap: onTap,
      scale: Pressable.small,
      wash: true,
      shape: BorderRadius.circular(5),
      child: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: theme.colors.textPrimary.withValues(
            alpha: dark ? 0.08 : 0.06,
          ),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: theme.colors.textPrimary.withValues(alpha: 0.10),
            width: 0.8,
          ),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 11, color: theme.colors.textPrimary),
      ),
    );
  }
}
