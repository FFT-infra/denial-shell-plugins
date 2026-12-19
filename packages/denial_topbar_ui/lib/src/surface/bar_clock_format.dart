import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_services/clock_label.dart';
import 'package:flutter/widgets.dart';

import '../bar_settings.dart';
import '../l10n.dart';
import '../workspaces.dart';

/// Derives effective [BarSettings] for [BarWorkspaces] from per-part options.
BarSettings barWorkspaceSettingsFor(
  BarSettings settings,
  Map<String, Object?> options,
) {
  if (options.isEmpty) return settings;
  final styleOpt = options['style'];
  final indicatorStyle = styleOpt is String && styleOpt != 'inherit'
      ? WorkspaceLabelStyle.parse(
          styleOpt,
          fallback: settings.workspaceIndicatorStyle,
        )
      : null;
  return settings.copyWith(
    workspaceIndicatorStyle: indicatorStyle,
    workspaceShowEmpty: options['showEmpty'] is bool
        ? options['showEmpty'] as bool
        : null,
    workspaceShowWindowDots: options['showWindowDots'] is bool
        ? options['showWindowDots'] as bool
        : null,
    workspaceScroll: options['scrollSwitch'] is bool
        ? options['scrollSwitch'] as bool
        : null,
  );
}

/// Derives effective [BarSettings] for tray/status clusters from per-part options.
BarSettings barStatusSettingsFor(
  BarSettings settings,
  Map<String, Object?> options,
) {
  if (options.isEmpty) return settings;
  final foldRaw = options['trayFold'];
  return settings.copyWith(
    trayColour: options['colour'] is bool ? options['colour'] as bool : null,
    collapseItems: options['collapse'] is bool
        ? options['collapse'] as bool
        : null,
    trayFold: foldRaw is String
        ? BarTrayFold.parse(foldRaw, fallback: settings.trayFoldInForce)
        : null,
    trayShowDivider: options['showDivider'] is bool
        ? options['showDivider'] as bool
        : null,
    trayHighlightHidden: options['highlightHidden'] is bool
        ? options['highlightHidden'] as bool
        : null,
  );
}

String barDateLabelFor(
  BuildContext context,
  BarSettings settings,
  DateTime now, {
  bool? showWeekday,
}) {
  final l10n = context.kitL10n;
  return clockDateLabel(
    weekday: (showWeekday ?? settings.clockShowWeekday)
        ? localizedWeekday(l10n, now.weekday)
        : '',
    month: localizedMonth(l10n, now.month),
    day: now.day,
    monthNumber: now.month,
  ).trim();
}

/// Resolves formatted clock text & flags from part options layered over [BarSettings].
({String time, String date, bool showDate, bool needsSeconds}) barClockPartsFor(
  BuildContext context, {
  required BarSettings settings,
  required DateTime now,
  Map<String, Object?> options = const <String, Object?>{},
}) {
  final format24h = options['format24h'] is bool
      ? options['format24h'] as bool
      : settings.clockFormat24h;
  final showSeconds = options['showSeconds'] is bool
      ? options['showSeconds'] as bool
      : settings.clockShowSeconds;
  final showWeekday = options['showWeekday'] is bool
      ? options['showWeekday'] as bool
      : settings.clockShowWeekday;
  final showDate = options['showDate'] is bool
      ? options['showDate'] as bool
      : settings.clockShowDate;
  final rawCustom = options['customFormat'];
  final customFormat = rawCustom is String
      ? rawCustom.trim()
      : (settings.clockCustomFormat ?? '');

  if (customFormat.isNotEmpty) {
    return (
      time: _formatCustomClock(context, now, customFormat),
      date: '',
      showDate: false,
      needsSeconds: _customFormatNeedsSeconds(customFormat),
    );
  }

  final mm = now.minute.toString().padLeft(2, '0');
  final ss = now.second.toString().padLeft(2, '0');
  final String time;
  if (format24h) {
    final hh = now.hour.toString().padLeft(2, '0');
    time = showSeconds ? '$hh:$mm:$ss' : '$hh:$mm';
  } else {
    final h12 = now.hour % 12 == 0 ? 12 : now.hour % 12;
    final period = now.hour < 12 ? 'AM' : 'PM';
    time = showSeconds ? '$h12:$mm:$ss $period' : '$h12:$mm $period';
  }
  final date = barDateLabelFor(
    context,
    settings,
    now,
    showWeekday: showWeekday,
  );
  return (
    time: time,
    date: date,
    showDate: showDate,
    needsSeconds: showSeconds,
  );
}

bool _customFormatNeedsSeconds(String pattern) {
  var i = 0;
  var inQuotes = false;
  while (i < pattern.length) {
    final ch = pattern[i];
    if (ch == '\'') {
      inQuotes = !inQuotes;
    } else if (!inQuotes && ch == 's') {
      return true;
    }
    i++;
  }
  return false;
}

String _formatCustomClock(
  BuildContext context,
  DateTime now,
  String pattern,
) {
  final l10n = context.kitL10n;
  final fullWeekday = localizedWeekday(l10n, now.weekday);
  final shortWeekday = abbreviateWeekday(fullWeekday);
  final fullMonth = localizedMonth(l10n, now.month);
  final shortMonth = abbreviateMonth(fullMonth, now.month);
  final h12 = now.hour % 12 == 0 ? 12 : now.hour % 12;
  final out = StringBuffer();
  var i = 0;
  var inQuotes = false;
  while (i < pattern.length) {
    final ch = pattern[i];
    if (ch == '\'') {
      if (i + 1 < pattern.length && pattern[i + 1] == '\'') {
        out.write('\'');
        i += 2;
        continue;
      }
      inQuotes = !inQuotes;
      i++;
      continue;
    }
    if (inQuotes) {
      out.write(ch);
      i++;
      continue;
    }
    var end = i + 1;
    while (end < pattern.length && pattern[end] == ch) {
      end++;
    }
    final run = end - i;
    switch (ch) {
      case 'y':
        out.write(
          run == 2
              ? (now.year % 100).toString().padLeft(2, '0')
              : now.year.toString().padLeft(4, '0'),
        );
      case 'M':
        out.write(switch (run) {
          1 => '${now.month}',
          2 => now.month.toString().padLeft(2, '0'),
          3 => shortMonth,
          _ => fullMonth,
        });
      case 'd':
        out.write(
          run == 1 ? '${now.day}' : now.day.toString().padLeft(2, '0'),
        );
      case 'E':
        out.write(run >= 4 ? fullWeekday : shortWeekday);
      case 'H':
        out.write(
          run == 1 ? '${now.hour}' : now.hour.toString().padLeft(2, '0'),
        );
      case 'h':
        out.write(run == 1 ? '$h12' : h12.toString().padLeft(2, '0'));
      case 'm':
        out.write(
          run == 1 ? '${now.minute}' : now.minute.toString().padLeft(2, '0'),
        );
      case 's':
        out.write(
          run == 1 ? '${now.second}' : now.second.toString().padLeft(2, '0'),
        );
      case 'a':
        out.write(now.hour < 12 ? 'AM' : 'PM');
      default:
        out.write(pattern.substring(i, end));
    }
    i = end;
  }
  return out.toString();
}
