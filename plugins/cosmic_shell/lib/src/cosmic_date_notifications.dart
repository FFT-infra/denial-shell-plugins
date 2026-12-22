import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/models.dart' show DesktopNotification;
import 'package:denial_flutter_sdk/state.dart' show desktopNotificationsProvider;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'cosmic_common.dart';
import 'cosmic_controls.dart';
import 'cosmic_theme.dart';

/// 1:1 libcosmic date and notification popover (`cosmic.applet-notifications`):
/// a centered month calendar above a live notification feed, with a Do Not
/// Disturb switch and a Clear All action in the feed header.
class CosmicDateNotifications extends ConsumerStatefulWidget {
  const CosmicDateNotifications({
    this.options = const <String, Object?>{},
    super.key,
  });

  final Map<String, Object?> options;

  @override
  ConsumerState<CosmicDateNotifications> createState() =>
      _CosmicDateNotificationsState();
}

class _CosmicDateNotificationsState
    extends ConsumerState<CosmicDateNotifications> {
  late DateTime _visibleMonth;
  final DateTime _today = DateTime.now();

  @override
  void initState() {
    super.initState();
    _visibleMonth = DateTime(_today.year, _today.month);
  }

  void _stepMonth(int delta) {
    setState(() {
      _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month + delta);
    });
  }

  void _goToday() {
    setState(() => _visibleMonth = DateTime(_today.year, _today.month));
  }

  @override
  Widget build(BuildContext context) {
    final c = CosmicColors.of(context);
    final zh = kitIsChinese(context);
    final notifications = ref.watch(desktopNotificationsProvider);
    final records = notifications.history;
    final dnd = notifications.doNotDisturb;

    return CosmicSurfaceCard(
      colors: c,
      padding: const EdgeInsets.all(CosmicMetrics.spaceM),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            CosmicCalendar(
              colors: c,
              zh: zh,
              today: _today,
              visibleMonth: _visibleMonth,
              onPrevious: () => _stepMonth(-1),
              onNext: () => _stepMonth(1),
              onToday: _goToday,
            ),
            const SizedBox(height: CosmicMetrics.spaceM),
            CosmicDivider(colors: c),
            const SizedBox(height: CosmicMetrics.spaceS),
            Row(
              children: <Widget>[
                Expanded(
                  child: CosmicSectionLabel(
                    text: zh ? '通知' : 'Notifications',
                    colors: c,
                  ),
                ),
                _DndChip(
                  colors: c,
                  zh: zh,
                  enabled: dnd,
                  onTap: () => ref
                      .read(desktopNotificationsProvider.notifier)
                      .toggleDoNotDisturb(),
                ),
                const SizedBox(width: CosmicMetrics.spaceS),
                _ClearAllChip(
                  colors: c,
                  zh: zh,
                  enabled: records.isNotEmpty,
                  onTap: () =>
                      ref.read(desktopNotificationsProvider.notifier).clearAll(),
                ),
              ],
            ),
            if (records.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: CosmicMetrics.spaceL,
                ),
                child: Column(
                  children: <Widget>[
                    BarGlyph(
                      KitIcons.bell,
                      size: 22,
                      color: c.textFaint,
                    ),
                    const SizedBox(height: CosmicMetrics.spaceS),
                    Text(
                      zh ? '暂无通知' : 'No notifications',
                      style: TextStyle(
                        fontSize: CosmicMetrics.fontSize,
                        color: c.textFaint,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ),
              )
            else
              for (final record in records.take(12))
                _NotificationCard(
                  colors: c,
                  note: record.notification,
                  unread: record.unread,
                  onDismiss: () => ref
                      .read(desktopNotificationsProvider.notifier)
                      .dismissFromHistory(record.notification.id),
                  onAction: (key) => ref
                      .read(desktopNotificationsProvider.notifier)
                      .invokeAction(record.notification.id, key),
                  onOpen: () => ref
                      .read(desktopNotificationsProvider.notifier)
                      .invokeDefaultAction(record.notification.id),
                ),
          ],
        ),
      ),
    );
  }
}

/// Month calendar matching `cosmic-applet-time`'s popup: month header with
/// previous, next, and today controls, a Monday-first weekday row, and a 7x6
/// day grid with the current day filled in teal.
class CosmicCalendar extends StatelessWidget {
  const CosmicCalendar({
    required this.colors,
    required this.zh,
    required this.today,
    required this.visibleMonth,
    required this.onPrevious,
    required this.onNext,
    required this.onToday,
    super.key,
  });

  final CosmicColors colors;
  final bool zh;
  final DateTime today;
  final DateTime visibleMonth;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    final monthLabel = zh
        ? '${visibleMonth.year}年${visibleMonth.month}月'
        : '${_kMonths[visibleMonth.month - 1]} ${visibleMonth.year}';
    final weekdays = zh
        ? const <String>['一', '二', '三', '四', '五', '六', '日']
        : const <String>['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final cells = _monthCells(visibleMonth);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onToday,
              child: Text(
                cosmicLongDate(today, chinese: zh),
                style: TextStyle(
                  fontSize: CosmicMetrics.fontTitle,
                  fontWeight: FontWeight.w700,
                  color: c.text,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
            const Spacer(),
            _CalendarArrow(
              colors: c,
              icon: KitIcons.chevronLeft,
              onTap: onPrevious,
            ),
            const SizedBox(width: CosmicMetrics.spaceXS),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onToday,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: CosmicMetrics.spaceS,
                ),
                child: Text(
                  monthLabel,
                  style: TextStyle(
                    fontSize: CosmicMetrics.fontCaption + 0.5,
                    fontWeight: FontWeight.w600,
                    color: c.textMuted,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: CosmicMetrics.spaceXS),
            _CalendarArrow(
              colors: c,
              icon: KitIcons.chevronRight,
              onTap: onNext,
            ),
          ],
        ),
        const SizedBox(height: CosmicMetrics.spaceS),
        Row(
          children: <Widget>[
            for (final label in weekdays)
              Expanded(
                child: Center(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: CosmicMetrics.fontCaption,
                      fontWeight: FontWeight.w700,
                      color: c.textFaint,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: CosmicMetrics.spaceXS),
        for (var row = 0; row < 6; row++)
          Row(
            children: <Widget>[
              for (var col = 0; col < 7; col++)
                Expanded(
                  child: _DayCell(
                    colors: c,
                    day: cells[row * 7 + col],
                    today: today,
                    visibleMonth: visibleMonth,
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.colors,
    required this.day,
    required this.today,
    required this.visibleMonth,
  });

  final CosmicColors colors;
  final DateTime day;
  final DateTime today;
  final DateTime visibleMonth;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    final isToday =
        day.year == today.year && day.month == today.month && day.day == today.day;
    final inMonth = day.month == visibleMonth.month;
    return Padding(
      padding: const EdgeInsets.all(1),
      child: SizedBox(
        height: 30,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: isToday ? c.accent : null,
            borderRadius: BorderRadius.circular(CosmicMetrics.rowRadius - 2),
          ),
          child: Center(
            child: Text(
              '${day.day}',
              style: TextStyle(
                fontSize: CosmicMetrics.fontSize,
                fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                color: isToday
                    ? c.onAccent
                    : (inMonth ? c.text : c.textFaint),
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CalendarArrow extends StatelessWidget {
  const _CalendarArrow({
    required this.colors,
    required this.icon,
    required this.onTap,
  });

  final CosmicColors colors;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: 22,
        height: 22,
        child: Center(
          child: BarGlyph(
            icon,
            size: CosmicMetrics.iconSize,
            color: colors.textMuted,
          ),
        ),
      ),
    );
  }
}

class _NotificationCard extends StatefulWidget {
  const _NotificationCard({
    required this.colors,
    required this.note,
    required this.unread,
    required this.onDismiss,
    required this.onAction,
    required this.onOpen,
  });

  final CosmicColors colors;
  final DesktopNotification note;
  final bool unread;
  final VoidCallback onDismiss;
  final ValueChanged<String> onAction;
  final VoidCallback onOpen;

  @override
  State<_NotificationCard> createState() => _NotificationCardState();
}

class _NotificationCardState extends State<_NotificationCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final note = widget.note;
    final app = note.appName.trim().isNotEmpty ? note.appName.trim() : 'System';
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onOpen,
        child: AnimatedContainer(
          duration: CosmicMetrics.fast,
          curve: CosmicMetrics.easeOut,
          margin: const EdgeInsets.only(top: CosmicMetrics.spaceS),
          padding: const EdgeInsets.all(CosmicMetrics.spaceM),
          decoration: BoxDecoration(
            color: _hovered ? c.hover : c.panel,
            borderRadius: BorderRadius.circular(CosmicMetrics.cardRadius),
            border: Border.all(
              color: widget.unread ? c.accent.withValues(alpha: 0.45) : c.hairline,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: widget.unread ? c.accent : c.textFaint,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: CosmicMetrics.spaceS),
                  Expanded(
                    child: Text(
                      app,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: CosmicMetrics.fontCaption,
                        fontWeight: FontWeight.w700,
                        color: c.textMuted,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                  Text(
                    cosmicRelativeTime(note.timeMs),
                    style: TextStyle(
                      fontSize: CosmicMetrics.fontCaption,
                      color: c.textFaint,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(width: CosmicMetrics.spaceS),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onDismiss,
                    child: BarGlyph(
                      KitIcons.xmark,
                      size: CosmicMetrics.iconSize - 2,
                      color: c.textMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: CosmicMetrics.spaceXS),
              Text(
                note.summary.isNotEmpty ? note.summary : app,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: CosmicMetrics.fontTitle - 0.5,
                  fontWeight: FontWeight.w600,
                  color: c.text,
                  decoration: TextDecoration.none,
                ),
              ),
              if (note.body.isNotEmpty) ...<Widget>[
                const SizedBox(height: 2),
                Text(
                  note.body,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: CosmicMetrics.fontSize,
                    color: c.textMuted,
                    decoration: TextDecoration.none,
                  ),
                ),
              ],
              if (note.actions.isNotEmpty) ...<Widget>[
                const SizedBox(height: CosmicMetrics.spaceS),
                Wrap(
                  spacing: CosmicMetrics.spaceS,
                  runSpacing: CosmicMetrics.spaceS,
                  children: <Widget>[
                    for (final action in note.actions.take(3))
                      if (action.label.trim().isNotEmpty)
                        CosmicActionChip(
                          colors: c,
                          label: action.label,
                          onTap: () => widget.onAction(action.key),
                        ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DndChip extends StatelessWidget {
  const _DndChip({
    required this.colors,
    required this.zh,
    required this.enabled,
    required this.onTap,
  });

  final CosmicColors colors;
  final bool zh;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: CosmicMetrics.spaceS,
          vertical: 4,
        ),
        decoration: BoxDecoration(
          color: enabled ? c.selected : null,
          borderRadius: BorderRadius.circular(CosmicMetrics.pillRadius),
          border: Border.all(color: enabled ? c.accent : c.outline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            BarGlyph(
              enabled ? KitIcons.bellSlash : KitIcons.bell,
              size: CosmicMetrics.iconSize - 2,
              color: enabled ? c.accent : c.textMuted,
            ),
            const SizedBox(width: 4),
            Text(
              zh ? '勿扰' : 'DND',
              style: TextStyle(
                fontSize: CosmicMetrics.fontCaption,
                fontWeight: FontWeight.w600,
                color: enabled ? c.accent : c.textMuted,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClearAllChip extends StatelessWidget {
  const _ClearAllChip({
    required this.colors,
    required this.zh,
    required this.enabled,
    required this.onTap,
  });

  final CosmicColors colors;
  final bool zh;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? onTap : null,
      child: Text(
        zh ? '全部清除' : 'Clear All',
        style: TextStyle(
          fontSize: CosmicMetrics.fontCaption,
          fontWeight: FontWeight.w600,
          color: enabled ? colors.accent : colors.textFaint,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}

const List<String> _kMonths = <String>[
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// Builds 42 Monday-first day cells covering [month].
List<DateTime> _monthCells(DateTime month) {
  final first = DateTime(month.year, month.month, 1);
  final leading = first.weekday - DateTime.monday;
  final start = first.subtract(Duration(days: leading));
  return List<DateTime>.generate(
    42,
    (i) => DateTime(start.year, start.month, start.day + i),
    growable: false,
  );
}
