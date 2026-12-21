import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_style.dart';
import 'package:denial_module_engine/kit_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_typography.dart';
import '../l10n.dart';
import 'package:denial_design/mac_kit.dart';

/// The red of the weekday and of today's date.
const Color calendarRed = Color(0xffff453a);

/// Builds a padded month grid (`7 * rows` entries, `null` for leading/trailing
/// out-of-month slots). Shared by [CalendarWidget] and [CompactMonthCalendar]
/// so every calendar surface uses the exact same math.
List<DateTime?> calendarMonthCells(
  int year,
  int month, {
  bool mondayFirst = true,
}) {
  final first = DateTime(year, month);
  final leading = mondayFirst
      ? (first.weekday - DateTime.monday) % 7
      : first.weekday % 7;
  final daysInMonth = DateTime(year, month + 1, 0).day;
  final cells = <DateTime?>[
    for (var i = 0; i < leading; i++) null,
    for (var day = 1; day <= daysInMonth; day++) DateTime(year, month, day),
  ];
  while (cells.length % 7 != 0) {
    cells.add(null);
  }
  return cells;
}

int _weekdayForColumn(int col, {required bool mondayFirst}) => mondayFirst
    ? DateTime.monday + col
    : (col == 0 ? DateTime.sunday : col);

bool _calendarMondayFirst(Map<String, Object?> options) {
  final firstDay = options['firstDayOfWeek'];
  if (firstDay is String) {
    final lower = firstDay.trim().toLowerCase();
    if (lower == 'sunday' || lower == 'sun' || lower == '0' || lower == '7') {
      return false;
    }
    if (lower == 'monday' || lower == 'mon' || lower == '1') {
      return true;
    }
  } else if (firstDay is int) {
    return firstDay != 0 && firstDay != DateTime.sunday;
  }
  final mf = options['mondayFirst'];
  if (mf is bool) return mf;
  return true;
}

/// Localized single-character weekday heading (`1` = Monday .. `7` = Sunday).
String calendarShortWeekday(BuildContext context, int weekday) {
  final name = localizedWeekday(context.kitL10n, weekday);
  if (name.startsWith('星期') && name.length > 2) return name.substring(2);
  return name.length <= 2 ? name : name.substring(0, 1);
}

/// Localized month-and-year title (e.g. `2026年11月` or `November 2026`).
String calendarMonthTitle(BuildContext context, int year, int month) {
  final zh = kitIsChinese(context);
  return zh ? '$year年$month月' : '${localizedMonth(context.kitL10n, month)} $year';
}

/// Localized month-and-day label (e.g. `11月28日` or `November 28`).
String calendarDayLabel(BuildContext context, DateTime date) {
  final zh = kitIsChinese(context);
  return zh
      ? '${date.month}月${date.day}日'
      : '${localizedMonth(context.kitL10n, date.month)} ${date.day}';
}

/// Calendar widget supporting Small (1×1), Medium (2×1), and Large (2×2):
/// - Small: Today's weekday, large day numeral, month & year.
/// - Medium: Left today summary + vertical hairline + right compact month grid.
/// - Large: Full interactive month calendar with week numbers, prev/next month,
///   and a quick Today reset pill.
class CalendarWidget extends ConsumerStatefulWidget {
  const CalendarWidget({
    this.size = KitWidgetSize.medium,
    this.options = const <String, Object?>{},
    this.onTap,
    super.key,
  });

  final KitWidgetSize size;
  final Map<String, Object?> options;
  final VoidCallback? onTap;

  @override
  ConsumerState<CalendarWidget> createState() => _CalendarWidgetState();
}

class _CalendarWidgetState extends ConsumerState<CalendarWidget> {
  int _monthOffset = 0;

  int _isoWeekNumber(DateTime date) {
    final thursday = date.add(Duration(days: 4 - date.weekday));
    final firstJan = DateTime(thursday.year, 1, 1);
    return ((thursday.difference(firstJan).inDays) ~/ 7) + 1;
  }

  String _rowWeekLabel(List<DateTime?> cells, int row) {
    final firstInRow = cells
        .sublist(row * 7, row * 7 + 7)
        .whereType<DateTime>()
        .firstOrNull;
    return firstInRow != null ? '${_isoWeekNumber(firstInRow)}' : '';
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final mondayFirst = _calendarMondayFirst(widget.options);
    final showWeekNumbers = widget.options['showWeekNumbers'] == true;
    final (year, month, day) = ref.watch(
      clockProvider.select((async) {
        final d = async.value ?? DateTime.now();
        return (d.year, d.month, d.day);
      }),
    );
    final now = DateTime(year, month, day);

    if (widget.size == KitWidgetSize.small) {
      return GestureDetector(
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  localizedWeekday(context.kitL10n, now.weekday).toUpperCase(),
                  maxLines: 1,
                  style: BarType.section.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: calendarRed,
                  ),
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  '${now.day}',
                  style: BarType.display.copyWith(
                    fontSize: 58,
                    height: 1.05,
                    fontWeight: FontWeight.w300,
                    letterSpacing: -2,
                    color: theme.colors.textPrimary,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                showWeekNumbers
                    ? '${calendarMonthTitle(context, now.year, now.month)} (W${_isoWeekNumber(now)})'
                    : calendarMonthTitle(context, now.year, now.month),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BarType.caption.copyWith(
                  fontSize: 12,
                  color: theme.colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final shown = DateTime(now.year, now.month + _monthOffset);
    final cells = calendarMonthCells(
      shown.year,
      shown.month,
      mondayFirst: mondayFirst,
    );

    if (widget.size == KitWidgetSize.large) {
      final rows = cells.length ~/ 7;
      return GestureDetector(
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          calendarMonthTitle(context, shown.year, shown.month),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BarType.title.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: theme.colors.textPrimary,
                          ),
                        ),
                        Text(
                          '${localizedWeekday(context.kitL10n, now.weekday)} ${now.month}/${now.day}',
                          style: BarType.caption.copyWith(
                            fontSize: 11,
                            color: calendarRed,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_monthOffset != 0)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Pressable(
                        onTap: () => setState(() => _monthOffset = 0),
                        scale: Pressable.small,
                        wash: true,
                        semanticLabel: context.tr('Today'),
                        shape: BorderRadius.circular(
                          KitStyle.of(context).pill(22),
                        ),
                        child: Container(
                          height: 22,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: theme.colors.textPrimary.withValues(
                              alpha: 0.1,
                            ),
                            borderRadius: BorderRadius.circular(
                              KitStyle.of(context).pill(22),
                            ),
                          ),
                          child: Text(
                            context.tr('Today'),
                            style: BarType.caption.copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: theme.colors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  _ChevronBtn(
                    icon: BarIcons.chevronLeft,
                    semanticLabel: context.tr('Previous'),
                    onTap: () => setState(() => _monthOffset--),
                  ),
                  const SizedBox(width: 4),
                  _ChevronBtn(
                    icon: BarIcons.chevronRight,
                    semanticLabel: context.tr('Next'),
                    onTap: () => setState(() => _monthOffset++),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  if (showWeekNumbers)
                    SizedBox(
                      width: 24,
                      child: Center(
                        child: Text(
                          '#',
                          style: BarType.bare(10, FontWeight.w600).copyWith(
                            color: theme.colors.textTertiary,
                          ),
                        ),
                      ),
                    ),
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: Center(
                        child: Builder(
                          builder: (context) {
                            final wd = _weekdayForColumn(
                              i,
                              mondayFirst: mondayFirst,
                            );
                            final weekend =
                                wd == DateTime.saturday ||
                                wd == DateTime.sunday;
                            return Text(
                              calendarShortWeekday(context, wd),
                              style: BarType.bare(11, FontWeight.w700).copyWith(
                                color: weekend
                                    ? calendarRed.withValues(alpha: 0.8)
                                    : theme.colors.textSecondary,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final size = (box.maxHeight / rows).clamp(18.0, 28.0);
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: <Widget>[
                        for (var r = 0; r < rows; r++)
                          Row(
                            children: <Widget>[
                              if (showWeekNumbers)
                                SizedBox(
                                  width: 24,
                                  child: Center(
                                    child: Text(
                                      _rowWeekLabel(cells, r),
                                      style: BarType.bare(10, FontWeight.w500)
                                          .copyWith(
                                            color: theme.colors.textTertiary,
                                            fontFeatures: const <FontFeature>[
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                    ),
                                  ),
                                ),
                              for (var c = 0; c < 7; c++)
                                Expanded(
                                  child: Center(
                                    child: _CompactDay(
                                      date: cells[r * 7 + c],
                                      today: now,
                                      size: size,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Medium (2×1): left day summary + right compact month grid.
    return _buildMediumCalendar(
      context,
      theme: theme,
      now: now,
      shown: shown,
      cells: cells,
      calendarRed: calendarRed,
      showWeekNumbers: showWeekNumbers,
      mondayFirst: mondayFirst,
    );
  }

  Widget _buildMediumCalendar(
    BuildContext context, {
    required ShellThemeData theme,
    required DateTime now,
    required DateTime shown,
    required List<DateTime?> cells,
    required Color calendarRed,
    required bool showWeekNumbers,
    required bool mondayFirst,
  }) {
    return GestureDetector(
      onTap: widget.onTap,
      child: SizedBox.expand(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                width: 116,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      localizedWeekday(context.kitL10n, now.weekday).toUpperCase(),
                      style: BarType.bare(
                        13,
                        FontWeight.w700,
                      ).copyWith(color: calendarRed, letterSpacing: 0.5),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${now.day}',
                      style: BarType.bare(52, FontWeight.w700).copyWith(
                        letterSpacing: -1.5,
                        height: 1.0,
                        color: theme.colors.textPrimary,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      showWeekNumbers
                          ? '${localizedMonth(context.kitL10n, now.month)} (W${_isoWeekNumber(now)})'
                          : calendarMonthTitle(context, now.year, now.month),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BarType.bare(
                        13,
                        FontWeight.w600,
                      ).copyWith(color: theme.colors.textSecondary),
                    ),
                  ],
                ),
              ),
              Container(
                width: 1,
                margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                color: theme.colors.hairlineSoft.withValues(alpha: 0.6),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    SizedBox(
                      height: 20,
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: GestureDetector(
                              onTap: _monthOffset == 0
                                  ? null
                                  : () => setState(() => _monthOffset = 0),
                              child: Text(
                                calendarMonthTitle(
                                  context,
                                  shown.year,
                                  shown.month,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: BarType.bare(
                                  12,
                                  FontWeight.w700,
                                ).copyWith(color: theme.colors.textPrimary),
                              ),
                            ),
                          ),
                          _ChevronBtn(
                            icon: BarIcons.chevronLeft,
                            onTap: () => setState(() => _monthOffset--),
                          ),
                          const SizedBox(width: 2),
                          _ChevronBtn(
                            icon: BarIcons.chevronRight,
                            onTap: () => setState(() => _monthOffset++),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: <Widget>[
                        for (var i = 0; i < 7; i++)
                          Expanded(
                            child: Center(
                              child: Text(
                                calendarShortWeekday(
                                  context,
                                  _weekdayForColumn(
                                    i,
                                    mondayFirst: mondayFirst,
                                  ),
                                ),
                                style: BarType.bare(10.5, FontWeight.w600)
                                    .copyWith(
                                      color: theme.colors.textPrimary
                                          .withValues(alpha: 0.5),
                                    ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, box) {
                          final rows = cells.length ~/ 7;
                          final size = (box.maxHeight / rows).clamp(10.0, 18.0);
                          return Column(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: <Widget>[
                              for (var r = 0; r < rows; r++)
                                Row(
                                  children: <Widget>[
                                    for (var c = 0; c < 7; c++)
                                      Expanded(
                                        child: Center(
                                          child: _CompactDay(
                                            date: cells[r * 7 + c],
                                            today: now,
                                            size: size,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Canonical interactive compact month calendar embedded in desktop
/// Notification Centres (GNOME Date Menu, Windows 11 Calendar card).
///
/// Shares [calendarMonthCells], [calendarShortWeekday], [calendarMonthTitle],
/// [calendarDayLabel], and [clockProvider] with [CalendarWidget] so all
/// calendar views stay localized, Monday-first, and midnight-reactive.
class CompactMonthCalendar extends ConsumerStatefulWidget {
  const CompactMonthCalendar({this.showHeader = true, super.key});

  final bool showHeader;

  @override
  ConsumerState<CompactMonthCalendar> createState() =>
      _CompactMonthCalendarState();
}

class _CompactMonthCalendarState extends ConsumerState<CompactMonthCalendar> {
  int _monthOffset = 0;

  void _step(int delta) => setState(() => _monthOffset += delta);

  void _jumpToday() {
    if (_monthOffset != 0) setState(() => _monthOffset = 0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final (year, month, day) = ref.watch(
      clockProvider.select((async) {
        final d = async.value ?? DateTime.now();
        return (d.year, d.month, d.day);
      }),
    );
    final today = DateTime(year, month, day);
    final shown = DateTime(today.year, today.month + _monthOffset);
    final cells = calendarMonthCells(shown.year, shown.month);
    final rows = cells.length ~/ 7;
    final accent = style.accent(theme);
    final onAccent = style.onAccent(theme);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (widget.showHeader) ...<Widget>[
          Pressable(
            onTap: _jumpToday,
            shape: BorderRadius.circular(8),
            wash: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                calendarDayLabel(context, today),
                style: BarType.title.copyWith(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: theme.colors.textPrimary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                calendarMonthTitle(context, shown.year, shown.month),
                style: BarType.title.copyWith(
                  fontSize: 12.5,
                  color: theme.colors.textPrimary,
                ),
              ),
            ),
            Pressable(
              onTap: () => _step(-1),
              shape: BorderRadius.circular(12),
              wash: true,
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: BarGlyph(
                  BarIcons.chevronLeft,
                  size: 11,
                  color: theme.colors.textSecondary,
                ),
              ),
            ),
            Pressable(
              onTap: () => _step(1),
              shape: BorderRadius.circular(12),
              wash: true,
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: BarGlyph(
                  BarIcons.chevronRight,
                  size: 11,
                  color: theme.colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            for (var i = 1; i <= 7; i++)
              Expanded(
                child: Center(
                  child: Text(
                    calendarShortWeekday(context, i),
                    style: BarType.caption.copyWith(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: theme.colors.textTertiary,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (var row = 0; row < rows; row++)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Row(
              children: <Widget>[
                for (var col = 0; col < 7; col++)
                  Expanded(
                    child: Builder(
                      builder: (context) {
                        final cell = cells[row * 7 + col];
                        if (cell == null) {
                          return const SizedBox(height: 26);
                        }
                        final isToday =
                            cell.year == today.year &&
                            cell.month == today.month &&
                            cell.day == today.day;
                        return Center(
                          child: Container(
                            width: 26,
                            height: 26,
                            alignment: Alignment.center,
                            decoration: isToday
                                ? BoxDecoration(
                                    color: accent,
                                    borderRadius: style.disc(26),
                                  )
                                : null,
                            child: Text(
                              '${cell.day}',
                              style: BarType.caption.copyWith(
                                fontSize: 11.5,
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
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ChevronBtn extends StatelessWidget {
  const _ChevronBtn({
    required this.icon,
    required this.onTap,
    this.semanticLabel,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return Pressable(
      onTap: onTap,
      scale: Pressable.small,
      wash: true,
      semanticLabel: semanticLabel,
      shape: KitStyle.of(context).disc(18),
      child: SizedBox(
        width: 18,
        height: 18,
        child: Center(
          child: Icon(icon, size: 11, color: theme.colors.textPrimary),
        ),
      ),
    );
  }
}

class _CompactDay extends StatelessWidget {
  const _CompactDay({required this.date, required this.today, this.size = 18});

  final DateTime? date;
  final DateTime today;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final value = date;
    if (value == null) return SizedBox(width: size, height: size);
    final isToday =
        value.year == today.year &&
        value.month == today.month &&
        value.day == today.day;

    return Semantics(
      label: calendarDayLabel(context, value),
      selected: isToday,
      child: Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: KitStyle.of(context).disc(size),
        color: isToday
            ? KitStyle.of(context).plate(theme, calendarRed, meaning: true)
            : Colors.transparent,
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '${value.day}',
          maxLines: 1,
          style:
              BarType.bare(
                size < 16 ? 10 : (size > 22 ? 12 : 11),
                isToday ? FontWeight.w700 : FontWeight.w400,
              ).copyWith(
                height: 1,
                color: isToday
                    ? KitStyle.of(context).onPlate(theme, meaning: true)
                    : theme.colors.textPrimary,
              ),
        ),
      ),
      ),
    );
  }
}
