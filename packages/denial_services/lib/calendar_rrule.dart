/// Pure-Dart RFC 5545 `RRULE` parser and occurrence expander for ICS calendars.
///
/// Supports `FREQ` (`DAILY`, `WEEKLY`, `MONTHLY`, `YEARLY`), `INTERVAL`,
/// `COUNT`, `UNTIL`, and `BYDAY` with a strict per-event expansion cap so
/// malformed or infinite rules never stall the event loop.
library;

/// Parsed RFC 5545 recurrence rule subset.
class CalendarRruleSpec {
  const CalendarRruleSpec({
    required this.freq,
    this.interval = 1,
    this.count,
    this.until,
    this.byDay = const <int>[],
  });

  /// `DAILY`, `WEEKLY`, `MONTHLY`, or `YEARLY`.
  final String freq;
  final int interval;
  final int? count;
  final DateTime? until;

  /// ISO weekdays (`DateTime.monday` 1 .. `DateTime.sunday` 7).
  final List<int> byDay;

  static CalendarRruleSpec? parse(
    String raw, {
    DateTime? Function(String)? parseDate,
  }) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    String? freq;
    var interval = 1;
    int? count;
    DateTime? until;
    final byDay = <int>[];

    for (final part in trimmed.split(';')) {
      final eq = part.indexOf('=');
      if (eq <= 0) continue;
      final key = part.substring(0, eq).trim().toUpperCase();
      final val = part.substring(eq + 1).trim().toUpperCase();
      switch (key) {
        case 'FREQ':
          if (const <String>{
            'DAILY',
            'WEEKLY',
            'MONTHLY',
            'YEARLY',
          }.contains(val)) {
            freq = val;
          }
        case 'INTERVAL':
          final n = int.tryParse(val);
          if (n != null && n >= 1) interval = n.clamp(1, 366);
        case 'COUNT':
          final n = int.tryParse(val);
          if (n != null && n >= 1) count = n.clamp(1, 1000);
        case 'UNTIL':
          until = parseDate?.call(val) ?? _parseCompactUntil(val);
        case 'BYDAY':
          for (final tok in val.split(',')) {
            final clean = tok.trim();
            if (clean.length < 2) continue;
            final code = clean.substring(clean.length - 2);
            final wd = _weekdayFromCode(code);
            if (wd != null && !byDay.contains(wd)) byDay.add(wd);
          }
      }
    }
    if (freq == null) return null;
    byDay.sort();
    return CalendarRruleSpec(
      freq: freq,
      interval: interval,
      count: count,
      until: until,
      byDay: List<int>.unmodifiable(byDay),
    );
  }

  static int? _weekdayFromCode(String code) => switch (code) {
    'MO' => DateTime.monday,
    'TU' => DateTime.tuesday,
    'WE' => DateTime.wednesday,
    'TH' => DateTime.thursday,
    'FR' => DateTime.friday,
    'SA' => DateTime.saturday,
    'SU' => DateTime.sunday,
    _ => null,
  };

  static DateTime? _parseCompactUntil(String raw) {
    final s = raw.trim();
    if (s.length < 8) return null;
    final y = int.tryParse(s.substring(0, 4));
    final mo = int.tryParse(s.substring(4, 6));
    final d = int.tryParse(s.substring(6, 8));
    if (y == null || mo == null || d == null) return null;
    if (s.length >= 15 && s[8] == 'T') {
      final hh = int.tryParse(s.substring(9, 11)) ?? 23;
      final mm = int.tryParse(s.substring(11, 13)) ?? 59;
      final ss = int.tryParse(s.substring(13, 15)) ?? 59;
      final isUtc = s.endsWith('Z');
      final dt = isUtc
          ? DateTime.utc(y, mo, d, hh, mm, ss).toLocal()
          : DateTime(y, mo, d, hh, mm, ss);
      return dt;
    }
    return DateTime(y, mo, d, 23, 59, 59);
  }
}

/// Expands start timestamps for [rrule] starting at [dtStart] up to
/// [windowEnd], capped at [maxOccurrences] (default 500) using DST-safe local
/// calendar arithmetic.
List<DateTime> expandCalendarRrule({
  required DateTime dtStart,
  required CalendarRruleSpec rrule,
  required DateTime windowEnd,
  int maxOccurrences = 500,
}) {
  final cap = maxOccurrences.clamp(1, 500);
  final effectiveEnd =
      rrule.until != null && rrule.until!.isBefore(windowEnd)
      ? rrule.until!
      : windowEnd;
  final out = <DateTime>[];

  void emit(DateTime dt) {
    if (dt.isBefore(dtStart)) return;
    if (dt.isAfter(effectiveEnd)) return;
    if (out.length >= cap) return;
    if (rrule.count != null && out.length >= rrule.count!) return;
    out.add(dt);
  }

  bool done() =>
      out.length >= cap || (rrule.count != null && out.length >= rrule.count!);

  switch (rrule.freq) {
    case 'DAILY':
      var step = 0;
      while (!done()) {
        final cur = DateTime(
          dtStart.year,
          dtStart.month,
          dtStart.day + step * rrule.interval,
          dtStart.hour,
          dtStart.minute,
          dtStart.second,
        );
        if (cur.isAfter(effectiveEnd)) break;
        emit(cur);
        step++;
        if (step > 4000) break;
      }
    case 'WEEKLY':
      final days = rrule.byDay.isNotEmpty
          ? rrule.byDay
          : <int>[dtStart.weekday];
      final weekMonday = DateTime(
        dtStart.year,
        dtStart.month,
        dtStart.day - (dtStart.weekday - 1),
        dtStart.hour,
        dtStart.minute,
        dtStart.second,
      );
      var week = 0;
      while (!done()) {
        final base = DateTime(
          weekMonday.year,
          weekMonday.month,
          weekMonday.day + week * 7 * rrule.interval,
          dtStart.hour,
          dtStart.minute,
          dtStart.second,
        );
        if (base.isAfter(effectiveEnd)) break;
        for (final wd in days) {
          final cur = DateTime(
            base.year,
            base.month,
            base.day + (wd - 1),
            dtStart.hour,
            dtStart.minute,
            dtStart.second,
          );
          emit(cur);
          if (done()) break;
        }
        week++;
        if (week > 1000) break;
      }
    case 'MONTHLY':
      var m = 0;
      while (!done()) {
        final targetMonth = dtStart.month + m * rrule.interval;
        final cur = _clampedMonthDate(
          dtStart.year,
          targetMonth,
          dtStart.day,
          dtStart.hour,
          dtStart.minute,
          dtStart.second,
        );
        if (cur.isAfter(effectiveEnd)) break;
        emit(cur);
        m++;
        if (m > 600) break;
      }
    case 'YEARLY':
      var y = 0;
      while (!done()) {
        final cur = _clampedMonthDate(
          dtStart.year + y * rrule.interval,
          dtStart.month,
          dtStart.day,
          dtStart.hour,
          dtStart.minute,
          dtStart.second,
        );
        if (cur.isAfter(effectiveEnd)) break;
        emit(cur);
        y++;
        if (y > 200) break;
      }
  }
  return out;
}

DateTime _clampedMonthDate(
  int year,
  int month,
  int day,
  int hour,
  int minute,
  int second,
) {
  final firstOfMonth = DateTime(year, month, 1);
  final lastDay = DateTime(firstOfMonth.year, firstOfMonth.month + 1, 0).day;
  final clampedDay = day.clamp(1, lastDay);
  return DateTime(
    firstOfMonth.year,
    firstOfMonth.month,
    clampedDay,
    hour,
    minute,
    second,
  );
}
