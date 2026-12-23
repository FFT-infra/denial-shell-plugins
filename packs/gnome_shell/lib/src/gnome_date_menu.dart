import 'package:denial_design/kit_icons.dart' show BarGlyph, KitIcons;
import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_flutter_sdk/models.dart' show DesktopNotification;
import 'package:denial_flutter_sdk/state.dart' show desktopNotificationsProvider;
import 'package:denial_services/shell_pack_helpers.dart'
    show cachedWeatherSummary;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'gnome_theme.dart';

/// 1:1 GNOME 46/47/48 Centered Dual-Pane Date and Notification Popover
/// (`js/ui/dateMenu.js`, `gnome-shell-sass/widgets/_calendar.scss`):
/// - Left pane (`340px`): Live notification feed with per-card dismiss, empty
///   bell placeholder, and bottom bar with Do Not Disturb Adwaita switch + Clear
/// - Vertical 1px Adwaita hairline divider
/// - Right pane (`260px`): Large weekday + date hero header, interactive Month
///   Calendar grid with circular blue Today marker and month step arrows, plus
///   a compact Weather summary card
class GnomeDateMenuPanel extends ConsumerStatefulWidget {
  const GnomeDateMenuPanel({
    this.options = const <String, Object?>{},
    super.key,
  });

  final Map<String, Object?> options;

  @override
  ConsumerState<GnomeDateMenuPanel> createState() => _GnomeDateMenuPanelState();
}

class _GnomeDateMenuPanelState extends ConsumerState<GnomeDateMenuPanel> {
  final DateTime _today = DateTime.now();
  late DateTime _visibleMonth;
  late DateTime _selectedDay;

  @override
  void initState() {
    super.initState();
    _visibleMonth = DateTime(_today.year, _today.month);
    _selectedDay = DateTime(_today.year, _today.month, _today.day);
  }

  void _stepMonth(int delta) {
    setState(() {
      _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month + delta);
    });
  }

  void _selectToday() {
    setState(() {
      _visibleMonth = DateTime(_today.year, _today.month);
      _selectedDay = DateTime(_today.year, _today.month, _today.day);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = GnomeColors.of(context);
    final zh = kitIsChinese(context);
    final state = ref.watch(desktopNotificationsProvider);
    final notifier = ref.read(desktopNotificationsProvider.notifier);

    final notificationsPane = _NotificationsPane(
      colors: c,
      zh: zh,
      records: state.history
          .map((r) => r.notification)
          .toList(growable: false),
      dnd: state.doNotDisturb,
      onToggleDnd: (_) => notifier.toggleDoNotDisturb(),
      onClearAll: state.history.isEmpty ? null : notifier.clearAll,
      onDismissItem: notifier.dismissFromHistory,
    );
    final calendarPane = _CalendarPane(
      colors: c,
      zh: zh,
      today: _today,
      visibleMonth: _visibleMonth,
      selectedDay: _selectedDay,
      onPrevious: () => _stepMonth(-1),
      onNext: () => _stepMonth(1),
      onSelectToday: _selectToday,
      onSelectDay: (d) => setState(() => _selectedDay = d),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 520.0;
        return GnomePopoverSurface(
          colors: c,
          padding: EdgeInsets.all(narrow ? 14 : 18),
          child: narrow
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    calendarPane,
                    Container(
                      height: 1,
                      margin: const EdgeInsets.symmetric(vertical: 14),
                      color: c.divider,
                    ),
                    notificationsPane,
                  ],
                )
              : IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Expanded(flex: 12, child: notificationsPane),
                      Container(
                        width: 1,
                        margin: const EdgeInsets.symmetric(horizontal: 16),
                        color: c.divider,
                      ),
                      Expanded(flex: 10, child: calendarPane),
                    ],
                  ),
                ),
        );
      },
    );
  }
}

class _NotificationsPane extends StatelessWidget {
  const _NotificationsPane({
    required this.colors,
    required this.zh,
    required this.records,
    required this.dnd,
    required this.onToggleDnd,
    required this.onClearAll,
    required this.onDismissItem,
  });

  final GnomeColors colors;
  final bool zh;
  final List<DesktopNotification> records;
  final bool dnd;
  final ValueChanged<bool> onToggleDnd;
  final VoidCallback? onClearAll;
  final ValueChanged<int> onDismissItem;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 300, maxHeight: 420),
          child: records.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      BarGlyph(
                        dnd ? KitIcons.bellSlash : KitIcons.bell,
                        size: 40,
                        color: c.faint.withValues(alpha: 0.65),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        zh ? '没有通知' : 'No Notifications',
                        style: TextStyle(
                          fontSize: 15.0,
                          fontWeight: FontWeight.w600,
                          color: c.subtext,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  itemCount: records.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, i) => _NotificationCard(
                    colors: c,
                    zh: zh,
                    item: records[i],
                    onDismiss: () => onDismissItem(records[i].id),
                  ),
                ),
        ),
        const SizedBox(height: 14),
        Container(height: 1, color: c.divider),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            Text(
              zh ? '勿扰模式' : 'Do Not Disturb',
              style: TextStyle(
                fontSize: 13.0,
                fontWeight: FontWeight.w500,
                color: c.text,
                decoration: TextDecoration.none,
              ),
            ),
            const SizedBox(width: 10),
            GnomeSwitch(colors: c, value: dnd, onChanged: onToggleDnd),
            const Spacer(),
            _GnomePillTextButton(
              colors: c,
              label: zh ? '清除' : 'Clear',
              onTap: onClearAll,
            ),
          ],
        ),
      ],
    );
  }
}

class _NotificationCard extends StatefulWidget {
  const _NotificationCard({
    required this.colors,
    required this.zh,
    required this.item,
    required this.onDismiss,
  });

  final GnomeColors colors;
  final bool zh;
  final DesktopNotification item;
  final VoidCallback onDismiss;

  @override
  State<_NotificationCard> createState() => _NotificationCardState();
}

class _NotificationCardState extends State<_NotificationCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final item = widget.item;
    final stamp = gnomeRelativeTime(item.timeMs, zh: widget.zh);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: GnomeMetrics.fast,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _hovered ? c.cardHover : c.cardBg,
          borderRadius: BorderRadius.circular(GnomeMetrics.cardRadius),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                BarGlyph(KitIcons.bell, size: 13, color: c.accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    item.appName.isNotEmpty
                        ? item.appName
                        : (widget.zh ? '系统通知' : 'System'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: c.subtext,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
                if (stamp.isNotEmpty) ...<Widget>[
                  Text(
                    stamp,
                    style: TextStyle(
                      fontSize: 11.0,
                      color: c.faint,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                GnomeCircleIconButton(
                  colors: c,
                  icon: KitIcons.xmark,
                  size: 22,
                  iconSize: 11,
                  onTap: widget.onDismiss,
                ),
              ],
            ),
            if (item.summary.isNotEmpty) ...<Widget>[
              const SizedBox(height: 5),
              Text(
                item.summary,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.0,
                  fontWeight: FontWeight.w600,
                  color: c.text,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
            if (item.body.isNotEmpty) ...<Widget>[
              const SizedBox(height: 3),
              Text(
                item.body,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.0,
                  color: c.subtext,
                  height: 1.35,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CalendarPane extends StatelessWidget {
  const _CalendarPane({
    required this.colors,
    required this.zh,
    required this.today,
    required this.visibleMonth,
    required this.selectedDay,
    required this.onPrevious,
    required this.onNext,
    required this.onSelectToday,
    required this.onSelectDay,
  });

  final GnomeColors colors;
  final bool zh;
  final DateTime today;
  final DateTime visibleMonth;
  final DateTime selectedDay;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onSelectToday;
  final ValueChanged<DateTime> onSelectDay;

  static const List<String> _enWeekdays = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static const List<String> _enMonths = <String>[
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

  @override
  Widget build(BuildContext context) {
    final c = colors;
    final weekdayLabel = zh
        ? '星期${'一二三四五六日'[today.weekday - 1]}'
        : _enWeekdays[today.weekday - 1];
    final dateLabel = zh
        ? '${today.year}年${today.month}月${today.day}日'
        : '${_enMonths[today.month - 1]} ${today.day}, ${today.year}';
    final monthHeader = zh
        ? '${visibleMonth.year}年${visibleMonth.month}月'
        : '${_enMonths[visibleMonth.month - 1]} ${visibleMonth.year}';
    final dayHeaders = zh
        ? const <String>['一', '二', '三', '四', '五', '六', '日']
        : const <String>['M', 'T', 'W', 'T', 'F', 'S', 'S'];

    final firstOfMonth = DateTime(visibleMonth.year, visibleMonth.month, 1);
    final leadingBlanks = firstOfMonth.weekday - 1;
    final daysInMonth = DateTime(
      visibleMonth.year,
      visibleMonth.month + 1,
      0,
    ).day;
    final totalCells = ((leadingBlanks + daysInMonth + 6) ~/ 7) * 7;
    final weather = cachedWeatherSummary;
    final weatherText = weather == null
        ? ''
        : '${weather.tempC}°C ${weather.condition}';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onSelectToday,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                weekdayLabel,
                style: TextStyle(
                  fontSize: 13.0,
                  fontWeight: FontWeight.w600,
                  color: c.subtext,
                  decoration: TextDecoration.none,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                dateLabel,
                style: TextStyle(
                  fontSize: 19.0,
                  fontWeight: FontWeight.w700,
                  color: c.text,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: <Widget>[
            GnomeCircleIconButton(
              colors: c,
              icon: KitIcons.chevronLeft,
              size: 28,
              iconSize: 12,
              onTap: onPrevious,
            ),
            Expanded(
              child: Text(
                monthHeader,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: c.text,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
            GnomeCircleIconButton(
              colors: c,
              icon: KitIcons.chevronRight,
              size: 28,
              iconSize: 12,
              onTap: onNext,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: <Widget>[
            for (final h in dayHeaders)
              Expanded(
                child: Text(
                  h,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.0,
                    fontWeight: FontWeight.w600,
                    color: c.faint,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (var row = 0; row < totalCells ~/ 7; row++)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Row(
              children: <Widget>[
                for (var col = 0; col < 7; col++)
                  _dayCell(
                    c: c,
                    dayOffset: row * 7 + col - leadingBlanks + 1,
                    daysInMonth: daysInMonth,
                  ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: c.cardBg,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: <Widget>[
              BarGlyph(KitIcons.sunMax, size: 16, color: c.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  weatherText.isNotEmpty
                      ? weatherText
                      : (zh ? '今日日程已就绪' : 'No events today'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: c.text,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _dayCell({
    required GnomeColors c,
    required int dayOffset,
    required int daysInMonth,
  }) {
    if (dayOffset < 1 || dayOffset > daysInMonth) {
      return const Expanded(child: SizedBox(height: 30));
    }
    final date = DateTime(visibleMonth.year, visibleMonth.month, dayOffset);
    final isToday =
        date.year == today.year &&
        date.month == today.month &&
        date.day == today.day;
    final isSelected =
        date.year == selectedDay.year &&
        date.month == selectedDay.month &&
        date.day == selectedDay.day;

    final bg = isToday
        ? c.accent
        : isSelected
        ? c.buttonHover
        : const Color(0x00000000);
    final fg = isToday ? c.onAccent : c.text;

    return Expanded(
      child: Center(
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onSelectDay(date),
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Text(
                '$dayOffset',
                style: TextStyle(
                  fontSize: 12.0,
                  fontWeight: isToday || isSelected
                      ? FontWeight.w700
                      : FontWeight.w500,
                  color: fg,
                  decoration: TextDecoration.none,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GnomePillTextButton extends StatefulWidget {
  const _GnomePillTextButton({
    required this.colors,
    required this.label,
    required this.onTap,
  });

  final GnomeColors colors;
  final String label;
  final VoidCallback? onTap;

  @override
  State<_GnomePillTextButton> createState() => _GnomePillTextButtonState();
}

class _GnomePillTextButtonState extends State<_GnomePillTextButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final enabled = widget.onTap != null;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: GnomeMetrics.fast,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: enabled
                ? (_hovered ? c.buttonHover : c.buttonBg)
                : c.buttonBg.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(GnomeMetrics.pillRadius),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: enabled ? c.text : c.faint,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ),
    );
  }
}
