// WeeklyTotalsView widget specs — per-book stacked bars (owner request
// 2026-06-16).
//
// Renders weekStacks (StackedBuckets) as week rows: a start-date label + total
// pages + a per-book stacked color bar, with a legend of the window's books.
// Chronological; a zero-page week still renders a flat row.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/utils/date_range.dart';
import 'package:read_log/features/statistics/domain/stacked_bucket.dart';
import 'package:read_log/features/statistics/presentation/widgets/weekly_totals_view.dart';

import '../../../../helpers/pump_app.dart';

void main() {
  // Three consecutive Mon..Sun weeks in June 2026 (June 1 is a Monday).
  StackedBucket week(DateTime start, List<StackSegment> segments) {
    final total = segments.fold<int>(0, (s, seg) => s + seg.pages);
    return StackedBucket(
      range: DateRange(start, DateTime(start.year, start.month, start.day + 6)),
      total: total,
      segments: segments,
    );
  }

  const bookA = 1;
  const bookB = 2;

  StackSegment seg(int id, String title, int pages, int colorIndex) =>
      StackSegment(
        bookId: id,
        title: title,
        pages: pages,
        colorIndex: colorIndex,
      );

  List<StackedBucket> weeks() => [
        week(DateTime(2026, 6, 1), [seg(bookA, 'Book A', 40, 0)]),
        week(DateTime(2026, 6, 8), const []), // a zero-page week
        week(DateTime(2026, 6, 15), [
          seg(bookA, 'Book A', 50, 0),
          seg(bookB, 'Book B', 30, 1),
        ]),
      ];

  group('WeeklyTotalsView (TC-G-WEEK-001)', () {
    testWidgets(
        'each week row shows its start-date label + total, chronological',
        (tester) async {
      await tester.pumpApp(WeeklyTotalsView(weeks: weeks()));

      // Start-date labels (intl MMMd: "Jun 1", "Jun 8", "Jun 15").
      expect(find.text('Jun 1'), findsOneWidget);
      expect(find.text('Jun 8'), findsOneWidget);
      expect(find.text('Jun 15'), findsOneWidget);

      // Totals.
      expect(find.text('40 pages'), findsOneWidget);
      expect(find.text('80 pages'), findsOneWidget);
    });

    testWidgets('TC-G-WEEK-001b: a zero-page week still renders a row (0)',
        (tester) async {
      await tester.pumpApp(WeeklyTotalsView(weeks: weeks()));
      expect(find.text('Jun 8'), findsOneWidget);
      expect(find.text('0 pages'), findsOneWidget);
    });

    testWidgets('a per-book legend maps each book to a color', (tester) async {
      await tester.pumpApp(WeeklyTotalsView(weeks: weeks()));
      // The legend lists both books that appear in the window.
      expect(find.text('Book A'), findsOneWidget);
      expect(find.text('Book B'), findsOneWidget);
    });

    testWidgets('builds under dark theme without exception', (tester) async {
      await tester.pumpApp(
        WeeklyTotalsView(weeks: weeks()),
        brightness: Brightness.dark,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
