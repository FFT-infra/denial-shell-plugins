import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/models.dart'
    show DesktopNotification, DesktopNotificationUrgency;
import 'package:denial_flutter_sdk/state.dart'
    show
        DesktopNotificationGroup,
        DesktopNotificationRecord,
        desktopNotificationsProvider;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'plasma_common.dart';
import 'plasma_theme.dart';

/// 1:1 KDE Plasma 6 Breeze notification and calendar panel
/// (`atomId: 'plasma.notifications'`, slot `notificationPanel`).
///
/// The left side is the notification feed with a Do Not Disturb checkbox,
/// Clear History, and grouped Breeze cards; the right side is the Breeze month
/// calendar with the large time and date header, month paging, Today, and a
/// blue selected date.
class PlasmaNotificationPanel extends ConsumerStatefulWidget {
  const PlasmaNotificationPanel({super.key});

  @override
  ConsumerState<PlasmaNotificationPanel> createState() =>
      _PlasmaNotificationPanelState();
}

class _PlasmaNotificationPanelState
    extends ConsumerState<PlasmaNotificationPanel> {
  late DateTime _month;
  late DateTime _selected;
  late DateTime _now;

  @override
  void initState() {
    super.initState();
    final today = DateTime.now();
    _now = today;
    _selected = DateTime(today.year, today.month, today.day);
    _month = DateTime(today.year, today.month);
  }

  void _shiftMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta);
    });
  }

  void _today() {
    final today = DateTime.now();
    setState(() {
      _now = today;
      _selected = DateTime(today.year, today.month, today.day);
      _month = DateTime(today.year, today.month);
    });
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final screenH = MediaQuery.sizeOf(context).height;
    final panelHeight = (screenH - 110.0).clamp(300.0, 528.0).toDouble();
    final calendarPane = _CalendarPane(
      zh: zh,
      now: _now,
      month: _month,
      selected: _selected,
      onPrevious: () => _shiftMonth(-1),
      onNext: () => _shiftMonth(1),
      onToday: _today,
      onSelect: (day) => setState(() => _selected = day),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 520.0) {
          return SizedBox(
            height: panelHeight,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(flex: 5, child: _NotificationFeed(zh: zh)),
                Container(height: 1, color: PlasmaColors.of(context).cardBorder),
                Expanded(flex: 5, child: calendarPane),
              ],
            ),
          );
        }
        return SizedBox(
          height: panelHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(flex: 5, child: _NotificationFeed(zh: zh)),
              Expanded(flex: 4, child: calendarPane),
            ],
          ),
        );
      },
    );
  }
}

class _NotificationFeed extends ConsumerWidget {
  const _NotificationFeed({required this.zh});

  final bool zh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = PlasmaColors.of(context);
    final state = ref.watch(desktopNotificationsProvider);
    final ctrl = ref.read(desktopNotificationsProvider.notifier);
    final groups = state.groups;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          height: PlasmaMetrics.headerHeight,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 10, 0),
            child: Row(
              children: <Widget>[
                BarGlyph(KitIcons.bellFill, size: 14, color: c.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    zh ? '通知' : 'Notifications',
                    style: c.textStyle(size: 12.5, weight: FontWeight.w600),
                  ),
                ),
                if (state.unreadCount > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: c.accent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${state.unreadCount}',
                      style: c.textStyle(
                        size: 9.5,
                        weight: FontWeight.w700,
                        color: c.onAccent,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Container(height: 1, color: c.cardBorder),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
          child: Row(
            children: <Widget>[
              _DndCheck(
                active: state.doNotDisturb,
                zh: zh,
                onTap: ctrl.toggleDoNotDisturb,
              ),
              const Spacer(),
              if (groups.isNotEmpty)
                PlasmaButton(
                  label: zh ? '清除历史' : 'Clear History',
                  height: 26,
                  onTap: () {
                    ctrl
                      ..markAllRead()
                      ..clearAll();
                  },
                ),
            ],
          ),
        ),
        Expanded(
          child: groups.isEmpty
              ? PlasmaEmptyState(
                  icon: KitIcons.bell,
                  message: zh ? '没有通知' : 'No notifications',
                  height: 220,
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
                  itemCount: groups.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, index) => _NotificationCard(
                    group: groups[index],
                    zh: zh,
                    onDismiss: (record) => ctrl.dismissFromHistory(
                      record.notification.id,
                    ),
                    onDismissGroup: (group) =>
                        ctrl.dismissGroupFromHistory(group.key),
                    onActivate: (record) {
                      final notification = record.notification;
                      if (notification.opensApp) {
                        ctrl.invokeDefaultAction(notification.id);
                      }
                    },
                  ),
                ),
        ),
      ],
    );
  }
}

class _DndCheck extends StatelessWidget {
  const _DndCheck({
    required this.active,
    required this.zh,
    required this.onTap,
  });

  final bool active;
  final bool zh;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    return PlasmaTappable(
      onTap: onTap,
      radius: PlasmaMetrics.appletRadius,
      semanticLabel: zh ? '勿扰模式' : 'Do Not Disturb',
      builder: (context, hovered, pressed) {
        return Container(
          height: 26,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: active
                ? c.accentSoft
                : hovered
                ? c.hover
                : const Color(0x00000000),
            borderRadius: BorderRadius.circular(PlasmaMetrics.appletRadius),
            border: Border.all(
              color: active ? c.accent.withValues(alpha: 0.5) : c.cardBorder,
              width: 1,
            ),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 13,
                height: 13,
                decoration: BoxDecoration(
                  color: active ? c.accent : const Color(0x00000000),
                  borderRadius: BorderRadius.circular(3),
                  border: Border.all(
                    color: active ? c.accent : c.outline,
                    width: 1,
                  ),
                ),
                child: active
                    ? Center(
                        child: BarGlyph(
                          KitIcons.checkmark,
                          size: 9,
                          color: c.onAccent,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 7),
              Text(
                zh ? '勿扰模式' : 'Do Not Disturb',
                style: c.textStyle(
                  size: 11,
                  weight: FontWeight.w500,
                  color: active ? c.text : c.subtext,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _NotificationCard extends StatefulWidget {
  const _NotificationCard({
    required this.group,
    required this.zh,
    required this.onDismiss,
    required this.onDismissGroup,
    required this.onActivate,
  });

  final DesktopNotificationGroup group;
  final bool zh;
  final ValueChanged<DesktopNotificationRecord> onDismiss;
  final ValueChanged<DesktopNotificationGroup> onDismissGroup;
  final ValueChanged<DesktopNotificationRecord> onActivate;

  @override
  State<_NotificationCard> createState() => _NotificationCardState();
}

class _NotificationCardState extends State<_NotificationCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    final group = widget.group;
    final newest = group.newest.notification;
    final stacked = group.stacked;
    final critical = newest.urgency == DesktopNotificationUrgency.critical;
    final unread = group.unread;
    final members = group.members;
    final shown = _expanded ? members : members.take(1).toList();

    return Container(
      decoration: BoxDecoration(
        color: c.hover.withValues(alpha: unread ? 0.7 : 0.35),
        borderRadius: BorderRadius.circular(PlasmaMetrics.controlRadius),
        border: Border.all(
          color: critical
              ? c.danger.withValues(alpha: 0.55)
              : c.cardBorder,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (var i = 0; i < shown.length; i++) ...<Widget>[
            if (i > 0) Container(height: 1, color: c.cardBorder),
            _NotificationLine(
              notification: shown[i].notification,
              unread: shown[i].unread,
              onDismiss: () => widget.onDismiss(shown[i]),
              onTap: () => widget.onActivate(shown[i]),
              color: c,
            ),
          ],
          if (stacked)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _expanded = !_expanded),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Container(
                  height: 24,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: c.cardBorder)),
                  ),
                  child: Row(
                    children: <Widget>[
                      BarGlyph(
                        _expanded
                            ? KitIcons.chevronUp
                            : KitIcons.chevronDown,
                        size: 10,
                        color: c.faint,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _expanded
                              ? (widget.zh
                                    ? '收起'
                                    : 'Show less')
                              : (widget.zh
                                    ? '${members.length} 条通知'
                                    : '${members.length} notifications'),
                          style: c.textStyle(size: 10.5, color: c.faint),
                        ),
                      ),
                      if (group.clearable)
                        PlasmaButton(
                          label: widget.zh ? '全部清除' : 'Clear all',
                          height: 20,
                          onTap: () => widget.onDismissGroup(group),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _NotificationLine extends StatelessWidget {
  const _NotificationLine({
    required this.notification,
    required this.unread,
    required this.onDismiss,
    required this.onTap,
    required this.color,
  });

  final DesktopNotification notification;
  final bool unread;
  final VoidCallback onDismiss;
  final VoidCallback onTap;
  final PlasmaColors color;

  @override
  Widget build(BuildContext context) {
    final c = color;
    final title = notification.summary.trim().isEmpty
        ? notification.appName
        : notification.summary;
    final body = notification.body.trim();
    final app = notification.appName.trim().isEmpty
        ? notification.sender
        : notification.appName;
    return PlasmaTappable(
      onTap: onTap,
      radius: PlasmaMetrics.controlRadius,
      semanticLabel: title,
      builder: (context, hovered, pressed) {
        return Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
          color: hovered ? c.hover : const Color(0x00000000),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: c.raised,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: c.cardBorder, width: 1),
                ),
                alignment: Alignment.center,
                child: BarGlyph(
                  unread ? KitIcons.bellFill : KitIcons.bell,
                  size: 14,
                  color: unread ? c.accent : c.subtext,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: c.textStyle(
                              size: 12,
                              weight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          plasmaRelativeTime(notification.timeMs),
                          style: c.textStyle(size: 9.5, color: c.faint),
                        ),
                      ],
                    ),
                    if (body.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          body,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: c.textStyle(
                            size: 11,
                            color: c.subtext,
                            height: 1.3,
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        app,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: c.textStyle(size: 9.5, color: c.faint),
                      ),
                    ),
                  ],
                ),
              ),
              if (notification.clearable)
                PlasmaIconButton(
                  icon: KitIcons.xmark,
                  label: kitIsChinese(context) ? '关闭通知' : 'Dismiss',
                  size: 22,
                  iconSize: 10,
                  onTap: onDismiss,
                ),
            ],
          ),
        );
      },
    );
  }
}

class _CalendarPane extends StatelessWidget {
  const _CalendarPane({
    required this.zh,
    required this.now,
    required this.month,
    required this.selected,
    required this.onPrevious,
    required this.onNext,
    required this.onToday,
    required this.onSelect,
  });

  final bool zh;
  final DateTime now;
  final DateTime month;
  final DateTime selected;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onToday;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = PlasmaColors.of(context);
    final cells = plasmaMonthCells(month, today: now);
    final weekdays = plasmaWeekdayLabels(chinese: zh);
    final selectedDay = selected.year == month.year &&
            selected.month == month.month
        ? selected.day
        : null;

    return Container(
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: c.cardBorder)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              plasmaClock(now),
              style: c.textStyle(size: 30, weight: FontWeight.w300, height: 1),
            ),
            const SizedBox(height: 4),
            Text(
              plasmaLongDate(now, chinese: zh),
              style: c.textStyle(size: 11, color: c.subtext),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    zh
                        ? '${month.year}年${month.month}月'
                        : _monthName(month),
                    style: c.textStyle(size: 12, weight: FontWeight.w600),
                  ),
                ),
                PlasmaIconButton(
                  icon: KitIcons.chevronLeft,
                  label: zh ? '上个月' : 'Previous month',
                  size: 24,
                  iconSize: 11,
                  onTap: onPrevious,
                ),
                PlasmaIconButton(
                  icon: KitIcons.chevronRight,
                  label: zh ? '下个月' : 'Next month',
                  size: 24,
                  iconSize: 11,
                  onTap: onNext,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: <Widget>[
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Center(
                      child: Text(
                        weekdays[i],
                        style: c.textStyle(
                          size: 10,
                          weight: FontWeight.w600,
                          color: c.faint,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 2),
            Expanded(
              child: GridView.count(
                crossAxisCount: 7,
                childAspectRatio: 1.15,
                physics: const NeverScrollableScrollPhysics(),
                children: <Widget>[
                  for (final cell in cells)
                    cell == null
                        ? const SizedBox.shrink()
                        : _DayCell(
                            day: cell.day,
                            today: cell.isToday,
                            selected: selectedDay == cell.day,
                            color: c,
                            onTap: () => onSelect(
                              DateTime(month.year, month.month, cell.day),
                            ),
                          ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: <Widget>[
                PlasmaButton(
                  label: zh ? '今天' : 'Today',
                  height: 26,
                  onTap: onToday,
                ),
                const Spacer(),
                Text(
                  plasmaShortDate(selected, chinese: zh),
                  style: c.textStyle(size: 10.5, color: c.faint),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _monthName(DateTime month) {
    const names = <String>[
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
    return '${names[month.month - 1]} ${month.year}';
  }
}

class _DayCell extends StatefulWidget {
  const _DayCell({
    required this.day,
    required this.today,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final int day;
  final bool today;
  final bool selected;
  final PlasmaColors color;
  final VoidCallback onTap;

  @override
  State<_DayCell> createState() => _DayCellState();
}

class _DayCellState extends State<_DayCell> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.color;
    final fill = widget.selected
        ? c.accent
        : _hovered
        ? c.hover
        : const Color(0x00000000);
    final ink = widget.selected
        ? c.onAccent
        : widget.today
        ? c.accent
        : c.text;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.all(1.5),
          child: AnimatedContainer(
            duration: PlasmaMetrics.fast,
            curve: PlasmaMetrics.curve,
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(PlasmaMetrics.appletRadius),
              border: Border.all(
                color: widget.today && !widget.selected
                    ? c.accent.withValues(alpha: 0.55)
                    : const Color(0x00000000),
                width: 1,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              '${widget.day}',
              style: c.textStyle(
                size: 11,
                weight: widget.selected || widget.today
                    ? FontWeight.w600
                    : FontWeight.w400,
                color: ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
