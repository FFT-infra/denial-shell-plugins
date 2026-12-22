import 'dart:async';
import 'dart:io' show Platform;

import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellActionEnvelope,
        ShellActionTarget,
        shellActions,
        shellManifestRegistry;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:flutter/foundation.dart' show ValueNotifier;

/// Tray tabs shared between the panel chevron and the system tray flyout.
enum PlasmaTrayTab { overview, network, audio, bluetooth, power, clipboard }

/// Cross-surface request channel: the panel tray chevron and status icons ask
/// the system tray flyout to open on a specific tab, so one click is enough.
final ValueNotifier<PlasmaTrayTab> plasmaTrayTabRequest =
    ValueNotifier<PlasmaTrayTab>(PlasmaTrayTab.overview);

/// Fires a shell action envelope from any Plasma surface.
void plasmaDispatch(
  String id, {
  Map<String, Object?> params = const <String, Object?>{},
  int? monitorId,
}) {
  unawaited(
    shellActions.dispatch(
      ShellActionEnvelope(
        id: id,
        params: params,
        target: monitorId == null
            ? null
            : ShellActionTarget(monitorId: monitorId),
      ),
    ),
  );
}

/// Resolves the live surface id for [slot] from the active manifest.
String? plasmaSurfaceIdForSlot(String slot) {
  final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
  return manifest?.surfaceBySlot(slot)?.id;
}

/// Opens or toggles the active manifest surface registered for [slot]
/// (`primaryPanel`, `notificationPanel`, `launcherPanel`).
void plasmaToggleSlot(String slot, {int? monitorId}) {
  final sid = plasmaSurfaceIdForSlot(slot);
  if (sid == null || sid.isEmpty) return;
  plasmaDispatch(
    'surface.toggle',
    params: <String, Object?>{'surfaceId': sid},
    monitorId: monitorId,
  );
}

/// Opens the system tray flyout on [tab] and remembers the tab.
void plasmaOpenTray(PlasmaTrayTab tab, {int? monitorId}) {
  plasmaTrayTabRequest.value = tab;
  plasmaToggleSlot('primaryPanel', monitorId: monitorId);
}

/// Closes whichever exclusive panel is open.
void plasmaClosePanel() => plasmaDispatch('surface.close');

/// The account name for the Kickoff header, from the session environment.
///
/// The name stays on this machine: it is only drawn, never sent anywhere.
String plasmaUserName() {
  final user =
      (Platform.environment['USER'] ?? Platform.environment['LOGNAME'] ?? '')
          .trim();
  return user.isEmpty ? 'user' : user;
}

/// The account initial for the avatar.
String plasmaUserInitial([String? name]) {
  final user = (name ?? plasmaUserName()).trim();
  return user.isEmpty ? 'U' : user.substring(0, 1).toUpperCase();
}

/// Two digit clock (`HH:mm`).
String plasmaClock(DateTime now) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(now.hour)}:${two(now.minute)}';
}

const List<String> _weekdaysEn = <String>[
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];
const List<String> _weekdaysZh = <String>[
  '周一',
  '周二',
  '周三',
  '周四',
  '周五',
  '周六',
  '周日',
];

/// Short date under the clock (`Mon 22 Dec` / `12月22日 周一`).
String plasmaShortDate(DateTime now, {bool chinese = false}) {
  if (chinese) {
    return '${now.month}月${now.day}日 ${_weekdaysZh[now.weekday - 1]}';
  }
  const months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${_weekdaysEn[now.weekday - 1]} ${now.day} ${months[now.month - 1]}';
}

/// Long date for the notification panel header (`Monday, 22 December 2026`).
String plasmaLongDate(DateTime now, {bool chinese = false}) {
  if (chinese) {
    return '${now.year}年${now.month}月${now.day}日 ${_weekdaysZh[now.weekday - 1]}';
  }
  const months = <String>[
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
  const weekdays = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  return '${weekdays[now.weekday - 1]}, ${now.day} '
      '${months[now.month - 1]} ${now.year}';
}

/// Relative timestamp (`now`, `4m`, `2h`, `3d`) for notification cards.
String plasmaRelativeTime(int timeMs, {DateTime? now}) {
  if (timeMs <= 0) return '';
  final stamp = DateTime.fromMillisecondsSinceEpoch(timeMs);
  final current = now ?? DateTime.now();
  final diff = current.difference(stamp);
  if (diff.inSeconds < 45) return 'now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m';
  if (diff.inHours < 24) return '${diff.inHours}h';
  if (diff.inDays < 7) return '${diff.inDays}d';
  return '${diff.inDays ~/ 7}w';
}

/// One month grid cell for the Breeze calendar.
class PlasmaCalendarCell {
  const PlasmaCalendarCell({
    required this.day,
    required this.inMonth,
    required this.isToday,
  });

  final int day;
  final bool inMonth;
  final bool isToday;
}

/// Builds the leading blanks and day cells for [month].
List<PlasmaCalendarCell?> plasmaMonthCells(DateTime month, {DateTime? today}) {
  final now = today ?? DateTime.now();
  final first = DateTime(month.year, month.month, 1);
  final days = DateTime(month.year, month.month + 1, 0).day;
  final leading = first.weekday - 1;
  final cells = <PlasmaCalendarCell?>[
    for (var i = 0; i < leading; i++) null,
  ];
  for (var day = 1; day <= days; day++) {
    cells.add(
      PlasmaCalendarCell(
        day: day,
        inMonth: true,
        isToday:
            now.year == month.year &&
            now.month == month.month &&
            now.day == day,
      ),
    );
  }
  while (cells.length % 7 != 0) {
    cells.add(null);
  }
  return cells;
}

/// Weekday initials for the calendar header.
List<String> plasmaWeekdayLabels({bool chinese = false}) => chinese
    ? const <String>['一', '二', '三', '四', '五', '六', '日']
    : const <String>['M', 'T', 'W', 'T', 'F', 'S', 'S'];
