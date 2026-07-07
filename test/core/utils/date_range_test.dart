// Date-range / period specs (SP-04, test-specs §3.6–3.7).
// Week starts Monday. Ranges are inclusive civil-date ranges. All anchored on
// injected dates (no real `DateTime.now()`). daysIn must step by CALENDAR
// component so DST weeks still yield exactly N unique civil days.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/utils/date_range.dart';
import 'package:read_log/core/utils/zero_fill.dart';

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

  // ---------------------------------------------------------------------------
  // New period semantics (goals-and-analytics, Stage 2a):
  //   Day   = the calendar month containing the anchor.
  //   Week  = a 3-month window of whole Mon–Sun weeks ending the anchor's month.
  //   Month = a rolling 12-month window ending the anchor's month.
  // (Replaces the old rolling-7-day Day / single-week Week / single-month Month.)
  // ---------------------------------------------------------------------------
  group('forPeriod — Day = calendar month [goals-and-analytics]', () {
    test('TC-G-FORPERIOD-DAY 06-15 -> 06-01 .. 06-30 (whole month)', () {
      final r = DateRange.forPeriod(Period.day, anchor: d(2026, 6, 15));
      expectCivil(r.start, d(2026, 6, 1));
      expectCivil(r.endInclusive, d(2026, 6, 30));
    });
    test('Day 02-10 leap 2024 -> 02-01 .. 02-29', () {
      final r = DateRange.forPeriod(Period.day, anchor: d(2024, 2, 10));
      expectCivil(r.start, d(2024, 2, 1));
      expectCivil(r.endInclusive, d(2024, 2, 29));
    });
    test('Day 12-20 -> 12-01 .. 12-31 (no overflow next year)', () {
      final r = DateRange.forPeriod(Period.day, anchor: d(2026, 12, 20));
      expectCivil(r.start, d(2026, 12, 1));
      expectCivil(r.endInclusive, d(2026, 12, 31));
    });
  });

  group('forPeriod — Week = 3-month window of whole weeks', () {
    test('TC-G-FORPERIOD-WEEK 06-15 -> snaps outward to whole Mon–Sun weeks',
        () {
      // Anchor month = June (last month). Window months = Apr, May, Jun 2026.
      // Apr 1 2026 is a Wednesday → Monday on/before = Mar 30 2026.
      // Jun 30 2026 is a Tuesday → Sunday on/after = Jul 5 2026.
      final r = DateRange.forPeriod(Period.week, anchor: d(2026, 6, 15));
      expectCivil(r.start, d(2026, 3, 30)); // Monday
      expect(r.start.weekday, DateTime.monday);
      expectCivil(r.endInclusive, d(2026, 7, 5)); // Sunday
      expect(r.endInclusive.weekday, DateTime.sunday);
      // The window covers the anchor's whole month.
      expect(r.start.isAfter(d(2026, 4, 1)), isFalse);
      expect(r.endInclusive.isBefore(d(2026, 6, 30)), isFalse);
      // It is a whole number of 7-day weeks.
      expect(DateRange.daysIn(r).length % 7, 0);
    });
  });

  group('forPeriod — Month = the anchor calendar year', () {
    test('TC-G-FORPERIOD-MONTH 06-15 -> 2026-01-01 .. 2026-12-31', () {
      final r = DateRange.forPeriod(Period.month, anchor: d(2026, 6, 15));
      expectCivil(r.start, d(2026, 1, 1));
      expectCivil(r.endInclusive, d(2026, 12, 31));
      // The 12 calendar months Jan…Dec of the anchor's year.
      expect(DateRange.monthsIn(r).length, 12);
    });
    test('any month in a year yields that whole calendar year', () {
      final r = DateRange.forPeriod(Period.month, anchor: d(2026, 12, 20));
      expectCivil(r.start, d(2026, 1, 1));
      expectCivil(r.endInclusive, d(2026, 12, 31));
      expect(DateRange.monthsIn(r).length, 12);
    });
  });

  group('navigation anchors + forward clamp (D-FUTURE)', () {
    test('previousAnchor/nextAnchor step by the window size', () {
      // Day → one month.
      expectCivil(
        DateRange.previousAnchor(Period.day, d(2026, 6, 15)),
        d(2026, 5, 1),
      );
      expectCivil(
        DateRange.nextAnchor(Period.day, d(2026, 6, 15)),
        d(2026, 7, 1),
      );
      // Week → 3 months.
      expectCivil(
        DateRange.previousAnchor(Period.week, d(2026, 6, 15)),
        d(2026, 3, 1),
      );
      // Month → 12 months.
      expectCivil(
        DateRange.previousAnchor(Period.month, d(2026, 6, 15)),
        d(2025, 6, 1),
      );
    });

    test('previousAnchor crosses the year boundary safely', () {
      expectCivil(
        DateRange.previousAnchor(Period.day, d(2026, 1, 10)),
        d(2025, 12, 1),
      );
    });

    test('canStepForward: clamped at the present month, true for the past', () {
      final now = d(2026, 6, 15);
      // Already at the present month → cannot step forward (D-FUTURE).
      expect(DateRange.canStepForward(Period.day, d(2026, 6, 1), now), isFalse);
      expect(
        DateRange.canStepForward(Period.day, d(2026, 6, 30), now),
        isFalse,
      );
      // A past month can step forward.
      expect(DateRange.canStepForward(Period.day, d(2026, 5, 1), now), isTrue);
      // A would-be future month is also clamped (defensive).
      expect(DateRange.canStepForward(Period.day, d(2026, 7, 1), now), isFalse);
    });
  });

  // ---------------------------------------------------------------------------
  // Fold + grid helpers (goals-and-analytics Stage 2a, §2a.1 TC-G-FOLD-*).
  // monthGridDays = the weekday-aligned calendar grid; weeksIn/monthsIn = the
  // partitions foldByWeek/foldByMonth bucket a per-day series into. The core
  // invariant: every civil day lands in exactly one bucket and Σ buckets equals
  // the flat series total (no day skipped or double-counted).
  // ---------------------------------------------------------------------------
  group('monthGridDays — weekday-aligned month grid [TC-G-FOLD-GRID-*]', () {
    test('TC-G-FOLD-GRID-001 month starting Sunday → max 6 leading blanks', () {
      // 2026-03-01 is a Sunday → 6 leading blanks (Mon..Sat) before the 1st.
      final cells = DateRange.monthGridDays(d(2026, 3, 15));
      // Whole Mon–Sun rows.
      expect(cells.length % 7, 0);
      // index 0 is the Monday of the grid's first week.
      expect(cells.first.isBlank, isTrue);
      expect(cells.first.date, isNull);
      final leadingBlanks = cells.takeWhile((c) => c.isBlank).length;
      expect(
        leadingBlanks,
        6,
        reason: 'a Sunday-start month has 6 leading blanks',
      );
      // The first real cell is Mar 1.
      expectCivil(cells[6].date!, d(2026, 3, 1));
      // Every civil day Mar 1..Mar 31 appears exactly once.
      final realDays = [
        for (final c in cells)
          if (!c.isBlank) c.date!,
      ];
      expect(realDays.length, 31);
      _assertStrictlyIncreasingUniqueCivil(realDays);
      expectCivil(realDays.first, d(2026, 3, 1));
      expectCivil(realDays.last, d(2026, 3, 31));
    });

    test(
        'TC-G-FOLD-GRID-002 every civil day of the month is in exactly one cell',
        () {
      // June 2026 (30 days, June 1 is a Monday → 0 leading blanks).
      final cells = DateRange.monthGridDays(d(2026, 6, 15));
      expect(cells.length % 7, 0);
      final realDays = [
        for (final c in cells)
          if (!c.isBlank) c.date!,
      ];
      // The non-blank cells == daysIn(forPeriod(day, anchor)).
      final monthDays = DateRange.daysIn(
        DateRange.forPeriod(Period.day, anchor: d(2026, 6, 15)),
      );
      expect(realDays.length, monthDays.length);
      for (var i = 0; i < monthDays.length; i++) {
        expectCivil(realDays[i], monthDays[i]);
      }
      _assertStrictlyIncreasingUniqueCivil(realDays);
    });

    test('TC-G-FOLD-GRID-003 leap-February produces 29 day cells', () {
      final cells = DateRange.monthGridDays(d(2024, 2, 10));
      expect(cells.length % 7, 0);
      final realDays = [
        for (final c in cells)
          if (!c.isBlank) c.date!,
      ];
      expect(realDays.length, 29, reason: 'Feb 2024 has 29 days');
      expectCivil(realDays.first, d(2024, 2, 1));
      expectCivil(realDays.last, d(2024, 2, 29));
    });
  });

  group(
      'weeksIn / foldByWeek — week partition + sum invariant [TC-G-FOLD-WEEKS-*]',
      () {
    test('TC-G-FOLD-WEEKS-001 partitions every day into one bucket; Σ == total',
        () {
      final span = DateRange.forPeriod(Period.week, anchor: d(2026, 6, 15));
      final days = DateRange.daysIn(span);
      // Deterministic per-day pages: day-of-month, so the totals are non-trivial.
      final series = [for (final day in days) DatePoint(day, day.day)];
      final flatTotal = series.fold<int>(0, (a, p) => a + p.pages);

      final buckets = DateRange.weeksIn(span);
      // Each bucket is exactly 7 contiguous Mon..Sun civil days.
      for (final b in buckets) {
        expect(b.start.weekday, DateTime.monday);
        expect(b.endInclusive.weekday, DateTime.sunday);
        expect(DateRange.daysIn(b).length, 7);
      }
      // Every civil day of the span lands in exactly one week bucket.
      final covered = <String>{};
      for (final b in buckets) {
        for (final day in DateRange.daysIn(b)) {
          final key = '${day.year}-${day.month}-${day.day}';
          expect(covered.add(key), isTrue, reason: 'day $key in two buckets');
        }
      }
      for (final day in days) {
        final key = '${day.year}-${day.month}-${day.day}';
        expect(covered.contains(key), isTrue, reason: 'day $key in no bucket');
      }

      final folded = foldByWeek(series, span);
      final foldTotal = folded.fold<int>(0, (a, b) => a + b.pages);
      expect(foldTotal, flatTotal, reason: 'Σ(week buckets) == Σ(series)');
    });

    test(
        'TC-G-FOLD-WEEKS-DST-SPRING spring-forward week folds to 7 unique days',
        () {
      // The Jan–Mar window (anchor 2026-03-08) contains the spring-forward week.
      final span = DateRange.forPeriod(Period.week, anchor: d(2026, 3, 8));
      final weeks = DateRange.weeksIn(span);
      final springWeek = weeks.firstWhere(
        (w) => DateRange.daysIn(w).any((day) => day.month == 3 && day.day == 8),
      );
      final days = DateRange.daysIn(springWeek);
      expect(days.length, 7);
      _assertStrictlyIncreasingUniqueCivil(days);
      expect(days.where((x) => x.month == 3 && x.day == 8).length, 1);
    });

    test('TC-G-FOLD-WEEKS-DST-FALL fall-back week folds to 7 unique days', () {
      final span = DateRange.forPeriod(Period.week, anchor: d(2026, 11, 1));
      final weeks = DateRange.weeksIn(span);
      final fallWeek = weeks.firstWhere(
        (w) =>
            DateRange.daysIn(w).any((day) => day.month == 11 && day.day == 1),
      );
      final days = DateRange.daysIn(fallWeek);
      expect(days.length, 7);
      _assertStrictlyIncreasingUniqueCivil(days);
      // The repeated-hour date appears exactly once.
      expect(days.where((x) => x.month == 11 && x.day == 1).length, 1);
    });

    test('TC-G-FOLD-WEEKS-YEAR a Dec→Jan week stays one bucket', () {
      // 2027-01-03 is a Sunday → its Mon..Sun week is 2026-12-28..2027-01-03,
      // crossing the year boundary as a single bucket.
      final week = DateRange(
        DateRange.startOfWeek(d(2027, 1, 3)),
        DateRange.endOfWeek(d(2027, 1, 3)),
      );
      final days = DateRange.daysIn(week);
      expect(days.length, 7);
      expectCivil(days.first, d(2026, 12, 28));
      expectCivil(days.last, d(2027, 1, 3));
      // It is a single bucket of weeksIn over itself.
      final buckets = DateRange.weeksIn(week);
      expect(buckets.length, 1);
      _assertStrictlyIncreasingUniqueCivil(days);
    });
  });

  group(
      'monthsIn / foldByMonth — month partition + sum invariant [TC-G-FOLD-MONTHS-*]',
      () {
    test('TC-G-FOLD-MONTHS-001 12 month buckets; ascending; Σ == total', () {
      final span = DateRange.forPeriod(Period.month, anchor: d(2026, 6, 15));
      final days = DateRange.daysIn(span);
      final series = [for (final day in days) DatePoint(day, day.day)];
      final flatTotal = series.fold<int>(0, (a, p) => a + p.pages);

      final buckets = DateRange.monthsIn(span);
      expect(buckets.length, 12, reason: 'calendar year (12 months)');
      // Ascending, Jan → Dec of the anchor's year (2026).
      expectCivil(buckets.first.start, d(2026, 1, 1));
      expectCivil(buckets.last.endInclusive, d(2026, 12, 31));

      // Every day in exactly one month bucket.
      final covered = <String>{};
      for (final b in buckets) {
        for (final day in DateRange.daysIn(b)) {
          final key = '${day.year}-${day.month}-${day.day}';
          expect(covered.add(key), isTrue);
        }
      }
      expect(covered.length, days.length);

      final folded = foldByMonth(series, span);
      final foldTotal = folded.fold<int>(0, (a, b) => a + b.pages);
      expect(foldTotal, flatTotal, reason: 'Σ(month buckets) == Σ(series)');
    });

    test('TC-G-FOLD-MONTHS-LEAP a window incl. Feb-2024 buckets all 29 days',
        () {
      // 12-month window ending 2024-03 → includes Feb 2024 (29 days).
      final span = DateRange.forPeriod(Period.month, anchor: d(2024, 3, 10));
      // 1 page per day so a month bucket's total == its day count.
      final series = [
        for (final day in DateRange.daysIn(span)) DatePoint(day, 1),
      ];
      final folded = foldByMonth(series, span);
      final febBucket = folded.firstWhere(
        (b) => b.range.start.year == 2024 && b.range.start.month == 2,
      );
      expect(febBucket.pages, 29, reason: 'Feb 2024 has 29 days');
    });
  });

  group('fold partitions agree [TC-G-FOLD-PROP]', () {
    test('week-fold-sum == month-fold-sum == flat-sum over random series', () {
      final rng = Random(20260615);
      for (var i = 0; i < 50; i++) {
        // A random anchor within a few years; use the Month window (12 months)
        // and the Week window (3 months) over the SAME anchor month so both
        // partitions cover their own span fully.
        final anchor = d(2024 + rng.nextInt(3), rng.nextInt(12) + 1, 15);
        final monthSpan = DateRange.forPeriod(Period.month, anchor: anchor);
        final weekSpan = DateRange.forPeriod(Period.week, anchor: anchor);

        final monthSeries = [
          for (final day in DateRange.daysIn(monthSpan))
            DatePoint(day, rng.nextInt(100)),
        ];
        final monthFlat = monthSeries.fold<int>(0, (a, p) => a + p.pages);
        final monthFold = foldByMonth(monthSeries, monthSpan)
            .fold<int>(0, (a, b) => a + b.pages);
        expect(monthFold, monthFlat, reason: 'month partition lossless (i=$i)');

        final weekSeries = [
          for (final day in DateRange.daysIn(weekSpan))
            DatePoint(day, rng.nextInt(100)),
        ];
        final weekFlat = weekSeries.fold<int>(0, (a, p) => a + p.pages);
        final weekFold = foldByWeek(weekSeries, weekSpan)
            .fold<int>(0, (a, b) => a + b.pages);
        expect(weekFold, weekFlat, reason: 'week partition lossless (i=$i)');
      }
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
      // Build the single Mon–Sun week DIRECTLY (forPeriod(week) is now a 3-month
      // window, not one week — the DST-safety contract is about daysIn over a
      // week, so construct it from startOfWeek/endOfWeek).
      final week = DateRange(
        DateRange.startOfWeek(d(2026, 3, 8)),
        DateRange.endOfWeek(d(2026, 3, 8)),
      );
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
      // Build the single Mon–Sun week DIRECTLY (see TC-DATE-DST-001).
      final week = DateRange(
        DateRange.startOfWeek(d(2026, 11, 1)),
        DateRange.endOfWeek(d(2026, 11, 1)),
      );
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
