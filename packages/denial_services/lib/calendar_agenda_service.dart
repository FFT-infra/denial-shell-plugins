/// Pure-Dart local RFC 5545 `.ics` Calendar Agenda parser and Zero-Idle
/// [ShellDataBus] publisher (`calendar` topic).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'calendar_remote_sync.dart';
import 'calendar_rrule.dart';
import 'detached_run.dart';
import 'shell_data_bus.dart';

export 'calendar_remote_sync.dart';
export 'calendar_rrule.dart';

/// Immutable calendar event parsed from an RFC 5545 `VEVENT` block.
class CalendarAgendaEvent {
  const CalendarAgendaEvent({
    required this.title,
    required this.start,
    required this.end,
    required this.allDay,
    this.location = '',
    this.uid = '',
    this.calendarId = '',
    this.calendarName = '',
    this.colorHex = '',
    this.reminderMinutes = const <int>[],
  });

  final String title;
  final DateTime start;
  final DateTime end;
  final bool allDay;
  final String location;
  final String uid;
  final String calendarId;
  final String calendarName;
  final String colorHex;

  /// Parsed `VALARM` lead times in minutes before [start] (e.g. `15` for `-PT15M`).
  final List<int> reminderMinutes;

  CalendarAgendaEvent copyWith({
    String? title,
    DateTime? start,
    DateTime? end,
    bool? allDay,
    String? location,
    String? uid,
    String? calendarId,
    String? calendarName,
    String? colorHex,
    List<int>? reminderMinutes,
  }) => CalendarAgendaEvent(
    title: title ?? this.title,
    start: start ?? this.start,
    end: end ?? this.end,
    allDay: allDay ?? this.allDay,
    location: location ?? this.location,
    uid: uid ?? this.uid,
    calendarId: calendarId ?? this.calendarId,
    calendarName: calendarName ?? this.calendarName,
    colorHex: colorHex ?? this.colorHex,
    reminderMinutes: reminderMinutes ?? this.reminderMinutes,
  );

  int get startMs => start.millisecondsSinceEpoch;
  int get endMs => end.millisecondsSinceEpoch;
  String get dateKey => _fmtDate(start);

  String get timeLabel {
    if (allDay) return 'All day';
    final s = _fmtHm(start), e = _fmtHm(end);
    return e == s ? s : '$s - $e';
  }

  /// Minutes until start relative to [now] (`0` if already started).
  int inMinutesFrom(DateTime now) {
    final diff = startMs - now.millisecondsSinceEpoch;
    return diff <= 0 ? 0 : (diff / 60000).ceil();
  }

  bool overlaps(DateTime from, DateTime to) =>
      end.isAfter(from) && start.isBefore(to);

  Map<String, Object?> toJson(DateTime now) => <String, Object?>{
    'title': title,
    'startMs': startMs,
    'endMs': endMs,
    'allDay': allDay,
    'location': location,
    'inMinutes': inMinutesFrom(now),
    'dateKey': dateKey,
    'timeLabel': timeLabel,
    if (calendarId.isNotEmpty) 'calendarId': calendarId,
    if (calendarName.isNotEmpty) 'calendarName': calendarName,
    if (colorHex.isNotEmpty) 'colorHex': colorHex,
    if (reminderMinutes.isNotEmpty) 'reminderMinutes': reminderMinutes,
  };
}

/// Parses an RFC 5545 `VALARM` relative `TRIGGER` duration (such as `-PT15M`,
/// `-PT1H30M`, `-P1D`, `PT0S`) into non-negative minutes before event start.
int? parseIcsTriggerMinutes(String raw) {
  final s = raw.trim().toUpperCase();
  final m = RegExp(
    r'^(-?)P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$',
  ).firstMatch(s);
  if (m == null) return null;
  final weeks = int.tryParse(m.group(2) ?? '') ?? 0;
  final days = int.tryParse(m.group(3) ?? '') ?? 0;
  final hours = int.tryParse(m.group(4) ?? '') ?? 0;
  final mins = int.tryParse(m.group(5) ?? '') ?? 0;
  final secs = int.tryParse(m.group(6) ?? '') ?? 0;
  final total = weeks * 7 * 1440 + days * 1440 + hours * 60 + mins + (secs >= 30 ? 1 : 0);
  return total.clamp(0, 43200);
}

/// A calendar reminder currently due for user notification.
class CalendarDueReminder {
  const CalendarDueReminder({
    required this.key,
    required this.event,
    required this.leadMinutes,
  });

  final String key;
  final CalendarAgendaEvent event;
  final int leadMinutes;

  Map<String, Object?> toJson(DateTime now) => <String, Object?>{
    'key': key,
    'title': event.title,
    'leadMinutes': leadMinutes,
    'inMinutes': event.inMinutesFrom(now),
    'timeLabel': event.timeLabel,
    if (event.location.isNotEmpty) 'location': event.location,
  };
}

/// Collects `VALARM` reminders whose trigger window (`fireAt .. windowEnd`)
/// contains [now] and whose dedup key is not yet in [alreadyFired].
///
/// [minWindow] defaults to 6 minutes so even a 0-minute `VALARM` is never
/// stepped over by a 5-minute refresh interval.
List<CalendarDueReminder> collectDueCalendarReminders(
  List<CalendarAgendaEvent> events,
  DateTime now,
  Set<String> alreadyFired, {
  Duration minWindow = const Duration(minutes: 6),
}) {
  final due = <CalendarDueReminder>[];
  for (final ev in events) {
    if (ev.reminderMinutes.isEmpty) continue;
    if (!ev.end.isAfter(now)) continue;
    for (final lead in ev.reminderMinutes) {
      final fireAt = ev.start.subtract(Duration(minutes: lead));
      final minEnd = fireAt.add(minWindow);
      final startEnd = ev.start.add(const Duration(minutes: 2));
      final windowEnd = minEnd.isAfter(startEnd) ? minEnd : startEnd;
      if (!now.isBefore(fireAt) && now.isBefore(windowEnd)) {
        final key = '${ev.uid.isNotEmpty ? ev.uid : ev.title}:${ev.startMs}:$lead';
        if (alreadyFired.add(key)) {
          due.add(CalendarDueReminder(key: key, event: ev, leadMinutes: lead));
        }
      }
    }
  }
  return due;
}

/// Computes the shortest delay until the next unfired `VALARM` occurring within
/// [horizon] after [now], or `null` if none falls inside [horizon].
Duration? nextUpcomingCalendarReminderDelay(
  List<CalendarAgendaEvent> events,
  DateTime now,
  Set<String> alreadyFired, {
  required Duration horizon,
}) {
  Duration? soonest;
  for (final ev in events) {
    if (ev.reminderMinutes.isEmpty || !ev.end.isAfter(now)) continue;
    for (final lead in ev.reminderMinutes) {
      final key = '${ev.uid.isNotEmpty ? ev.uid : ev.title}:${ev.startMs}:$lead';
      if (alreadyFired.contains(key)) continue;
      final fireAt = ev.start.subtract(Duration(minutes: lead));
      final delay = fireAt.difference(now);
      if (delay > Duration.zero && delay <= horizon) {
        if (soonest == null || delay < soonest) soonest = delay;
      }
    }
  }
  return soonest;
}

String _two(int v) => v.toString().padLeft(2, '0');
String _fmtDate(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';
String _fmtHm(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';

/// Unfolds RFC 5545 folded lines (`CRLF` or `LF` followed by space or tab).
String unfoldIcsLines(String raw) => raw
    .replaceAll('\r\n', '\n')
    .replaceAll('\r', '\n')
    .replaceAll(RegExp(r'\n[ \t]'), '');

/// Unescapes RFC 5545 text escapes (`\\`, `\,`, `\;`, `\n`, `\N`).
String unescapeIcsText(String raw) {
  final out = StringBuffer();
  for (var i = 0; i < raw.length; i++) {
    final ch = raw[i];
    if (ch == r'\' && i + 1 < raw.length) {
      final n = raw[++i];
      out.write(
        n == 'n' || n == 'N' ? '\n' : (n == ',' || n == ';' || n == r'\' ? n : n),
      );
    } else {
      out.write(ch);
    }
  }
  return out.toString().trim();
}

/// Parses an RFC 5545 `DTSTART` / `DTEND` value and parameter map.
({DateTime dateTime, bool allDay})? parseIcsDateTime(
  String rawValue, {
  Map<String, String> params = const <String, String>{},
}) {
  final v = rawValue.trim();
  if (v.isEmpty) return null;
  final dateParam = (params['VALUE'] ?? '').toUpperCase() == 'DATE';
  final dOnly = RegExp(r'^(\d{4})(\d{2})(\d{2})$').firstMatch(v);
  if (dOnly != null || (dateParam && v.length >= 8)) {
    final m = dOnly ?? RegExp(r'^(\d{4})(\d{2})(\d{2})').firstMatch(v);
    if (m == null) return null;
    return (
      dateTime: DateTime(
        int.parse(m.group(1)!),
        int.parse(m.group(2)!),
        int.parse(m.group(3)!),
      ),
      allDay: true,
    );
  }
  final m = RegExp(
    r'^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})(Z)?$',
    caseSensitive: false,
  ).firstMatch(v);
  if (m == null) return null;
  final y = int.parse(m.group(1)!), mo = int.parse(m.group(2)!);
  final d = int.parse(m.group(3)!), h = int.parse(m.group(4)!);
  final mi = int.parse(m.group(5)!), s = int.parse(m.group(6)!);
  final tz = (params['TZID'] ?? '').trim().toUpperCase();
  final utc = m.group(7) != null || tz == 'UTC' || tz == 'ETC/UTC' || tz == 'GMT';
  return (
    dateTime: utc
        ? DateTime.utc(y, mo, d, h, mi, s).toLocal()
        : DateTime(y, mo, d, h, mi, s),
    allDay: false,
  );
}

/// Parses all valid `VEVENT` blocks from an RFC 5545 `.ics` string, including
/// recurring events via `RRULE` expanded up to [recurrenceHorizon].
List<CalendarAgendaEvent> parseIcsCalendar(
  String content, {
  DateTime? recurrenceHorizon,
}) {
  if (content.trim().isEmpty) return const <CalendarAgendaEvent>[];
  final events = <CalendarAgendaEvent>[];
  var inEvent = false, nested = 0, inAlarm = false;
  String? summary, location, uid, rruleRaw;
  ({DateTime dateTime, bool allDay})? start, end;
  var alarms = <int>[];

  for (final rawLine in unfoldIcsLines(content).split('\n')) {
    final line = rawLine.trimRight();
    if (line.isEmpty) continue;
    final up = line.toUpperCase();
    if (up == 'BEGIN:VEVENT') {
      inEvent = true;
      nested = 0;
      inAlarm = false;
      summary = location = uid = rruleRaw = null;
      start = end = null;
      alarms = <int>[];
      continue;
    }
    if (!inEvent) continue;
    if (up == 'END:VEVENT') {
      if (start != null) {
        final s = start;
        var e = end?.dateTime;
        if (e == null || !e.isAfter(s.dateTime)) {
          e = s.allDay
              ? DateTime(s.dateTime.year, s.dateTime.month, s.dateTime.day + 1)
              : s.dateTime.add(const Duration(hours: 1));
        }
        final duration = e.difference(s.dateTime);
        final t = (summary ?? '').trim();
        final sortedAlarms = List<int>.unmodifiable(alarms.toSet().toList()..sort());
        final rrule = rruleRaw == null
            ? null
            : CalendarRruleSpec.parse(rruleRaw);
        if (rrule != null) {
          final horizon =
              recurrenceHorizon ??
              DateTime.now().add(const Duration(days: 90));
          final starts = expandCalendarRrule(
            dtStart: s.dateTime,
            rrule: rrule,
            windowEnd: horizon.isAfter(s.dateTime)
                ? horizon
                : s.dateTime.add(const Duration(days: 90)),
          );
          for (final occStart in starts) {
            events.add(
              CalendarAgendaEvent(
                title: t.isEmpty ? 'Untitled Event' : t,
                start: occStart,
                end: s.allDay
                    ? DateTime(occStart.year, occStart.month, occStart.day + 1)
                    : occStart.add(duration),
                allDay: s.allDay,
                location: (location ?? '').trim(),
                uid: (uid ?? '').trim(),
                reminderMinutes: sortedAlarms,
              ),
            );
          }
        } else {
          events.add(
            CalendarAgendaEvent(
              title: t.isEmpty ? 'Untitled Event' : t,
              start: s.dateTime,
              end: e,
              allDay: s.allDay,
              location: (location ?? '').trim(),
              uid: (uid ?? '').trim(),
              reminderMinutes: sortedAlarms,
            ),
          );
        }
      }
      inEvent = false;
      nested = 0;
      inAlarm = false;
      continue;
    }
    if (up == 'BEGIN:VALARM') {
      nested++;
      inAlarm = true;
      continue;
    }
    if (up == 'END:VALARM') {
      if (nested > 0) nested--;
      inAlarm = false;
      continue;
    }
    if (up.startsWith('BEGIN:')) {
      nested++;
      continue;
    }
    if (up.startsWith('END:')) {
      if (nested > 0) nested--;
      continue;
    }
    if (inAlarm) {
      final colon = line.indexOf(':');
      if (colon > 0) {
        final prop = line.substring(0, colon).split(';').first.trim().toUpperCase();
        if (prop == 'TRIGGER') {
          final mins = parseIcsTriggerMinutes(line.substring(colon + 1));
          if (mins != null) alarms.add(mins);
        }
      }
      continue;
    }
    if (nested > 0) continue;

    final colon = line.indexOf(':');
    if (colon <= 0) continue;
    final parts = line.substring(0, colon).split(';');
    final prop = parts.first.trim().toUpperCase();
    final val = line.substring(colon + 1);
    final params = <String, String>{};
    for (var i = 1; i < parts.length; i++) {
      final eq = parts[i].indexOf('=');
      if (eq > 0) {
        var pv = parts[i].substring(eq + 1).trim();
        if (pv.length >= 2 && pv.startsWith('"') && pv.endsWith('"')) {
          pv = pv.substring(1, pv.length - 1);
        }
        params[parts[i].substring(0, eq).trim().toUpperCase()] = pv;
      }
    }
    if (prop == 'SUMMARY') summary = unescapeIcsText(val);
    if (prop == 'LOCATION') location = unescapeIcsText(val);
    if (prop == 'UID') uid = val.trim();
    if (prop == 'DTSTART') start = parseIcsDateTime(val, params: params);
    if (prop == 'DTEND') end = parseIcsDateTime(val, params: params);
    if (prop == 'RRULE') rruleRaw = val.trim();
  }
  return events;
}

/// Pure-Dart local + remote ICS/CalDAV Calendar Agenda service publishing the
/// `calendar` topic on [ShellDataBus] with Zero-Idle demand tracking.
class CalendarAgendaService {
  CalendarAgendaService({
    ShellDataBus? bus,
    List<String>? directories,
    DateTime Function()? clock,
    this.refreshInterval = const Duration(minutes: 5),
    CalendarRemoteSyncClient? remoteSyncClient,
    List<CalendarSubscriptionConfig> Function()? subscriptionsProvider,
    this.onReminderDue,
  }) : _bus = bus ?? shellDataBus,
       _directories = directories,
       _clock = clock ?? DateTime.now,
       _remoteSyncClient = remoteSyncClient ?? CalendarRemoteSyncClient(),
       _subscriptionsProvider = subscriptionsProvider;

  static const int _maxFiles = 64;
  static const int _maxFileBytes = 2 * 1024 * 1024;
  static const int _maxScanDepth = 2;

  final ShellDataBus _bus;
  final List<String>? _directories;
  final DateTime Function() _clock;
  final Duration refreshInterval;
  final CalendarRemoteSyncClient _remoteSyncClient;
  final List<CalendarSubscriptionConfig> Function()? _subscriptionsProvider;
  final FutureOr<void> Function(CalendarDueReminder reminder)? onReminderDue;
  final Set<String> _firedReminders = <String>{};
  Timer? _nextReminderTimer;
  List<CalendarSubscriptionConfig>? _overrideSubscriptions;

  Timer? _timer;
  bool _attached = false, _disposed = false;
  int _refreshCount = 0;
  DateTime? _lastRefreshed;
  String? _lastPublishedDigest;
  Future<Map<String, Object?>>? _inFlight;

  int get refreshCount => _refreshCount;
  bool get isPolling => _timer != null;
  Future<void> get idle => _inFlight ?? Future<void>.value();

  /// Replaces in-memory remote subscriptions for this service instance.
  void setSubscriptions(List<CalendarSubscriptionConfig> subscriptions) {
    _overrideSubscriptions = List<CalendarSubscriptionConfig>.unmodifiable(
      subscriptions,
    );
  }

  List<CalendarSubscriptionConfig> _activeSubscriptions() {
    if (_overrideSubscriptions != null) return _overrideSubscriptions!;
    if (_subscriptionsProvider != null) return _subscriptionsProvider();
    return readCalendarSubscriptions();
  }

  static List<String> defaultDirectories() {
    final home = Platform.environment['HOME'];
    if (home == null || !home.startsWith('/')) return const <String>[];
    final xCfg = Platform.environment['XDG_CONFIG_HOME'];
    final cfg = xCfg != null && xCfg.startsWith('/') ? xCfg : '$home/.config';
    final xData = Platform.environment['XDG_DATA_HOME'];
    final data = xData != null && xData.startsWith('/')
        ? xData
        : '$home/.local/share';
    return <String>['$cfg/denial/calendars', '$data/calendars', '$data/evolution/calendar'];
  }

  void attachToBus() {
    if (_attached || _disposed) return;
    _attached = true;
    _bus.addTopicDemandListener(_onDemandChanged);
    syncBusDemand();
  }

  void detachFromBus() {
    if (_attached) {
      _bus.removeTopicDemandListener(_onDemandChanged);
      _attached = false;
    }
    _stopTimer();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    detachFromBus();
  }

  void _onDemandChanged(String topic, int _) {
    if (!_disposed && (topic == 'calendar' || topic == '*')) syncBusDemand();
  }

  bool get _demanded => _bus.hasSubscribers('calendar') || _bus.hasSubscribers('*');

  void syncBusDemand() {
    if (_disposed) return;
    if (!_demanded) {
      _stopTimer();
      return;
    }
    if (_timer == null) {
      final stale = _lastRefreshed == null ||
          _clock().difference(_lastRefreshed!) >= refreshInterval;
      if (stale) unawaited(refresh());
      _timer = Timer.periodic(refreshInterval, (_) {
        if (!_disposed && _demanded) {
          unawaited(refresh(force: true));
        } else {
          _stopTimer();
        }
      });
    }
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
    _nextReminderTimer?.cancel();
    _nextReminderTimer = null;
  }

  Future<Map<String, Object?>> refresh({bool force = false}) {
    if (_disposed) return Future<Map<String, Object?>>.value(const <String, Object?>{});
    final pending = _inFlight;
    if (pending != null && !force) return pending;
    final run = _scanAndPublish();
    _inFlight = run;
    run.whenComplete(() {
      if (identical(_inFlight, run)) _inFlight = null;
    });
    return run;
  }

  Future<Map<String, Object?>> _scanAndPublish() async {
    final now = _clock();
    final files = await _collectIcsFiles(_directories ?? defaultDirectories());
    final all = <CalendarAgendaEvent>[];
    for (final file in files) {
      try {
        final stat = await file.stat();
        if (stat.size <= 0 || stat.size > _maxFileBytes) continue;
        all.addAll(parseIcsCalendar(await file.readAsString()));
      } on Object {
        continue;
      }
    }

    final subs = _activeSubscriptions();
    final remote = await _remoteSyncClient.syncAll(subs, now: now);
    all.addAll(remote.events);

    final today0 = DateTime(now.year, now.month, now.day);
    final tomorrow0 = DateTime(now.year, now.month, now.day + 1);
    final weekEnd = DateTime(now.year, now.month, now.day + 7);
    final dot0 = DateTime(now.year, now.month - 1, 1);
    final dot1 = DateTime(now.year, now.month + 2, 1);

    final upcoming = <CalendarAgendaEvent>[], today = <CalendarAgendaEvent>[];
    final eventDates = <String>{};
    for (final ev in all) {
      if (ev.overlaps(dot0, dot1)) eventDates.add(ev.dateKey);
      if (ev.overlaps(today0, weekEnd)) upcoming.add(ev);
      if (ev.overlaps(today0, tomorrow0)) today.add(ev);
    }

    int cmp(CalendarAgendaEvent a, CalendarAgendaEvent b) {
      final t = a.startMs.compareTo(b.startMs);
      if (t != 0) return t;
      if (a.allDay != b.allDay) return a.allDay ? -1 : 1;
      return a.title.compareTo(b.title);
    }

    upcoming.sort(cmp);
    today.sort(cmp);
    final dueReminders = collectDueCalendarReminders(
      upcoming,
      now,
      _firedReminders,
      minWindow: refreshInterval + const Duration(minutes: 1),
    );
    _nextReminderTimer?.cancel();
    _nextReminderTimer = null;
    final nextDelay = nextUpcomingCalendarReminderDelay(
      upcoming,
      now,
      _firedReminders,
      horizon: refreshInterval,
    );
    if (nextDelay != null && !_disposed && _demanded) {
      _nextReminderTimer = Timer(
        nextDelay + const Duration(seconds: 1),
        () {
          if (!_disposed && _demanded) unawaited(refresh(force: true));
        },
      );
    }
    for (final rem in dueReminders) {
      if (onReminderDue != null) {
        await onReminderDue!(rem);
      } else {
        final body = rem.event.location.isNotEmpty
            ? '${rem.event.timeLabel} (${rem.event.location})'
            : rem.event.timeLabel;
        unawaited(
          runDetached(
            'notify-send',
            <String>['-a', 'Calendar', rem.event.title, body],
            timeout: const Duration(seconds: 3),
          ),
        );
      }
    }
    final nextEv = upcoming.where((e) => e.end.isAfter(now)).firstOrNull;
    final structuralPayload = <String, Object?>{
      'available': true,
      'fileCount': files.length,
      'subscriptionCount': subs.where((s) => s.enabled).length,
      'remoteEventCount': remote.events.length,
      if (remote.errors.isNotEmpty) 'syncErrors': remote.errors,
      'events': <Map<String, Object?>>[for (final e in upcoming) e.toJson(now)],
      'todayEvents': <Map<String, Object?>>[for (final e in today) e.toJson(now)],
      'todayCount': today.length,
      'nextEvent': nextEv?.toJson(now),
      if (dueReminders.isNotEmpty)
        'dueReminders': <Map<String, Object?>>[
          for (final r in dueReminders) r.toJson(now),
        ],
      'eventDates': eventDates.toList()..sort(),
    };
    final digest = jsonEncode(structuralPayload);
    final payload = <String, Object?>{
      ...structuralPayload,
      'updatedAtMs': now.millisecondsSinceEpoch,
    };
    _refreshCount++;
    _lastRefreshed = now;
    if (!_disposed && digest != _lastPublishedDigest) {
      _lastPublishedDigest = digest;
      _bus.publish('calendar', payload);
    }
    return payload;
  }

  Future<List<File>> _collectIcsFiles(List<String> dirs) async {
    final result = <File>[];
    final seen = <String>{};
    Future<void> walk(Directory dir, int depth) async {
      if (result.length >= _maxFiles) return;
      try {
        if (!await dir.exists()) return;
        await for (final ent in dir.list(recursive: false, followLinks: false)) {
          if (result.length >= _maxFiles) return;
          if (ent is File && ent.path.toLowerCase().endsWith('.ics') && seen.add(ent.path)) {
            result.add(ent);
          } else if (ent is Directory && depth < _maxScanDepth) {
            await walk(ent, depth + 1);
          }
        }
      } on FileSystemException {
        return;
      }
    }
    for (final raw in dirs) {
      if (raw.trim().isNotEmpty) await walk(Directory(raw.trim()), 0);
    }
    result.sort((a, b) => a.path.compareTo(b.path));
    return result;
  }
}

/// Shared process-wide local ICS Calendar Agenda service.
final CalendarAgendaService shellCalendarAgendaService =
    CalendarAgendaService();
