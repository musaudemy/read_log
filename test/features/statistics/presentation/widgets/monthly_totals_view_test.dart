// MonthlyTotalsView widget specs — Stage 2b (TC-G-MONTH-001).
//
// Renders monthRows (12 PeriodBuckets) as month rows: month NAME label (no
// year) + total + proportional bar. Chronological Jan → Dec (the anchor's
// calendar year); a zero month still renders.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/utils/date_range.dart';
import 'package:read_log/features/statistics/presentation/widgets/monthly_totals_view.dart';

import '../../../../helpers/pump_app.dart';

void main() {
  // The 12 calendar months of 2026 (Jan → Dec), via monthsIn.
  List<PeriodBucket> months() {
    final span =
        DateRange.forPeriod(Period.month, anchor: DateTime(2026, 6, 15));
    final buckets = DateRange.monthsIn(span);
    // Give a couple of months known totals; the rest 0.
    return [
      for (var i = 0; i < buckets.length; i++)
        PeriodBucket(
          buckets[i],
          buckets[i].start.month == 6
              ? 100
              : (buckets[i].start.month == 12 ? 30 : 0),
        ),
    ];
  }

  group('MonthlyTotalsView (TC-G-MONTH-001)', () {
    testWidgets('exactly 12 rows, ascending Jan → Dec, with totals',
        (tester) async {
      await tester.pumpApp(MonthlyTotalsView(months: months()));

      // 12 month rows → 12 proportional bars.
      expect(find.byType(LinearProgressIndicator), findsNWidgets(12));

      // Endpoint labels — month name only (no year; that's the window header).
      expect(find.text('January'), findsOneWidget);
      expect(find.text('December'), findsOneWidget);

      // Totals shown (June = 100, December = 30).
      expect(find.text('100 pages'), findsOneWidget);
      expect(find.text('30 pages'), findsOneWidget);
    });

    testWidgets('a zero-total month still renders a row', (tester) async {
      await tester.pumpApp(MonthlyTotalsView(months: months()));
      // August has a 0 total but is still a present row.
      expect(find.text('August'), findsOneWidget);
      // At least one "0 pages" label for the empty months.
      expect(find.text('0 pages'), findsWidgets);
    });

    testWidgets('bars proportional to the busiest month', (tester) async {
      await tester.pumpApp(MonthlyTotalsView(months: months()));
      final bars = tester
          .widgetList<LinearProgressIndicator>(
            find.byType(LinearProgressIndicator),
          )
          .toList();
      // The 100-page month fills its bar; the 30-page month is 0.3.
      expect(bars.any((b) => (b.value ?? 0) == 1.0), isTrue);
      expect(bars.any((b) => ((b.value ?? 0) - 0.3).abs() < 1e-9), isTrue);
    });

    testWidgets('builds under dark theme without exception', (tester) async {
      await tester.pumpApp(
        MonthlyTotalsView(months: months()),
        brightness: Brightness.dark,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
