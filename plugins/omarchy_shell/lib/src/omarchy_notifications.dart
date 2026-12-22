import 'package:denial_design/kit_icons.dart' show KitGlyph, KitIcons;
import 'package:denial_flutter_sdk/models.dart' show DesktopNotificationUrgency;
import 'package:denial_flutter_sdk/state.dart'
    show DesktopNotificationGroup, desktopNotificationsProvider;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'omarchy_theme.dart';

/// 1:1 Mako notification centre: square zero-radius cards with a 2px
/// urgency-coloured left bar, a DND toggle and Clear All control, and a
/// monospace month calendar under the history.
class OmarchyNotificationSurface extends ConsumerStatefulWidget {
  const OmarchyNotificationSurface({this.embedded = false, super.key});

  final bool embedded;

  @override
  ConsumerState<OmarchyNotificationSurface> createState() =>
      _OmarchyNotificationSurfaceState();
}

class _OmarchyNotificationSurfaceState
    extends ConsumerState<OmarchyNotificationSurface> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    final zh = omarchyChinese(context);
    final state = ref.watch(desktopNotificationsProvider);
    final groups = state.groups;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _Header(
          zh: zh,
          count: state.unreadCount,
          dnd: state.doNotDisturb,
          hasGroups: groups.isNotEmpty,
          onDnd: () => ref
              .read(desktopNotificationsProvider.notifier)
              .toggleDoNotDisturb(),
          onClear: () {
            final notifier = ref.read(desktopNotificationsProvider.notifier);
            notifier
              ..markAllRead()
              ..clearAll();
          },
        ),
        Container(height: 1, color: c.outline),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 240),
          child: groups.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 22),
                  child: _EmptyState(zh: zh),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.all(OmarchyMetrics.spaceXxl),
                  itemCount: groups.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: OmarchyMetrics.spaceLg),
                  itemBuilder: (context, index) => _MakoCard(
                    group: groups[index],
                    zh: zh,
                  ),
                ),
        ),
        Container(height: 1, color: c.outline),
        Padding(
          padding: const EdgeInsets.all(OmarchyMetrics.spaceXxl),
          child: _MonthCalendar(
            zh: zh,
            month: _month,
            onPrevious: () => setState(
              () => _month = DateTime(_month.year, _month.month - 1),
            ),
            onNext: () =>
                setState(() => _month = DateTime(_month.year, _month.month + 1)),
          ),
        ),
      ],
    );
    if (widget.embedded) return content;
    return OmarchyPanel(
      color: c.background,
      borderColor: c.accent.withValues(alpha: 0.85),
      child: content,
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.zh,
    required this.count,
    required this.dnd,
    required this.hasGroups,
    required this.onDnd,
    required this.onClear,
  });

  final bool zh;
  final int count;
  final bool dnd;
  final bool hasGroups;
  final VoidCallback onDnd;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: OmarchyMetrics.spaceXxl),
      color: c.panel,
      child: Row(
        children: <Widget>[
          Text(
            zh ? '通知' : 'NOTIFICATIONS',
            style: c.textStyle(
              size: OmarchyMetrics.fontBody,
              weight: FontWeight.w700,
              color: c.text,
              letterSpacing: 0.9,
            ),
          ),
          if (count > 0) ...<Widget>[
            const SizedBox(width: OmarchyMetrics.spaceMd),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: OmarchyMetrics.spaceSm,
                vertical: 1,
              ),
              color: c.accent,
              child: Text(
                '$count',
                style: c.textStyle(
                  size: OmarchyMetrics.fontCaption,
                  weight: FontWeight.w700,
                  color: c.onAccent,
                ),
              ),
            ),
          ],
          const Spacer(),
          OmarchyButton(
            padding: const EdgeInsets.symmetric(
              horizontal: OmarchyMetrics.spaceMd,
              vertical: OmarchyMetrics.spaceXxs,
            ),
            active: dnd,
            accent: true,
            semanticLabel: zh ? '勿扰模式' : 'Do Not Disturb',
            onTap: onDnd,
            child: Text(
              dnd ? '[x] DND' : '[ ] DND',
              style: c.textStyle(
                size: OmarchyMetrics.fontCaption,
                weight: FontWeight.w700,
                color: dnd ? c.onAccent : c.subtext,
              ),
            ),
          ),
          const SizedBox(width: OmarchyMetrics.spaceSm),
          if (hasGroups)
            OmarchyButton(
              padding: const EdgeInsets.symmetric(
                horizontal: OmarchyMetrics.spaceMd,
                vertical: OmarchyMetrics.spaceXxs,
              ),
              semanticLabel: zh ? '全部清除' : 'Clear All',
              onTap: onClear,
              child: Text(
                zh ? '全部清除' : 'CLEAR ALL',
                style: c.textStyle(
                  size: OmarchyMetrics.fontCaption,
                  weight: FontWeight.w700,
                  color: c.accent,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MakoCard extends StatelessWidget {
  const _MakoCard({required this.group, required this.zh});

  final DesktopNotificationGroup group;
  final bool zh;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    final newest = group.newest;
    final notification = newest.notification;
    final urgency = notification.urgency;
    final barColor = switch (urgency) {
      DesktopNotificationUrgency.critical => c.red,
      DesktopNotificationUrgency.low => c.faint,
      DesktopNotificationUrgency.normal => c.accent,
    };
    final app = notification.appName.trim().isEmpty
        ? notification.sender
        : notification.appName;
    return Consumer(
      builder: (context, ref, _) => Container(
        decoration: BoxDecoration(
          color: c.panel,
          border: Border(
            left: BorderSide(color: barColor, width: 2),
            top: BorderSide(color: c.borderNormal, width: 1),
            right: BorderSide(color: c.borderNormal, width: 1),
            bottom: BorderSide(color: c.borderNormal, width: 1),
          ),
        ),        padding: const EdgeInsets.fromLTRB(
          OmarchyMetrics.spaceXxl,
          OmarchyMetrics.spaceMd,
          OmarchyMetrics.spaceLg,
          OmarchyMetrics.spaceMd,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                KitGlyph(KitIcons.bellFill, size: 11, color: barColor),
                const SizedBox(width: OmarchyMetrics.spaceSm),
                Expanded(
                  child: Text(
                    app.isEmpty ? (zh ? '通知' : 'NOTIFICATION') : app,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: c.textStyle(
                      size: OmarchyMetrics.fontCaption,
                      weight: FontWeight.w700,
                      color: c.faint,
                      letterSpacing: 0.7,
                    ),
                  ),
                ),
                Text(
                  omarchyRelativeTime(notification.timeMs),
                  style: c.textStyle(
                    size: OmarchyMetrics.fontCaption,
                    weight: FontWeight.w700,
                    color: c.faint,
                  ),
                ),
                const SizedBox(width: OmarchyMetrics.spaceSm),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _dismissGroup(ref),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: KitGlyph(KitIcons.xmark, size: 10, color: c.faint),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: OmarchyMetrics.spaceSm),
            Text(
              notification.summary.isEmpty
                  ? (zh ? '通知' : 'Notification')
                  : notification.summary,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: c.textStyle(
                size: OmarchyMetrics.fontBody,
                weight: FontWeight.w700,
                color: c.text,
              ),
            ),
            if (notification.body.isNotEmpty) ...<Widget>[
              const SizedBox(height: OmarchyMetrics.spaceXs),
              Text(
                notification.body,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: c.textStyle(
                  size: OmarchyMetrics.fontSmall,
                  color: c.subtext,
                ),
              ),
            ],
            if (group.stacked) ...<Widget>[
              const SizedBox(height: OmarchyMetrics.spaceSm),
              Text(
                zh
                    ? '${group.members.length} 条同类通知'
                    : '${group.members.length} STACKED',
                style: c.textStyle(
                  size: OmarchyMetrics.fontCaption,
                  weight: FontWeight.w700,
                  color: c.accent,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _dismissGroup(WidgetRef ref) {
    final notifier = ref.read(desktopNotificationsProvider.notifier);
    for (final record in group.members) {
      notifier.dismissFromHistory(record.notification.id);
    }
    final summary = group.summary;
    if (summary != null) notifier.dismissFromHistory(summary.notification.id);
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.zh});

  final bool zh;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          KitGlyph(KitIcons.bell, size: 28, color: c.outline),
          const SizedBox(height: OmarchyMetrics.spaceMd),
          Text(
            zh ? '暂无通知' : 'NO NOTIFICATIONS',
            style: c.textStyle(
              size: OmarchyMetrics.fontSmall,
              weight: FontWeight.w700,
              color: c.faint,
              letterSpacing: 0.8,
            ),
          ),
        ],
      ),
    );
  }
}

class _MonthCalendar extends StatelessWidget {
  const _MonthCalendar({
    required this.zh,
    required this.month,
    required this.onPrevious,
    required this.onNext,
  });

  final bool zh;
  final DateTime month;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    final now = DateTime.now();
    final first = DateTime(month.year, month.month, 1);
    final days = DateTime(month.year, month.month + 1, 0).day;
    final leading = (first.weekday + 6) % 7;
    final cells = <int?>[
      for (var i = 0; i < leading; i++) null,
      for (var d = 1; d <= days; d++) d,
    ];
    final labels = zh
        ? const <String>['一', '二', '三', '四', '五', '六', '日']
        : const <String>['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];
    return Container(
      padding: const EdgeInsets.all(OmarchyMetrics.spaceSm),
      decoration: BoxDecoration(
        color: c.panel,
        border: Border.all(color: c.borderNormal, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              _CalendarStep(
                icon: KitIcons.chevronLeft,
                onTap: onPrevious,
              ),
              Expanded(
                child: Text(
                  '${month.year} / ${month.month.toString().padLeft(2, '0')}',
                  textAlign: TextAlign.center,
                  style: c.textStyle(
                    size: OmarchyMetrics.fontBody,
                    weight: FontWeight.w700,
                    color: c.text,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              _CalendarStep(icon: KitIcons.chevronRight, onTap: onNext),
            ],
          ),
          const SizedBox(height: OmarchyMetrics.spaceSm),
          LayoutBuilder(
            builder: (context, box) {
              const gap = 2.0;
              final cellW = (box.maxWidth - gap * 6) / 7;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      for (var i = 0; i < labels.length; i++) ...<Widget>[
                        if (i > 0) const SizedBox(width: gap),
                        SizedBox(
                          width: cellW,
                          child: Text(
                            labels[i],
                            textAlign: TextAlign.center,
                            style: c.textStyle(
                              size: OmarchyMetrics.fontCaption,
                              weight: FontWeight.w700,
                              color: c.faint,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: OmarchyMetrics.spaceXs),
                  Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: <Widget>[
                      for (final day in cells)
                        _CalendarCell(
                          day: day,
                          width: cellW,
                          today: day != null &&
                              day == now.day &&
                              month.year == now.year &&
                              month.month == now.month,
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CalendarStep extends StatelessWidget {
  const _CalendarStep({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Padding(
          padding: const EdgeInsets.all(OmarchyMetrics.spaceSm),
          child: KitGlyph(icon, size: 11, color: c.subtext),
        ),
      ),
    );
  }
}

class _CalendarCell extends StatelessWidget {
  const _CalendarCell({
    required this.day,
    required this.width,
    required this.today,
  });

  final int? day;
  final double width;
  final bool today;

  @override
  Widget build(BuildContext context) {
    final c = OmarchyColors.of(context);
    return Container(
      width: width,
      height: 20,
      alignment: Alignment.center,
      color: today ? c.accent : const Color(0x00000000),
      child: Text(
        day == null ? '' : '$day',
        style: c.textStyle(
          size: OmarchyMetrics.fontSmall,
          weight: today ? FontWeight.w700 : FontWeight.w500,
          color: today
              ? c.onAccent
              : day == null
              ? c.faint
              : c.subtext,
        ),
      ),
    );
  }
}
