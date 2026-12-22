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

import 'noctalia_common.dart';
import 'noctalia_theme.dart';

/// 1:1 Noctalia right-edge notification and calendar drawer (380px).
///
/// DND toggle, Clear All, grouped accent-bordered notification cards, and an
/// interactive month calendar, mirroring the upstream attached notification
/// panel.
class NoctaliaNotificationSurface extends ConsumerStatefulWidget {
  const NoctaliaNotificationSurface({this.embedded = false, super.key});

  final bool embedded;

  @override
  ConsumerState<NoctaliaNotificationSurface> createState() =>
      _NoctaliaNotificationSurfaceState();
}

class _NoctaliaNotificationSurfaceState
    extends ConsumerState<NoctaliaNotificationSurface> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  Widget build(BuildContext context) {
    final c = NoctaliaColors.of(context);
    final zh = kitIsChinese(context);
    final state = ref.watch(desktopNotificationsProvider);
    final groups = state.groups;
    return Padding(
      padding: EdgeInsets.all(
        widget.embedded ? 0 : NoctaliaMetrics.panelPadding,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  zh ? '通知' : 'Notifications',
                  style: TextStyle(
                    fontSize: NoctaliaMetrics.fontHeader - 2,
                    fontWeight: FontWeight.w700,
                    color: c.text,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              if (state.unreadCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: c.accent,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    '${state.unreadCount}',
                    style: TextStyle(
                      fontSize: NoctaliaMetrics.fontMini,
                      fontWeight: FontWeight.w700,
                      color: c.onAccent,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: NoctaliaMetrics.spaceSm),
          Row(
            children: <Widget>[
              _DndPill(
                color: c,
                zh: zh,
                active: state.doNotDisturb,
                onTap: () => ref
                    .read(desktopNotificationsProvider.notifier)
                    .toggleDoNotDisturb(),
              ),
              const Spacer(),
              if (groups.isNotEmpty)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    final notifier = ref.read(
                      desktopNotificationsProvider.notifier,
                    );
                    notifier
                      ..markAllRead()
                      ..clearAll();
                  },
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      child: Text(
                        zh ? '全部清除' : 'Clear All',
                        style: TextStyle(
                          fontSize: NoctaliaMetrics.fontMini,
                          fontWeight: FontWeight.w600,
                          color: c.accent,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: NoctaliaMetrics.spaceMd),
          if (groups.isEmpty)
            _EmptyState(color: c, zh: zh)
          else
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (var i = 0; i < groups.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(height: NoctaliaMetrics.spaceSm),
                  _NotificationCard(
                    group: groups[i],
                    color: c,
                    zh: zh,
                  ),
                ],
              ],
            ),
          const SizedBox(height: NoctaliaMetrics.spaceMd),
          _MonthCalendar(
            color: c,
            month: _month,
            onPrevious: () => setState(
              () => _month = DateTime(_month.year, _month.month - 1),
            ),
            onNext: () => setState(
              () => _month = DateTime(_month.year, _month.month + 1),
            ),
          ),
        ],
      ),
    );
  }
}

class _DndPill extends StatelessWidget {
  const _DndPill({
    required this.color,
    required this.zh,
    required this.active,
    required this.onTap,
  });

  final NoctaliaColors color;
  final bool zh;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: AnimatedContainer(
          duration: NoctaliaMetrics.fast,
          curve: NoctaliaMetrics.spatial,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: active ? color.accent : color.surface.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: active ? color.accent : color.cardBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              BarGlyph(
                active ? KitIcons.bellSlash : KitIcons.bell,
                size: 12,
                color: active ? color.onAccent : color.textMuted,
              ),
              const SizedBox(width: NoctaliaMetrics.spaceXs + 1),
              Text(
                zh ? '勿扰' : 'DND',
                style: TextStyle(
                  fontSize: NoctaliaMetrics.fontMini,
                  fontWeight: FontWeight.w600,
                  color: active ? color.onAccent : color.textMuted,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotificationCard extends StatefulWidget {
  const _NotificationCard({
    required this.group,
    required this.color,
    required this.zh,
  });

  final DesktopNotificationGroup group;
  final NoctaliaColors color;
  final bool zh;

  @override
  State<_NotificationCard> createState() => _NotificationCardState();
}

class _NotificationCardState extends State<_NotificationCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.color;
    final group = widget.group;
    final newest = group.newest;
    final notification = newest.notification;
    final urgency = notification.urgency;
    final borderColor = switch (urgency) {
      DesktopNotificationUrgency.critical => c.danger,
      DesktopNotificationUrgency.low => c.cardBorder,
      DesktopNotificationUrgency.normal => c.accent.withValues(alpha: 0.45),
    };
    return Consumer(
      builder: (context, ref, _) {
        return MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: AnimatedContainer(
            duration: NoctaliaMetrics.fast,
            curve: NoctaliaMetrics.spatial,
            padding: const EdgeInsets.all(NoctaliaMetrics.cardPadding - 2),
            decoration: BoxDecoration(
              color: _hovered ? Color.lerp(c.cardBg, c.accent, 0.06) : c.cardBg,
              borderRadius: BorderRadius.circular(13),
              border: Border(
                left: BorderSide(color: borderColor, width: 3),
                top: BorderSide(color: c.cardBorder),
                right: BorderSide(color: c.cardBorder),
                bottom: BorderSide(color: c.cardBorder),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    BarGlyph(KitIcons.bellFill, size: 12, color: c.accent),
                    const SizedBox(width: NoctaliaMetrics.spaceXs + 1),
                    Expanded(
                      child: Text(
                        notification.appName.isEmpty
                            ? notification.sender
                            : notification.appName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: NoctaliaMetrics.fontMini,
                          fontWeight: FontWeight.w700,
                          color: c.textFaint,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                    Text(
                      noctaliaRelativeTime(notification.timeMs),
                      style: TextStyle(
                        fontSize: NoctaliaMetrics.fontMini,
                        color: c.textFaint,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    const SizedBox(width: NoctaliaMetrics.spaceXs),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _dismissGroup(ref),
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: BarGlyph(
                          KitIcons.xmark,
                          size: 11,
                          color: c.textFaint,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: NoctaliaMetrics.spaceXs + 1),
                Text(
                  notification.summary.isEmpty
                      ? (widget.zh ? '通知' : 'Notification')
                      : notification.summary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: NoctaliaMetrics.fontCaption,
                    fontWeight: FontWeight.w600,
                    color: c.text,
                    decoration: TextDecoration.none,
                  ),
                ),
                if (notification.body.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    notification.body,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: NoctaliaMetrics.fontMini,
                      color: c.textMuted,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
                if (group.stacked) ...<Widget>[
                  const SizedBox(height: NoctaliaMetrics.spaceXs + 1),
                  Text(
                    widget.zh
                        ? '${group.members.length} 条相关通知'
                        : '${group.members.length} related notifications',
                    style: TextStyle(
                      fontSize: NoctaliaMetrics.fontMini,
                      fontWeight: FontWeight.w600,
                      color: c.accent,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  void _dismissGroup(WidgetRef ref) {
    final notifier = ref.read(desktopNotificationsProvider.notifier);
    for (final record in widget.group.members) {
      notifier.dismissFromHistory(record.notification.id);
    }
    final summary = widget.group.summary;
    if (summary != null) {
      notifier.dismissFromHistory(summary.notification.id);
    }
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.color, required this.zh});

  final NoctaliaColors color;
  final bool zh;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          BarGlyph(KitIcons.bell, size: 30, color: color.textFaint),
          const SizedBox(height: NoctaliaMetrics.spaceSm),
          Text(
            zh ? '暂无通知' : 'No notifications',
            style: TextStyle(
              fontSize: NoctaliaMetrics.fontCaption,
              color: color.textMuted,
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    );
  }
}

class _MonthCalendar extends StatelessWidget {
  const _MonthCalendar({
    required this.color,
    required this.month,
    required this.onPrevious,
    required this.onNext,
  });

  final NoctaliaColors color;
  final DateTime month;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final first = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leading = (first.weekday + 6) % 7;
    final cells = <int?>[
      for (var i = 0; i < leading; i++) null,
      for (var d = 1; d <= daysInMonth; d++) d,
    ];
    final zh = kitIsChinese(context);
    const weekdaysEn = <String>['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final weekdaysZh = <String>['一', '二', '三', '四', '五', '六', '日'];
    final labels = zh ? weekdaysZh : weekdaysEn;
    return Container(
      padding: const EdgeInsets.all(NoctaliaMetrics.cardPadding),
      decoration: BoxDecoration(
        color: color.cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.cardBorder, width: 1),
      ),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onPrevious,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: BarGlyph(
                    KitIcons.chevronLeft,
                    size: 12,
                    color: color.textMuted,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  '${month.year} / ${month.month.toString().padLeft(2, '0')}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: NoctaliaMetrics.fontCaption,
                    fontWeight: FontWeight.w700,
                    color: color.text,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onNext,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: BarGlyph(
                    KitIcons.chevronRight,
                    size: 12,
                    color: color.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: NoctaliaMetrics.spaceXs),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: <Widget>[
              for (final label in labels)
                SizedBox(
                  width: 20,
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: color.textFaint,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: NoctaliaMetrics.spaceXs),
          Wrap(
            spacing: 2,
            runSpacing: 2,
            children: <Widget>[
              for (final day in cells)
                SizedBox(
                  width: 20,
                  height: 20,
                  child: Center(
                    child: Container(
                      width: 19,
                      height: 19,
                      decoration: BoxDecoration(
                        color:
                            day == now.day &&
                                month.year == now.year &&
                                month.month == now.month
                            ? color.accent
                            : const Color(0x00000000),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        day == null ? '' : '$day',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w500,
                          color:
                              day == now.day &&
                                  month.year == now.year &&
                                  month.month == now.month
                              ? color.onAccent
                              : color.textMuted,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Compact notification feed embedded inside the drawer's Control and System
/// tabs (newest first, capped at [limit]).
class NoctaliaEmbeddedNotifications extends ConsumerWidget {
  const NoctaliaEmbeddedNotifications({this.limit = 4, super.key});

  final int limit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = NoctaliaColors.of(context);
    final zh = kitIsChinese(context);
    final groups = ref.watch(desktopNotificationsProvider).groups;
    if (groups.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(NoctaliaMetrics.cardPadding),
        decoration: BoxDecoration(
          color: c.cardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c.cardBorder, width: 1),
        ),
        child: Text(
          zh ? '暂无通知' : 'No notifications',
          style: TextStyle(
            fontSize: NoctaliaMetrics.fontMini,
            color: c.textFaint,
            decoration: TextDecoration.none,
          ),
        ),
      );
    }
    final visible = groups.take(limit).toList();
    return Column(
      children: <Widget>[
        for (final group in visible)
          Padding(
            padding: const EdgeInsets.only(bottom: NoctaliaMetrics.spaceSm),
            child: _EmbeddedRow(group: group, color: c),
          ),
      ],
    );
  }
}

class _EmbeddedRow extends StatelessWidget {
  const _EmbeddedRow({required this.group, required this.color});

  final DesktopNotificationGroup group;
  final NoctaliaColors color;

  @override
  Widget build(BuildContext context) {
    final DesktopNotificationRecord newest = group.newest;
    final DesktopNotification note = newest.notification;
    return Container(
      padding: const EdgeInsets.all(NoctaliaMetrics.spaceSm + 2),
      decoration: BoxDecoration(
        color: color.cardBg,
        borderRadius: BorderRadius.circular(11),
        border: Border(
          left: BorderSide(
            color: color.accent.withValues(alpha: 0.6),
            width: 2,
          ),
          top: BorderSide(color: color.cardBorder),
          right: BorderSide(color: color.cardBorder),
          bottom: BorderSide(color: color.cardBorder),
        ),
      ),
      child: Row(
        children: <Widget>[
          BarGlyph(KitIcons.bellFill, size: 11, color: color.accent),
          const SizedBox(width: NoctaliaMetrics.spaceXs + 1),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  note.summary.isEmpty ? note.appName : note.summary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: NoctaliaMetrics.fontMini,
                    fontWeight: FontWeight.w600,
                    color: color.text,
                    decoration: TextDecoration.none,
                  ),
                ),
                if (note.body.isNotEmpty)
                  Text(
                    note.body,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: NoctaliaMetrics.fontMini - 0.5,
                      color: color.textMuted,
                      decoration: TextDecoration.none,
                    ),
                  ),
              ],
            ),
          ),
          Text(
            noctaliaRelativeTime(note.timeMs),
            style: TextStyle(
              fontSize: NoctaliaMetrics.fontMini - 0.5,
              color: color.textFaint,
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    );
  }
}
