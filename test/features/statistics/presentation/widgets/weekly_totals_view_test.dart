// WeeklyTotalsView widget specs — Stage 2b (TC-G-WEEK-001).
//
// Renders weekRows (PeriodBuckets) as week rows: Mon..Sun span + total pages +
// proportional bar. Chronological; a zero-page week still renders.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/utils/date_range.dart';
import 'package:read_log/features/statistics/presentation/widgets/weekly_totals_view.dart';

import '../../../../helpers/pump_app.dart';

void main() {
  // Three consecutive Mon..Sun weeks in June 2026 (June 1 is a Monday).
  List<PeriodBucket> weeks() => [
        PeriodBucket(
          DateRange(DateTime(2026, 6, 1), DateTime(2026, 6, 7)),
          40,
        ),
        PeriodBucket(
          DateRange(DateTime(2026, 6, 8), DateTime(2026, 6, 14)),
          0,
        ),
        PeriodBucket(
          DateRange(DateTime(2026, 6, 15), DateTime(2026, 6, 21)),
          80,
        ),
      ];

  group('WeeklyTotalsView (TC-G-WEEK-001)', () {
    testWidgets('each week row shows its span + total pages, chronological',
        (tester) async {
      await tester.pumpApp(WeeklyTotalsView(weeks: weeks()));

      // Span labels (intl MMMd: "Jun 1", "Jun 7", ...).
      expect(find.text('Jun 1 – Jun 7'), findsOneWidget);
      expect(find.text('Jun 8 – Jun 14'), findsOneWidget);
      expect(find.text('Jun 15 – Jun 21'), findsOneWidget);

      // Totals.
      expect(find.text('40 pages'), findsOneWidget);
      expect(find.text('80 pages'), findsOneWidget);
    });

    testWidgets('TC-G-WEEK-001b: a zero-page week still renders a row (0)',
        (tester) async {
      await tester.pumpApp(WeeklyTotalsView(weeks: weeks()));
      // The empty middle week renders its span and a 0 total.
      expect(find.text('Jun 8 – Jun 14'), findsOneWidget);
      expect(find.text('0 pages'), findsOneWidget);
      // One progress bar per week (3).
      expect(find.byType(LinearProgressIndicator), findsNWidgets(3));
    });

    testWidgets('bars are proportional to the busiest week', (tester) async {
      await tester.pumpApp(WeeklyTotalsView(weeks: weeks()));
      final bars = tester
          .widgetList<LinearProgressIndicator>(
            find.byType(LinearProgressIndicator),
          )
          .toList();
      // Week order: 40 (=0.5), 0 (=0), 80 (=1.0) — max is 80.
      expect(bars[0].value, closeTo(0.5, 1e-9));
      expect(bars[1].value, 0.0);
      expect(bars[2].value, closeTo(1.0, 1e-9));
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
