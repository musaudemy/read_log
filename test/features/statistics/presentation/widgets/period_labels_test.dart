// PeriodLabels.windowLabel specs — goals-and-analytics navigator header.
//
// Pure formatting, no DateTime.now(). The headline assertion is the Week
// window: its label must read the LOGICAL 3-month range derived from the anchor
// (Apr – Jun for a June anchor), NOT the Mon–Sun-snapped span of
// DateRange.forPeriod (whose start can fall in the previous month and end in the
// next, yielding a misleading 4–5 month label). The per-week rows keep their
// correct Mon–Sun spans — only this header label is logical.
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/utils/date_range.dart';
import 'package:read_log/features/statistics/presentation/widgets/period_labels.dart';

void main() {
  group('PeriodLabels.windowLabel — Week (logical month range, not snapped)',
      () {
    test('a June 2026 anchor labels the Week window "Apr – Jun 2026"', () {
      // forPeriod(week, June 2026) snaps OUTWARD: start = Mon 2026-03-30 (March!),
      // end = Sun 2026-07-05 (July!) — a naive span label would say "Mar – Jul".
      // The fix labels the logical kWeekWindowMonths (3) months ending June.
      final anchor = DateTime(2026, 6, 15);
      expect(PeriodLabels.windowLabel(Period.week, anchor), 'Apr – Jun 2026');
    });

    test('the logical Week label never matches the snapped-span label', () {
      final anchor = DateTime(2026, 6, 15);
      final snapped = DateRange.forPeriod(Period.week, anchor: anchor);
      // The snapped span crosses March..July; the logical label is Apr..Jun, so
      // it must NOT claim March or July.
      final label = PeriodLabels.windowLabel(Period.week, anchor);
      expect(snapped.start.month, 3); // sanity: span really did snap into March
      expect(snapped.endInclusive.month, 7); // ...and out into July
      expect(label.contains('Mar'), isFalse);
      expect(label.contains('Jul'), isFalse);
    });

    test('a January anchor crosses the year boundary (Nov 2025 – Jan 2026)',
        () {
      final anchor = DateTime(2026, 1, 10);
      expect(
        PeriodLabels.windowLabel(Period.week, anchor),
        'Nov 2025 – Jan 2026',
      );
    });
  });

  group('PeriodLabels.windowLabel — Day & Month (unchanged)', () {
    test('Day labels the calendar month', () {
      expect(
        PeriodLabels.windowLabel(Period.day, DateTime(2026, 6, 15)),
        'June 2026',
      );
    });

    test('Month labels the calendar year', () {
      // The Month view is one whole calendar year, so the header is just the
      // anchor's year (the per-month rows carry the month names).
      expect(
        PeriodLabels.windowLabel(Period.month, DateTime(2026, 6, 15)),
        '2026',
      );
    });
  });
}
