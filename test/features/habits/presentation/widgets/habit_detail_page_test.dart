// HabitDetailPage widget specs — test-specs §9.2 (TC-HWID-GRID-004 expand
// control, TC-HWID-GRID-005 best-streak StatTile + current StreakChip
// hideWhenZero:false) + archive / un-archive actions.
//
// Drives HabitDetailView with a REAL HabitDetailCubit over a mock repo, inside a
// GoRouter (edit uses context.push). Asserts: the 3w/6w/12w control fires the
// cubit's range change (grid grows); best streak via StatTile + current via
// StreakChip showing "0 days" intentionally; the archive action calls the repo.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/theme/theme.dart';
import 'package:read_log/core/utils/date_range.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/core/widgets/widgets.dart';
import 'package:read_log/features/habits/domain/habit.dart';
import 'package:read_log/features/habits/domain/habit_day.dart';
import 'package:read_log/features/habits/presentation/cubit/habit_detail_cubit.dart';
import 'package:read_log/features/habits/presentation/pages/habit_detail_page.dart';
import 'package:read_log/features/habits/presentation/widgets/habit_history_grid.dart';

import '../../../../helpers/habit_fixtures.dart';
import '../../../../helpers/mocks.dart';
import '../../../../helpers/noop_scheduler.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  late MockHabitRepository repo;
  late StreamController<Habit?> habitCtrl;
  late StreamController<int> streakCtrl;

  setUp(() {
    repo = MockHabitRepository();
    habitCtrl = StreamController<Habit?>.broadcast();
    streakCtrl = StreamController<int>.broadcast();
    when(() => repo.watchHabit(any())).thenAnswer((_) => habitCtrl.stream);
    when(
      () => repo.watchCurrentStreak(
        any(),
        categoryId: any(named: 'categoryId'),
      ),
    ).thenAnswer((_) => streakCtrl.stream);
    when(() => repo.bestStreak(any(), categoryId: any(named: 'categoryId')))
        .thenAnswer((_) async => 7);
    when(
      () => repo.watchHistory(
        any(),
        any(),
        categoryId: any(named: 'categoryId'),
      ),
    ).thenAnswer((inv) {
      final range = inv.positionalArguments[1] as DateRange;
      final days = DateRange.daysIn(range).length;
      return Stream<List<HabitDay>>.value(gridEndingToday(days));
    });
    when(() => repo.archiveHabit(any(), at: any(named: 'at')))
        .thenAnswer((_) async => const Result.success(null));
    when(() => repo.unarchiveHabit(any()))
        .thenAnswer((_) async => const Result.success(null));
  });

  tearDown(() async {
    await habitCtrl.close();
    await streakCtrl.close();
  });

  Future<HabitDetailCubit> pumpDetail(
    WidgetTester tester, {
    Habit? habit,
  }) async {
    final seed = habit ?? habitFiftyADay();
    final cubit = HabitDetailCubit(
      repo,
      seed,
      clock: () => kAnchorToday,
      scheduler: noopMidnightScheduler,
      observeLifecycle: false,
    );
    addTearDown(cubit.close);
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => BlocProvider<HabitDetailCubit>.value(
            value: cubit,
            child: const HabitDetailView(),
          ),
        ),
        GoRoute(
          path: '/habit/:id/edit',
          builder: (_, __) => const Scaffold(
            body: Text('EDIT', key: Key('route_habit_edit')),
          ),
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    );
    return cubit;
  }

  testWidgets('TC-HWID-GRID-005: current StreakChip(0) + best-streak StatTile',
      (tester) async {
    await pumpDetail(tester);
    habitCtrl.add(habitFiftyADay());
    streakCtrl.add(0); // a fresh habit
    await tester.pumpAndSettle();

    // Current streak shown even at 0 ("0 days" intentionally — hideWhenZero:false).
    expect(find.byKey(const Key('habit_current_streak')), findsOneWidget);
    expect(find.text('0 days'), findsOneWidget);
    // Best streak via StatTile (detail only).
    expect(find.byKey(const Key('habit_best_streak')), findsOneWidget);
    expect(find.byType(StatTile), findsWidgets);
    expect(find.text('7'), findsOneWidget);
    expect(find.text('best streak'), findsOneWidget);
  });

  testWidgets('TC-HWID-GRID-004: the 3w/6w/12w control expands the grid',
      (tester) async {
    final cubit = await pumpDetail(tester);
    habitCtrl.add(habitFiftyADay());
    streakCtrl.add(3);
    await tester.pumpAndSettle();

    // Default 3 weeks = 21 cells.
    expect(find.byType(HabitHistoryGrid), findsOneWidget);
    expect(cubit.range, HabitRange.threeWeeks);

    // Tap 6w → the cubit expands and the grid re-queries 42 days.
    await tester.tap(find.text('6w'));
    await tester.pumpAndSettle();
    expect(cubit.range, HabitRange.sixWeeks);
  });

  testWidgets('TC-HWID-DETAIL: edit action pushes the edit route',
      (tester) async {
    await pumpDetail(tester);
    habitCtrl.add(habitFiftyADay());
    streakCtrl.add(0);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('habit_edit_action')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('route_habit_edit')), findsOneWidget);
  });

  testWidgets('TC-HWID-DETAIL: archive action calls the repo', (tester) async {
    await pumpDetail(tester);
    habitCtrl.add(habitFiftyADay());
    streakCtrl.add(0);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('habit_archive_action')));
    await tester.pump();
    verify(() => repo.archiveHabit(2, at: any(named: 'at'))).called(1);
  });

  testWidgets('TC-HWID-DETAIL: archived habit shows un-archive + chip',
      (tester) async {
    final archived = habitFiftyADay(archivedAt: daysBeforeAnchor(3));
    await pumpDetail(tester, habit: archived);
    habitCtrl.add(archived);
    streakCtrl.add(0);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('habit_archived_chip')), findsOneWidget);
    // The action becomes "un-archive".
    expect(find.byKey(const Key('habit_unarchive_action')), findsOneWidget);
    await tester.tap(find.byKey(const Key('habit_unarchive_action')));
    await tester.pump();
    verify(() => repo.unarchiveHabit(2)).called(1);
  });
}
