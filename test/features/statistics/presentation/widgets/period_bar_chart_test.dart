// PeriodBarChart widget specs — test-specs §6.3 (TC-WID-CHART-001/002).
//
// A thin fl_chart wrapper. Asserts it renders one bar per civil day INCLUDING
// zero-days (continuous axis), and shows a friendly empty message (no
// exception) for an all-zero / empty series. No business math here — the cubit
// supplies the zero-filled series.
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/features/statistics/domain/statistics_repository.dart';
import 'package:read_log/features/statistics/presentation/widgets/period_bar_chart.dart';

import '../../../../helpers/pump_app.dart';

void main() {
  // A 7-day series including zero days (05-26..05-30 = 0), then 20 and 45.
  List<DayPages> sevenDayWithZeros() => [
        DayPages(DateTime(2026, 5, 26), 0),
        DayPages(DateTime(2026, 5, 27), 0),
        DayPages(DateTime(2026, 5, 28), 0),
        DayPages(DateTime(2026, 5, 29), 0),
        DayPages(DateTime(2026, 5, 30), 0),
        DayPages(DateTime(2026, 5, 31), 20),
        DayPages(DateTime(2026, 6, 1), 45),
      ];

  group('PeriodBarChart', () {
    testWidgets(
        'TC-WID-CHART-001: 7-day series incl. zero days → renders 7 bars '
        '(zero-days present, axis continuous)', (tester) async {
      await tester.pumpApp(PeriodBarChart(series: sevenDayWithZeros()));

      final chart = tester.widget<BarChart>(find.byType(BarChart));
      final groups = chart.data.barGroups;
      // One bar group per civil day — including the five zero days.
      expect(groups.length, 7);
      // Each group has exactly one rod; the zero days are present as zero-height
      // rods (toY == 0) so the axis stays continuous rather than skipping them.
      final toYs = groups.map((g) => g.barRods.single.toY).toList();
      expect(toYs, [0, 0, 0, 0, 0, 20, 45]);
    });

    testWidgets(
        'TC-WID-CHART-001 (highlight): the highlighted day is drawn in the '
        'primary color; others muted', (tester) async {
      final series = sevenDayWithZeros();
      await tester.pumpApp(
        PeriodBarChart(series: series, highlightDate: DateTime(2026, 6, 1)),
      );

      final chart = tester.widget<BarChart>(find.byType(BarChart));
      final rods = chart.data.barGroups.map((g) => g.barRods.single).toList();
      // The last bar (06-01, the highlight) is fully opaque; an earlier one is
      // the muted (alpha < 1) tone.
      expect(rods.last.color!.a, 1.0);
      expect(rods.first.color!.a, lessThan(1.0));
    });

    testWidgets(
        'TC-WID-CHART-002: all-zero series → friendly empty message, no '
        'BarChart, no exception', (tester) async {
      await tester.pumpApp(
        PeriodBarChart(
          series: [
            for (var d = 26; d <= 31; d++) DayPages(DateTime(2026, 5, d), 0),
            DayPages(DateTime(2026, 6, 1), 0),
          ],
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(BarChart), findsNothing);
      expect(find.textContaining('No pages logged'), findsOneWidget);
    });

    testWidgets('TC-WID-CHART-002: empty series → friendly message, no crash',
        (tester) async {
      await tester.pumpApp(const PeriodBarChart(series: []));

      expect(tester.takeException(), isNull);
      expect(find.byType(BarChart), findsNothing);
      expect(find.textContaining('No pages logged'), findsOneWidget);
    });

    testWidgets('renders in dark theme without exception', (tester) async {
      await tester.pumpApp(
        PeriodBarChart(series: sevenDayWithZeros()),
        brightness: Brightness.dark,
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(BarChart), findsOneWidget);
    });
  });
}
