// Date-range / period specs (SP-04, test-specs §3.6–3.7).
// Week starts Monday. Ranges are inclusive civil-date ranges. All anchored on
// injected dates (no real `DateTime.now()`). daysIn must step by CALENDAR
// component so DST weeks still yield exactly N unique civil days.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/utils/date_range.dart';

void main() {
  DateTime d(int y, int m, int day, [int h = 0, int min = 0]) =>
      DateTime(y, m, day, h, min);

  // Compare only the civil (y/m/d) part of a DateTime.
  void expectCivil(DateTime actual, DateTime expected, {String? reason}) {
    expect(
      [actual.year, actual.month, actual.day],
      [expected.year, expected.month, expected.day],
      reason: reason ?? 'civil-date mismatch: $actual vs $expected',
    );
  }

  group('forPeriod — Day = rolling last 7 days, today=end [§3.6 / Q4]', () {
    test('TC-DATE-DAY-001 Day anchor 2026-06-01 -> 05-26 .. 06-01', () {
      final r = DateRange.forPeriod(Period.day, anchor: d(2026, 6, 1));
      expectCivil(r.start, d(2026, 5, 26));
      expectCivil(r.endInclusive, d(2026, 6, 1));
    });
  });

  group('forPeriod — Week (Monday-first) [§3.6]', () {
    test('TC-DATE-WEEK-001 Wed 06-03 -> Mon 06-01 .. Sun 06-07', () {
      final r = DateRange.forPeriod(Period.week, anchor: d(2026, 6, 3));
      expectCivil(r.start, d(2026, 6, 1));
      expectCivil(r.endInclusive, d(2026, 6, 7));
    });
    test('TC-DATE-WEEK-002 Mon 06-01 -> start == anchor day', () {
      final r = DateRange.forPeriod(Period.week, anchor: d(2026, 6, 1));
      expectCivil(r.start, d(2026, 6, 1));
      expectCivil(r.endInclusive, d(2026, 6, 7));
    });
    test('TC-DATE-WEEK-003 Sun 06-07 -> belongs to prior Mon week', () {
      final r = DateRange.forPeriod(Period.week, anchor: d(2026, 6, 7));
      expectCivil(r.start, d(2026, 6, 1));
      expectCivil(r.endInclusive, d(2026, 6, 7));
    });
    test('TC-DATE-WEEK-004 Thu 2026-12-31 -> crosses year boundary', () {
      final r = DateRange.forPeriod(Period.week, anchor: d(2026, 12, 31));
      expectCivil(r.start, d(2026, 12, 28)); // Mon
      expectCivil(r.endInclusive, d(2027, 1, 3)); // Sun
    });
  });

  group('forPeriod — Month [§3.6]', () {
    test('TC-DATE-MONTH-001 06-15 -> 06-01 .. 06-30 (30-day)', () {
      final r = DateRange.forPeriod(Period.month, anchor: d(2026, 6, 15));
      expectCivil(r.start, d(2026, 6, 1));
      expectCivil(r.endInclusive, d(2026, 6, 30));
    });
    test('TC-DATE-MONTH-002 02-10 non-leap 2026 -> 02-01 .. 02-28', () {
      final r = DateRange.forPeriod(Period.month, anchor: d(2026, 2, 10));
      expectCivil(r.start, d(2026, 2, 1));
      expectCivil(r.endInclusive, d(2026, 2, 28));
    });
    test('TC-DATE-MONTH-003 02-10 leap 2024 -> 02-01 .. 02-29', () {
      final r = DateRange.forPeriod(Period.month, anchor: d(2024, 2, 10));
      expectCivil(r.start, d(2024, 2, 1));
      expectCivil(r.endInclusive, d(2024, 2, 29));
    });
    test('TC-DATE-MONTH-004 12-20 -> 12-01 .. 12-31 (no overflow next year)',
        () {
      final r = DateRange.forPeriod(Period.month, anchor: d(2026, 12, 20));
      expectCivil(r.start, d(2026, 12, 1));
      expectCivil(r.endInclusive, d(2026, 12, 31));
    });
  });

  group('startOfDay / endOfDay [§3.6 TC-DATE-001]', () {
    test('TC-DATE-001 startOfDay = 00:00; endOfDay < next-day 00:00', () {
      final anchor = d(2026, 6, 1, 23, 59);
      final start = DateRange.startOfDay(anchor);
      final end = DateRange.endOfDay(anchor);
      final startParts = [
        start.hour,
        start.minute,
        start.second,
        start.millisecond,
      ];
      expect(startParts, [0, 0, 0, 0]);
      expectCivil(start, d(2026, 6, 1));
      final nextMidnight = DateTime(2026, 6, 2);
      expect(
        end.isBefore(nextMidnight),
        isTrue,
        reason: 'endOfDay must be strictly before next-day midnight',
      );
      expect(end.isAfter(start), isTrue);
      expectCivil(end, d(2026, 6, 1));
    });

    test('startOfWeek (Monday) and startOfMonth helpers', () {
      expectCivil(DateRange.startOfWeek(d(2026, 6, 3)), d(2026, 6, 1));
      expectCivil(DateRange.startOfWeek(d(2026, 6, 1)), d(2026, 6, 1));
      expectCivil(DateRange.startOfWeek(d(2026, 6, 7)), d(2026, 6, 1));
      expectCivil(DateRange.startOfMonth(d(2026, 6, 15)), d(2026, 6, 1));
    });
  });

  group('daysIn — inclusive civil-date axis [§3.7]', () {
    test('TC-DATE-DAYS-001 05-26 .. 06-01 -> 7 days, in order, no dupes', () {
      final days = DateRange.daysIn(
        DateRange(d(2026, 5, 26), d(2026, 6, 1)),
      );
      expect(days.length, 7);
      expectCivil(days.first, d(2026, 5, 26));
      expectCivil(days.last, d(2026, 6, 1));
      _assertStrictlyIncreasingUniqueCivil(days);
    });

    test('TC-DATE-DAYS-002 single-day range -> 1 day', () {
      final days = DateRange.daysIn(DateRange(d(2026, 6, 1), d(2026, 6, 1)));
      expect(days.length, 1);
      expectCivil(days.single, d(2026, 6, 1));
    });

    test('TC-DATE-DAYS-003 06-01 .. 06-30 -> 30 days', () {
      final days = DateRange.daysIn(DateRange(d(2026, 6, 1), d(2026, 6, 30)));
      expect(days.length, 30);
      _assertStrictlyIncreasingUniqueCivil(days);
    });

    test('crosses month boundary -> correct count & sequence', () {
      // 2026-01-30 .. 2026-02-02 => Jan30, Jan31, Feb1, Feb2 = 4 days.
      final days = DateRange.daysIn(DateRange(d(2026, 1, 30), d(2026, 2, 2)));
      expect(days.length, 4);
      expectCivil(days[0], d(2026, 1, 30));
      expectCivil(days[1], d(2026, 1, 31));
      expectCivil(days[2], d(2026, 2, 1));
      expectCivil(days[3], d(2026, 2, 2));
    });

    // DST guards: the WHOLE point is that daysIn steps by calendar component,
    // NOT Duration(days:1). If it used 24h Duration arithmetic, a spring-forward
    // (23h) day would skip a date and a fall-back (25h) day would duplicate one.
    // We assert exactly 7 unique, strictly-increasing civil days across each
    // transition week. These pass regardless of the host zone (the calendar-step
    // contract holds everywhere) and would FAIL a Duration-based implementation
    // in a DST zone.
    test('TC-DATE-DST-001 spring-forward week (US 2026-03-08) -> 7 unique days',
        () {
      // US spring-forward 2026 = Sun Mar 8. Its Mon..Sun week = Mar 2..Mar 8.
      final week = DateRange.forPeriod(Period.week, anchor: d(2026, 3, 8));
      final days = DateRange.daysIn(week);
      expect(
        days.length,
        7,
        reason: 'spring-forward week must be 7 civil days',
      );
      expectCivil(days.first, d(2026, 3, 2));
      expectCivil(days.last, d(2026, 3, 8));
      _assertStrictlyIncreasingUniqueCivil(days);
      // Explicitly assert the transition date is present exactly once.
      final mar8 = days.where((x) => x.month == 3 && x.day == 8).toList();
      expect(mar8.length, 1);
    });

    test('TC-DATE-DST-002 fall-back week (US 2026-11-01) -> 7 unique days', () {
      // US fall-back 2026 = Sun Nov 1. Its Mon..Sun week = Oct 26..Nov 1.
      final week = DateRange.forPeriod(Period.week, anchor: d(2026, 11, 1));
      final days = DateRange.daysIn(week);
      expect(days.length, 7, reason: 'fall-back week must be 7 civil days');
      expectCivil(days.first, d(2026, 10, 26));
      expectCivil(days.last, d(2026, 11, 1));
      _assertStrictlyIncreasingUniqueCivil(days);
      // The repeated-hour date must NOT be duplicated.
      final nov1 = days.where((x) => x.month == 11 && x.day == 1).toList();
      expect(nov1.length, 1);
    });

    test('TC-DATE-DAYS-PROP-001 random range len L -> exactly L unique days',
        () {
      final rng = Random(2026);
      for (var i = 0; i < 200; i++) {
        final l = rng.nextInt(400) + 1; // [1,400]
        final start = DateTime(2026, 1, 1);
        final end = DateTime(start.year, start.month, start.day + (l - 1));
        final days = DateRange.daysIn(DateRange(start, end));
        expect(days.length, l, reason: 'L=$l');
        _assertStrictlyIncreasingUniqueCivil(days);
      }
    });
  });

  group('DateRange value semantics', () {
    test('equal ranges are == and share hashCode', () {
      final a = DateRange(d(2026, 6, 1), d(2026, 6, 7));
      final b = DateRange(d(2026, 6, 1), d(2026, 6, 7));
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });
    test('different ranges are not equal', () {
      expect(
        DateRange(d(2026, 6, 1), d(2026, 6, 7)),
        isNot(DateRange(d(2026, 6, 1), d(2026, 6, 8))),
      );
    });
  });
}

/// Assert every element is a strictly-increasing, unique civil date.
void _assertStrictlyIncreasingUniqueCivil(List<DateTime> days) {
  final seen = <String>{};
  for (var i = 0; i < days.length; i++) {
    final key = '${days[i].year}-${days[i].month}-${days[i].day}';
    expect(seen.add(key), isTrue, reason: 'duplicate civil date $key');
    if (i > 0) {
      final prev = days[i - 1];
      final cur = days[i];
      final prevCivil = DateTime(prev.year, prev.month, prev.day);
      final curCivil = DateTime(cur.year, cur.month, cur.day);
      expect(
        curCivil.isAfter(prevCivil),
        isTrue,
        reason: 'not strictly increasing at index $i: $prev -> $cur',
      );
    }
  }
}
