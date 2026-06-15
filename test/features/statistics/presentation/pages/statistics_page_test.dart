// StatisticsView (page body) specs — Stage 2b (TC-G-CHART-001 + headline a11y).
//
// Replaces the old chart-bearing page tests. Asserts:
//  * the legacy PeriodBarChart is GONE from the page (file deleted; not imported);
//  * the MonthCalendarView is the Day-view body; PerBookBreakdown is retained;
//  * the Day view ALWAYS renders the calendar even at zero (D-EMPTY) — never the
//    EmptyState.stats() placeholder;
//  * the headline Semantics("Today: N pages") + streak chip survive.
import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/di/locator.dart';
import 'package:read_log/core/utils/date_range.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/core/widgets/widgets.dart';
import 'package:read_log/features/statistics/domain/statistics_repository.dart';
import 'package:read_log/features/statistics/presentation/cubit/goal_cubit.dart';
import 'package:read_log/features/statistics/presentation/cubit/statistics_cubit.dart';
import 'package:read_log/features/statistics/presentation/cubit/today_total_cubit.dart';
import 'package:read_log/features/statistics/presentation/pages/statistics_page.dart';
import 'package:read_log/features/statistics/presentation/widgets/goal_edit_sheet.dart';
import 'package:read_log/features/statistics/presentation/widgets/month_calendar_view.dart';
import 'package:read_log/features/statistics/presentation/widgets/monthly_totals_view.dart';
import 'package:read_log/features/statistics/presentation/widgets/per_book_breakdown.dart';
import 'package:read_log/features/statistics/presentation/widgets/period_navigator.dart';
import 'package:read_log/features/statistics/presentation/widgets/weekly_totals_view.dart';

import '../../../../helpers/pump_app.dart';

class MockTodayTotalCubit extends MockCubit<TodayTotalState>
    implements TodayTotalCubit {}

class MockStatisticsCubit extends MockCubit<StatisticsState>
    implements StatisticsCubit {}

class MockGoalCubit extends MockCubit<GoalState> implements GoalCubit {}

void main() {
  late MockTodayTotalCubit today;
  late MockStatisticsCubit stats;

  final anchor = DateTime(2026, 6, 15);

  setUp(() {
    today = MockTodayTotalCubit();
    stats = MockStatisticsCubit();
  });

  List<DayPages> juneSeries({int on14 = 60}) => [
        for (final cell in DateRange.monthGridDays(anchor))
          if (!cell.isBlank)
            DayPages(
              cell.date!,
              cell.date! == DateTime(2026, 6, 14) ? on14 : 0,
            ),
      ];

  StatisticsLoaded loaded({
    Period period = Period.day,
    int total = 60,
    int streak = 3,
    List<DayPages>? series,
    List<BookPages> bd = const [
      BookPages(1, 'Dune', 35),
      BookPages(2, 'Sapiens', 10),
    ],
    bool canGoNext = false,
  }) =>
      StatisticsLoaded(
        period: period,
        anchor: anchor,
        series: series ?? juneSeries(),
        total: total,
        breakdown: bd,
        streak: streak,
        monthGrid: DateRange.monthGridDays(anchor),
        weekRows: [
          PeriodBucket(
            DateRange(DateTime(2026, 6, 1), DateTime(2026, 6, 7)),
            40,
          ),
        ],
        monthRows: [
          for (final r in DateRange.monthsIn(
            DateRange.forPeriod(Period.month, anchor: anchor),
          ))
            PeriodBucket(r, 0),
        ],
        canGoNext: canGoNext,
      );

  Widget subject() => MultiBlocProvider(
        providers: [
          BlocProvider<TodayTotalCubit>.value(value: today),
          BlocProvider<StatisticsCubit>.value(value: stats),
        ],
        child: const StatisticsView(),
      );

  group('StatisticsView — chart removed, calendar shown (TC-G-CHART-001)', () {
    testWidgets(
        'TC-G-CHART-001a: Day view shows the MonthCalendarView (no chart)',
        (tester) async {
      when(() => today.state).thenReturn(const TodayTotalLoaded(60));
      when(() => stats.state).thenReturn(loaded());

      await tester.pumpApp(subject(), wrapInScaffold: false);

      expect(find.byType(MonthCalendarView), findsOneWidget);
      // The Day-view body is the calendar, not the weekly/monthly views.
      expect(find.byType(WeeklyTotalsView), findsNothing);
      expect(find.byType(MonthlyTotalsView), findsNothing);
      // The navigator is present.
      expect(find.byType(PeriodNavigator), findsOneWidget);
    });

    testWidgets('TC-G-CHART-001b: per-book breakdown still present',
        (tester) async {
      when(() => today.state).thenReturn(const TodayTotalLoaded(60));
      when(() => stats.state).thenReturn(loaded());

      final handle = tester.ensureSemantics();
      await tester.pumpApp(subject(), wrapInScaffold: false);

      // The breakdown sits below the (tall) calendar in the scroll view —
      // scroll it into view before asserting it renders.
      await tester.scrollUntilVisible(
        find.byType(PerBookBreakdown),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byType(PerBookBreakdown), findsOneWidget);
      expect(find.bySemanticsLabel('Dune: 35 pages'), findsOneWidget);
      expect(find.bySemanticsLabel('Sapiens: 10 pages'), findsOneWidget);
      handle.dispose();
    });

    testWidgets(
        'TC-G-CHART-001d: Day view renders the all-zero calendar, NOT '
        'EmptyState.stats (D-EMPTY)', (tester) async {
      when(() => today.state).thenReturn(const TodayTotalLoaded(0));
      when(() => stats.state).thenReturn(
        loaded(total: 0, streak: 0, series: juneSeries(on14: 0), bd: const []),
      );

      await tester.pumpApp(subject(), wrapInScaffold: false);

      // The calendar still renders at zero...
      expect(find.byType(MonthCalendarView), findsOneWidget);
      // ...and the stats empty placeholder is NOT shown for the Day view.
      expect(find.text('Log some pages to see your stats.'), findsNothing);
    });

    testWidgets('Week view switches the body to WeeklyTotalsView',
        (tester) async {
      when(() => today.state).thenReturn(const TodayTotalLoaded(40));
      when(() => stats.state)
          .thenReturn(loaded(period: Period.week, total: 40));

      await tester.pumpApp(subject(), wrapInScaffold: false);

      expect(find.byType(WeeklyTotalsView), findsOneWidget);
      expect(find.byType(MonthCalendarView), findsNothing);
    });

    testWidgets('Month view switches the body to MonthlyTotalsView',
        (tester) async {
      when(() => today.state).thenReturn(const TodayTotalLoaded(0));
      when(() => stats.state)
          .thenReturn(loaded(period: Period.month, total: 0));

      await tester.pumpApp(subject(), wrapInScaffold: false);

      expect(find.byType(MonthlyTotalsView), findsOneWidget);
      expect(find.byType(MonthCalendarView), findsNothing);
    });
  });

  group('StatisticsView — navigator wiring', () {
    testWidgets('prev tap calls cubit.prev; next disabled when canGoNext false',
        (tester) async {
      when(() => today.state).thenReturn(const TodayTotalLoaded(60));
      when(() => stats.state).thenReturn(loaded(canGoNext: false));
      when(() => stats.prev()).thenReturn(null);

      await tester.pumpApp(subject(), wrapInScaffold: false);

      // Next disabled at the present.
      final nextButton = tester.widget<IconButton>(
        find.byKey(const Key('period_nav_next')),
      );
      expect(nextButton.onPressed, isNull);

      // Prev calls the cubit.
      await tester.tap(find.byKey(const Key('period_nav_prev')));
      await tester.pump();
      verify(() => stats.prev()).called(1);
    });
  });

  group('StatisticsView — headline a11y (unchanged)', () {
    testWidgets('Semantics(label:"Today: N pages") present on the headline',
        (tester) async {
      when(() => today.state).thenReturn(const TodayTotalLoaded(60));
      when(() => stats.state).thenReturn(loaded());

      final handle = tester.ensureSemantics();
      await tester.pumpApp(subject(), wrapInScaffold: false);

      expect(find.bySemanticsLabel('Today: 60 pages'), findsOneWidget);
      expect(find.byKey(const Key('today_total')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('streak chip shows the streak from the stats state',
        (tester) async {
      when(() => today.state).thenReturn(const TodayTotalLoaded(60));
      when(() => stats.state).thenReturn(loaded(streak: 3));

      await tester.pumpApp(subject(), wrapInScaffold: false);
      expect(find.byType(StreakChip), findsOneWidget);
      expect(find.textContaining('3 days'), findsOneWidget);
    });

    testWidgets('headline renders today total even when stats are loading',
        (tester) async {
      when(() => today.state).thenReturn(const TodayTotalLoaded(45));
      when(() => stats.state).thenReturn(const StatisticsLoading());

      await tester.pumpApp(subject(), wrapInScaffold: false);
      expect(tester.takeException(), isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });
  });

  group('StatisticsView — goal setup entry point (AC-G2)', () {
    testWidgets('an app-bar goal action opens the GoalEditSheet',
        (tester) async {
      // The entry point opens the sheet over a GoalCubit from DI; register a
      // mock so the sheet builds.
      final goal = MockGoalCubit();
      when(() => goal.state).thenReturn(const GoalLoaded(null));
      when(() => goal.setGoal(any()))
          .thenAnswer((_) async => const Result.success(null));
      when(() => goal.clearGoal())
          .thenAnswer((_) async => const Result.success(null));
      getIt.registerFactory<GoalCubit>(() => goal);
      addTearDown(() => getIt.reset());

      when(() => today.state).thenReturn(const TodayTotalLoaded(60));
      when(() => stats.state).thenReturn(loaded());

      await tester.pumpApp(subject(), wrapInScaffold: false);

      // The discoverable entry point is present.
      expect(find.byKey(const Key('open_goal_sheet')), findsOneWidget);

      await tester.tap(find.byKey(const Key('open_goal_sheet')));
      await tester.pumpAndSettle();

      expect(find.byType(GoalEditSheet), findsOneWidget);
      expect(find.byKey(const Key('goal_edit_sheet')), findsOneWidget);
    });
  });

  group('TC-G-CHART-001c: no PeriodBarChart reference in the stats page', () {
    test('the statistics page source no longer references PeriodBarChart', () {
      final pagesDir = Directory(
        'lib/features/statistics/presentation/pages',
      );
      final hits = <String>[];
      for (final file in pagesDir.listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart')) continue;
        if (file.readAsStringSync().contains('PeriodBarChart')) {
          hits.add(file.path);
        }
      }
      expect(hits, isEmpty, reason: 'PeriodBarChart still referenced in $hits');
    });

    test('the period_bar_chart.dart widget file is deleted', () {
      expect(
        File('lib/features/statistics/presentation/widgets/period_bar_chart.dart')
            .existsSync(),
        isFalse,
      );
    });
  });
}
