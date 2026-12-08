import 'dart:io';

import 'package:denial_services/calendar_agenda_service.dart';
import 'package:denial_services/shell_data_bus.dart';

void _expect(bool cond, String msg) {
  if (!cond) throw StateError('calendar_agenda_service_test failed: $msg');
}

void _testFoldedLinesAndEscaping() {
  const ics =
      'BEGIN:VCALENDAR\r\n'
      'VERSION:2.0\r\n'
      'BEGIN:VEVENT\r\n'
      'UID:fold-1\r\n'
      'SUMMARY:Design Review\\, Stage\r\n'
      ' 4E-1\\; Windows 11\r\n'
      '\tFluent Shell\r\n'
      'LOCATION:Room 302\\, Building B\r\n'
      'DTSTART:20261207T140000\r\n'
      'DTEND:20261207T153000\r\n'
      'BEGIN:VALARM\r\n'
      'SUMMARY:Should Not Overwrite Event Summary\r\n'
      'TRIGGER:-PT15M\r\n'
      'END:VALARM\r\n'
      'END:VEVENT\r\n'
      'END:VCALENDAR\r\n';

  final events = parseIcsCalendar(ics);
  _expect(events.length == 1, 'expected 1 event, got ${events.length}');
  final ev = events.single;
  _expect(
    ev.title == 'Design Review, Stage4E-1; Windows 11Fluent Shell',
    'unexpected unfolded title: ${ev.title}',
  );
  _expect(ev.location == 'Room 302, Building B', 'unexpected location');
  _expect(!ev.allDay, 'expected timed event');
  _expect(ev.start == DateTime(2026, 12, 7, 14, 0, 0), 'unexpected start');
  _expect(ev.end == DateTime(2026, 12, 7, 15, 30, 0), 'unexpected end');
  _expect(ev.timeLabel == '14:00 - 15:30', 'unexpected timeLabel');
  _expect(
    ev.reminderMinutes.length == 1 && ev.reminderMinutes.first == 15,
    'expected VALARM -PT15M parsed as [15], got ${ev.reminderMinutes}',
  );
  final fired = <String>{};
  final due = collectDueCalendarReminders(
    events,
    DateTime(2026, 12, 7, 13, 50, 0),
    fired,
  );
  _expect(due.length == 1 && due.first.leadMinutes == 15, 'reminder should fire inside lead window');
  final dupDue = collectDueCalendarReminders(
    events,
    DateTime(2026, 12, 7, 13, 52, 0),
    fired,
  );
  _expect(dupDue.isEmpty, 'already-fired reminder must not fire twice');

  // Verify nextUpcomingCalendarReminderDelay schedules exact one-shot wakeups
  // inside a 5-minute refresh horizon so short 0m/1m VALARMs are never missed.
  final zeroAlarmEv = CalendarAgendaEvent(
    title: 'Zero Lead',
    start: DateTime(2026, 12, 7, 14, 3, 0),
    end: DateTime(2026, 12, 7, 14, 30, 0),
    allDay: false,
    uid: 'zero-1',
    reminderMinutes: const <int>[0],
  );
  final nextDelay = nextUpcomingCalendarReminderDelay(
    <CalendarAgendaEvent>[zeroAlarmEv],
    DateTime(2026, 12, 7, 14, 0, 0),
    <String>{},
    horizon: const Duration(minutes: 5),
  );
  _expect(
    nextDelay == const Duration(minutes: 3),
    'expected exact 3m upcoming reminder delay, got $nextDelay',
  );
  final lateDue = collectDueCalendarReminders(
    <CalendarAgendaEvent>[zeroAlarmEv],
    DateTime(2026, 12, 7, 14, 7, 0),
    <String>{},
    minWindow: const Duration(minutes: 6),
  );
  _expect(
    lateDue.length == 1,
    '6m fallback window must catch 0m alarm even 4m after start',
  );
}

void _testDateFormats() {
  const ics = '''
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:all-day-1
SUMMARY:Release Freeze
DTSTART;VALUE=DATE:20261207
DTEND;VALUE=DATE:20261208
END:VEVENT
BEGIN:VEVENT
UID:utc-1
SUMMARY:Global Sync
DTSTART:20261207T100000Z
DTEND:20261207T110000Z
END:VEVENT
BEGIN:VEVENT
UID:tzid-1
SUMMARY:Local Standup
DTSTART;TZID=Asia/Shanghai:20261207T093000
END:VEVENT
END:VCALENDAR
''';

  final events = parseIcsCalendar(ics);
  _expect(events.length == 3, 'expected 3 events, got ${events.length}');

  final allDay = events[0];
  _expect(allDay.title == 'Release Freeze', 'allDay title');
  _expect(allDay.allDay, 'allDay flag');
  _expect(allDay.start == DateTime(2026, 12, 7), 'allDay start');
  _expect(allDay.end == DateTime(2026, 12, 8), 'allDay end');
  _expect(allDay.timeLabel == 'All day', 'allDay timeLabel');

  final utcEv = events[1];
  _expect(utcEv.title == 'Global Sync', 'utc title');
  _expect(!utcEv.allDay, 'utc not allDay');
  _expect(
    utcEv.startMs == DateTime.utc(2026, 12, 7, 10, 0, 0).millisecondsSinceEpoch,
    'utc startMs',
  );
  _expect(
    utcEv.endMs == DateTime.utc(2026, 12, 7, 11, 0, 0).millisecondsSinceEpoch,
    'utc endMs',
  );

  final tzEv = events[2];
  _expect(tzEv.title == 'Local Standup', 'tzid title');
  _expect(!tzEv.allDay, 'tzid not allDay');
  _expect(tzEv.start == DateTime(2026, 12, 7, 9, 30, 0), 'tzid start');
  _expect(tzEv.end == DateTime(2026, 12, 7, 10, 30, 0), 'tzid default +1h');
}

Future<void> _testZeroIdleShellDataBus() async {
  final tempDir = await Directory.systemTemp.createTemp('denial_cal_test_');
  try {
    final icsFile = File('${tempDir.path}/work.ics');
    await icsFile.writeAsString('''
BEGIN:VCALENDAR
BEGIN:VEVENT
SUMMARY:Morning All Day
DTSTART;VALUE=DATE:20261207
END:VEVENT
BEGIN:VEVENT
SUMMARY:Past Event
DTSTART:20261207T080000
DTEND:20261207T083000
END:VEVENT
BEGIN:VEVENT
SUMMARY:Afternoon Architecture Review
LOCATION:Studio A
DTSTART:20261207T143000
DTEND:20261207T153000
END:VEVENT
BEGIN:VEVENT
SUMMARY:Next Week Planning
DTSTART:20261210T100000
DTEND:20261210T110000
END:VEVENT
BEGIN:VEVENT
SUMMARY:Far Future Ignored
DTSTART:20261225T100000
DTEND:20261225T110000
END:VEVENT
END:VCALENDAR
''');

    final now = DateTime(2026, 12, 7, 14, 0, 0);
    final bus = ShellDataBus();
    final svc = CalendarAgendaService(
      bus: bus,
      directories: <String>[tempDir.path],
      clock: () => now,
    );
    try {
      svc.attachToBus();
      _expect(svc.refreshCount == 0, 'zero-idle: no scan before subscribe');
      _expect(!svc.isPolling, 'zero-idle: no timer before subscribe');

      var notified = 0;
      final sub = bus.subscribe(<String>['calendar'], () => notified++);
      _expect(svc.isPolling, 'timer activates when subscribed');

      await svc.idle;
      _expect(
        svc.refreshCount == 1,
        'initial scan completed (got ${svc.refreshCount})',
      );
      _expect(notified >= 1, 'subscriber notified');

      final cal = bus.readTopic('calendar');
      _expect(cal['available'] == true, 'calendar available');
      _expect(cal['todayCount'] == 3, 'expected 3 today events');

      final todayEvents = (cal['todayEvents'] as List<Object?>)
          .cast<Map<String, Object?>>();
      _expect(todayEvents.length == 3, 'todayEvents length 3');

      final upcoming = cal['events'] as List<Object?>;
      _expect(upcoming.length == 4, '7-day upcoming excludes far future');

      final next = cal['nextEvent'] as Map<String, Object?>;
      _expect(next['title'] == 'Morning All Day', 'all-day sorts first');
      _expect(next['inMinutes'] == 0, 'in-progress event has inMinutes 0');

      final review = todayEvents.firstWhere(
        (e) => e['title'] == 'Afternoon Architecture Review',
      );
      _expect(review['location'] == 'Studio A', 'review location');
      _expect(review['inMinutes'] == 30, 'review inMinutes 30');
      _expect(review['allDay'] == false, 'review allDay false');

      sub.cancel();
      _expect(!svc.isPolling, 'timer stops on unsubscribe');

      await icsFile.writeAsString('''
BEGIN:VCALENDAR
BEGIN:VEVENT
SUMMARY:Updated Evening Call
DTSTART:20261207T160000
DTEND:20261207T170000
END:VEVENT
END:VCALENDAR
''');
      await svc.refresh(force: true);
      final updated = bus.readTopic('calendar');
      _expect(updated['todayCount'] == 1, 'updated todayCount 1');
      final nextUpdated = updated['nextEvent'] as Map<String, Object?>;
      _expect(nextUpdated['title'] == 'Updated Evening Call', 'updated title');
      _expect(nextUpdated['inMinutes'] == 120, 'updated inMinutes 120');
    } finally {
      svc.dispose();
    }
  } finally {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  }
}

Future<void> main() async {
  _testFoldedLinesAndEscaping();
  _testDateFormats();
  await _testZeroIdleShellDataBus();
}
