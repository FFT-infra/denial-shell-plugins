/// Shared ICS Agenda event row, Today's Agenda strip, and upcoming 7-day
/// `calendar.agenda_list` atom for Fluent Calendar & Widgets Board surfaces.
library;

import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:flutter/widgets.dart';

import '../surface/shell_bar_status_atoms.dart' show ShellBusTopicView;

/// Compact agenda strip showing events for [targetDate] with count badge and
/// manual ICS refresh button.
Widget buildFluentAgendaStrip({
  required ShellThemeData theme,
  required Color accent,
  required bool dark,
  required bool zh,
  required DateTime targetDate,
  required bool isToday,
  required List<Map<String, Object?>> events,
}) {
  final heading = isToday
      ? (zh ? '今日日程' : 'Today agenda')
      : (zh
            ? '${targetDate.month}月${targetDate.day}日日程'
            : '${targetDate.month}/${targetDate.day} agenda');
  return Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 14, 10),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              heading,
              style: KitTypography.caption.copyWith(
                fontSize: 11.8,
                fontWeight: FontWeight.w600,
                color: theme.colors.textSecondary,
              ),
            ),
            if (events.isNotEmpty) ...<Widget>[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: dark ? 0.22 : 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${events.length}',
                  style: KitTypography.caption.copyWith(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
            ],
            const Spacer(),
            Pressable(
              onTap: () => unawaited(
                shellActions.dispatch(
                  const ShellActionEnvelope(id: 'calendar.refresh'),
                ),
              ),
              scale: Pressable.small,
              wash: true,
              shape: BorderRadius.circular(5),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  KitIcons.arrowClockwise,
                  size: 12,
                  color: theme.colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (events.isEmpty)
          Text(
            zh ? '暂无日程安排' : 'No events scheduled',
            style: KitTypography.caption.copyWith(
              fontSize: 11.8,
              color: theme.colors.textSecondary.withValues(alpha: 0.8),
            ),
          )
        else
          for (var i = 0; i < events.length && i < 3; i++) ...<Widget>[
            if (i > 0) const SizedBox(height: 6),
            FluentAgendaEventRow(
              event: events[i],
              accent: accent,
              theme: theme,
              zh: zh,
            ),
          ],
      ],
    ),
  );
}

class FluentAgendaEventRow extends StatelessWidget {
  const FluentAgendaEventRow({
    required this.event,
    required this.accent,
    required this.theme,
    required this.zh,
    this.showDate = false,
    super.key,
  });

  final Map<String, Object?> event;
  final Color accent;
  final ShellThemeData theme;
  final bool zh;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final title = (event['title']?.toString() ?? '').trim();
    final allDay = event['allDay'] == true;
    final rawTime = (event['timeLabel']?.toString() ?? '').trim();
    final timeStr = allDay ? (zh ? '全天' : 'All day') : rawTime;
    final loc = (event['location']?.toString() ?? '').trim();
    final dateKey = (event['dateKey']?.toString() ?? '').trim();
    final dateShort = dateKey.length >= 10 ? dateKey.substring(5) : dateKey;
    final meta = <String>[
      if (showDate && dateShort.isNotEmpty) dateShort,
      if (timeStr.isNotEmpty) timeStr,
      if (loc.isNotEmpty) loc,
    ].join(', ');

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: 3,
          height: 30,
          margin: const EdgeInsets.only(top: 1),
          decoration: BoxDecoration(
            color: accent,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                title.isEmpty ? (zh ? '未命名日程' : 'Untitled event') : title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: KitTypography.menuRow.copyWith(
                  fontSize: 12.2,
                  fontWeight: FontWeight.w600,
                  color: theme.colors.textPrimary,
                ),
              ),
              if (meta.isNotEmpty)
                Text(
                  meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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
      ],
    );
  }
}

/// Reusable upcoming 7-day ICS agenda list card (`calendar.agenda_list`),
/// ideal for Widgets Boards and dashboards.
class FluentAgendaListAtom extends StatelessWidget {
  const FluentAgendaListAtom({
    this.options = const <String, Object?>{},
    super.key,
  });

  final Map<String, Object?> options;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final accent = KitStyle.of(context).accent(theme);
    final zh = kitIsChinese(context);
    final maxItems = ((options['maxItems'] as num?)?.round() ?? 5).clamp(1, 10);

    return ShellBusTopicView(
      topics: const <String>['calendar'],
      builder: (context, snap) {
        final cal = (snap['calendar'] as Map?)?.cast<String, Object?>() ??
            const <String, Object?>{};
        final raw = cal['events'] as List? ?? const <Object?>[];
        final events = <Map<String, Object?>>[
          for (final item in raw)
            if (item is Map) item.cast<String, Object?>(),
        ];

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(KitIcons.calendar, size: 14, color: accent),
                const SizedBox(width: 7),
                Text(
                  zh ? '近期日程' : 'Upcoming Agenda',
                  style: KitTypography.title.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: theme.colors.textPrimary,
                  ),
                ),
                const Spacer(),
                Pressable(
                  onTap: () => unawaited(
                    shellActions.dispatch(
                      const ShellActionEnvelope(id: 'calendar.refresh'),
                    ),
                  ),
                  scale: Pressable.small,
                  wash: true,
                  shape: BorderRadius.circular(5),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      KitIcons.arrowClockwise,
                      size: 12,
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (events.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  zh
                      ? '未来 7 天暂无本地日历日程'
                      : 'No local calendar events in the next 7 days',
                  style: KitTypography.caption.copyWith(
                    fontSize: 11.8,
                    color: theme.colors.textSecondary,
                  ),
                ),
              )
            else
              for (var i = 0; i < events.length && i < maxItems; i++) ...<Widget>[
                if (i > 0) const SizedBox(height: 8),
                FluentAgendaEventRow(
                  event: events[i],
                  accent: accent,
                  theme: theme,
                  zh: zh,
                  showDate: true,
                ),
              ],
          ],
        );
      },
    );
  }
}
