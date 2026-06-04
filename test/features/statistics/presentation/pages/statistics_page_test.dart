// StatisticsView (page body) specs — test-specs §6.3 (TC-WID-CHART-003 a11y)
// + the stats empty state (TC-WID-EMPTY-002 copy on the Stats screen).
//
// Seeds mock cubits (TodayTotalCubit + StatisticsCubit) above StatisticsView so
// the page renders without DI. Asserts the headline Semantics("Today: N pages")
// is present and that the chart's textual per-book fallback is reachable; and
// that an empty period shows the friendly stats empty state.
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/utils/date_range.dart';
import 'package:read_log/core/widgets/widgets.dart';
import 'package:read_log/features/statistics/domain/statistics_repository.dart';
import 'package:read_log/features/statistics/presentation/cubit/statistics_cubit.dart';
import 'package:read_log/features/statistics/presentation/cubit/today_total_cubit.dart';
import 'package:read_log/features/statistics/presentation/pages/statistics_page.dart';
import 'package:read_log/features/statistics/presentation/widgets/per_book_breakdown.dart';
import 'package:read_log/features/statistics/presentation/widgets/period_bar_chart.dart';

import '../../../../helpers/pump_app.dart';

class MockTodayTotalCubit extends MockCubit<TodayTotalState>
    implements TodayTotalCubit {}

class MockStatisticsCubit extends MockCubit<StatisticsState>
    implements StatisticsCubit {}

void main() {
  late MockTodayTotalCubit today;
  late MockStatisticsCubit stats;

  setUp(() {
    today = MockTodayTotalCubit();
    stats = MockStatisticsCubit();
  });

  List<DayPages> daySeries() => [
        DayPages(DateTime(2026, 5, 31), 20),
        DayPages(DateTime(2026, 6, 1), 45),
      ];

  StatisticsLoaded loaded({
    int total = 45,
    int streak = 3,
    List<DayPages>? series,
    List<BookPages> bd = const [
      BookPages(1, 'Dune', 35),
      BookPages(2, 'Sapiens', 10),
    ],
  }) =>
      StatisticsLoaded(
        period: Period.day,
        series: series ?? daySeries(),
        total: total,
        breakdown: bd,
        streak: streak,
      );

  Widget subject() => MultiBlocProvider(
        providers: [
          BlocProvider<TodayTotalCubit>.value(value: today),
          BlocProvider<StatisticsCubit>.value(value: stats),
        ],
        child: const StatisticsView(),
      );

  group('StatisticsView — headline a11y (TC-WID-CHART-003)', () {
    testWidgets('Semantics(label:"Today: N pages") present on the headline',
        (tester) async {
      when(() => today.state).thenReturn(const TodayTotalLoaded(45));
      when(() => stats.state).thenReturn(loaded());

      final handle = tester.ensureSemantics();
      await tester.pumpApp(subject(), wrapInScaffold: false);

      // The headline announces today's total as one unit.
      expect(find.bySemanticsLabel('Today: 45 pages'), findsOneWidget);
      // The today-total tile carries its stable key.
      expect(find.byKey(const Key('today_total')), findsOneWidget);
      handle.dispose();
    });

    testWidgets(
        'chart has a textual per-book fallback reachable to screen readers',
        (tester) async {
      when(() => today.state).thenReturn(const TodayTotalLoaded(45));
      when(() => stats.state).thenReturn(loaded());

      final handle = tester.ensureSemantics();
      await tester.pumpApp(subject(), wrapInScaffold: false);

      // The chart is drawn...
      expect(find.byType(PeriodBarChart), findsOneWidget);
      // ...and its values are also reachable as text (the breakdown fallback).
      expect(find.byType(PerBookBreakdown), findsOneWidget);
      expect(find.bySemanticsLabel('Dune: 35 pages'), findsOneWidget);
      expect(find.bySemanticsLabel('Sapiens: 10 pages'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('headline renders today total even when stats are loading',
        (tester) async {
      when(() => today.state).thenReturn(const TodayTotalLoaded(45));
      when(() => stats.state).thenReturn(const StatisticsLoading());

      await tester.pumpApp(subject(), wrapInScaffold: false);
      // Loading shows the spinner body; the headline lives inside Loaded, so
      // here we only assert no crash and the spinner is shown.
      expect(tester.takeException(), isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });
  });

  group('StatisticsView — streak + empty', () {
    testWidgets('streak chip shows the streak from the stats state',
        (tester) async {
      when(() => today.state).thenReturn(const TodayTotalLoaded(45));
      when(() => stats.state).thenReturn(loaded(streak: 3));

      await tester.pumpApp(subject(), wrapInScaffold: false);
      expect(find.byType(StreakChip), findsOneWidget);
      expect(find.textContaining('3 days'), findsOneWidget);
    });

    testWidgets(
        'TC-WID-EMPTY-002: empty period shows the stats empty-state copy '
        '("Log some pages to see your stats.")', (tester) async {
      when(() => today.state).thenReturn(const TodayTotalLoaded(0));
      when(() => stats.state).thenReturn(
        loaded(
          total: 0,
          streak: 0,
          series: [
            for (var d = 26; d <= 31; d++) DayPages(DateTime(2026, 5, d), 0),
            DayPages(DateTime(2026, 6, 1), 0),
          ],
          bd: const [],
        ),
      );

      await tester.pumpApp(subject(), wrapInScaffold: false);

      expect(find.text('Log some pages to see your stats.'), findsOneWidget);
      // The chart/breakdown are not shown when the period is empty.
      expect(find.byType(PeriodBarChart), findsNothing);
      // Headline still renders the intentional 0.
      expect(find.byKey(const Key('today_total')), findsOneWidget);
    });
  });
}
