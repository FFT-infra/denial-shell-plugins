import 'dart:io';

import 'package:denial_services/calendar_agenda_service.dart';
import 'package:denial_services/color_grade_controller.dart';

void _expect(bool cond, String msg) {
  if (!cond) throw StateError('FAIL: $msg');
}

void main() {
  // 1. ICS RRULE DAILY with COUNT.
  const dailyIcs = '''
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:daily-1
SUMMARY:Daily Standup
DTSTART:20261209T090000
DTEND:20261209T093000
RRULE:FREQ=DAILY;INTERVAL=1;COUNT=4
BEGIN:VALARM
TRIGGER:-PT10M
END:VALARM
END:VEVENT
END:VCALENDAR
''';
  final dailyEvents = parseIcsCalendar(
    dailyIcs,
    recurrenceHorizon: DateTime(2026, 12, 31),
  );
  _expect(dailyEvents.length == 4, 'DAILY COUNT=4 expands to 4 events');
  _expect(
    dailyEvents.last.start.day == 12 &&
        dailyEvents.last.reminderMinutes.contains(10),
    'expanded instances preserve date step and VALARM reminders',
  );

  // 2. ICS RRULE WEEKLY with BYDAY and UNTIL.
  const weeklyIcs = '''
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:weekly-1
SUMMARY:MWF Review
DTSTART:20261207T100000
DTEND:20261207T110000
RRULE:FREQ=WEEKLY;BYDAY=MO,WE,FR;UNTIL=20261213T235959
END:VEVENT
END:VCALENDAR
''';
  final weeklyEvents = parseIcsCalendar(
    weeklyIcs,
    recurrenceHorizon: DateTime(2027, 1, 1),
  );
  _expect(weeklyEvents.length == 3, 'WEEKLY MO,WE,FR expands to 3 events');
  _expect(
    weeklyEvents.map((e) => e.start.day).join(',') == '7,9,11',
    'matches Mon 7, Wed 9, Fri 11',
  );

  // 3. Hard cap at 500 occurrences for unbounded rules.
  final capped = expandCalendarRrule(
    dtStart: DateTime(2026, 1, 1, 8, 0),
    rrule: CalendarRruleSpec.parse('FREQ=DAILY')!,
    windowEnd: DateTime(2030, 1, 1),
  );
  _expect(capped.length == 500, 'caps unbounded expansion at 500');

  // 4. ColorGradeSnapshot round-trip & clamping.
  final snap = ColorGradeSnapshot.fromGradeMap(const <String, Object?>{
    'temperature': 2.5,
    'gamma': 1.2,
    'saturation': 0.85,
  });
  _expect(snap.temperature == 1.0, 'clamps temperature to 1.0');
  _expect(snap.gamma == 1.2 && !snap.isNeutral, 'parses gamma & non-neutral');
  _expect(const ColorGradeSnapshot().isNeutral, 'default snapshot is neutral');

  // 5. Denial 0.7.1 color.outputs.get CRTC hardware pipeline parsing.
  final outputs = ColorOutputPipelineStatus.parseOutputsResponse(
    const <String, Object?>{
      'outputs': <Object?>[
        <String, Object?>{
          'output': 'DSI-1',
          'display': 'Built-in OLED',
          'matrix': 'display',
          'curves': 'gpu',
          'table': 'gpu',
          'reason': 'no_color_pipeline',
          'now': 'display',
        },
        <String, Object?>{
          'output': 'DP-1',
          'display': 'External 4K',
          'matrix': 'display',
          'curves': 'display',
          'table': 'gpu',
          'now': 'gpu',
        },
      ],
    },
  );
  _expect(outputs.length == 2, 'parses two color output pipelines');
  _expect(
    outputs[0].isHardwareCrtc &&
        outputs[0].supportsCrtcMatrix &&
        !outputs[0].supportsCrtcCurves &&
        outputs[0].reason == 'no_color_pipeline',
    'DSI-1 reports hardware CRTC matrix path',
  );
  _expect(
    outputs[1].usesGpuCopy && outputs[1].supportsCrtcCurves,
    'DP-1 reports GPU scene-copy path with CRTC curve capability',
  );

  stdout.writeln('calendar_rrule_color_test: ALL PASSED');
}
