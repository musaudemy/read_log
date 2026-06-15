// GoalCubit specs — goals-and-analytics Stage 3 §3.1 (TC-G-GOALCUBIT-001..004).
//
// The goal-setup sheet's cubit. Mocks the StatisticsRepository goal methods;
// watchDailyGoal is a test-owned StreamController so the watch transitions are
// deterministic. set/clear delegate to the repo (which returns a Result); the
// `< 1` validation is surfaced as a GoalEditError without a GoalLoaded(<1).
import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/utils/failures.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/features/statistics/domain/goal.dart';
import 'package:read_log/features/statistics/presentation/cubit/goal_cubit.dart';

import '../../../../helpers/mocks.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  late MockStatisticsRepository repo;
  late StreamController<Goal?> goalCtrl;

  Goal goal(int target) => Goal(
        period: Goal.dailyPeriod,
        targetPages: target,
        createdAt: DateTime(2026, 6, 1),
        updatedAt: DateTime(2026, 6, 1),
      );

  setUp(() {
    repo = MockStatisticsRepository();
    goalCtrl = StreamController<Goal?>.broadcast();
    when(() => repo.watchDailyGoal()).thenAnswer((_) => goalCtrl.stream);
    when(() => repo.setDailyGoal(any()))
        .thenAnswer((_) async => const Result.success(null));
    when(() => repo.clearDailyGoal())
        .thenAnswer((_) async => const Result.success(null));
  });

  tearDown(() async {
    await goalCtrl.close();
  });

  blocTest<GoalCubit, GoalState>(
    'TC-G-GOALCUBIT-001: watches the goal; null → goal(50)',
    build: () => GoalCubit(repo),
    act: (_) async {
      goalCtrl.add(null);
      await Future<void>.delayed(Duration.zero);
      goalCtrl.add(goal(50));
    },
    expect: () => [
      const GoalLoaded(null),
      GoalLoaded(goal(50)),
    ],
  );

  blocTest<GoalCubit, GoalState>(
    'TC-G-GOALCUBIT-002: setGoal(50) calls the repo; the stream re-emit drives '
    'GoalLoaded(50)',
    build: () => GoalCubit(repo),
    act: (cubit) async {
      goalCtrl.add(null);
      await Future<void>.delayed(Duration.zero);
      // The method now RETURNS the repo Result so the sheet can branch on it.
      final result = await cubit.setGoal(50);
      expect(result.isSuccess, isTrue);
      // The reactive store re-emits the persisted goal (as Drift watch would).
      goalCtrl.add(goal(50));
    },
    expect: () => [
      const GoalLoaded(null),
      GoalLoaded(goal(50)),
    ],
    verify: (_) {
      verify(() => repo.setDailyGoal(50)).called(1);
    },
  );

  blocTest<GoalCubit, GoalState>(
    'TC-G-GOALCUBIT-003: setGoal(0) surfaces a validation failure, no '
    'GoalLoaded(0)',
    setUp: () {
      when(() => repo.setDailyGoal(0)).thenAnswer(
        (_) async => const Result.failure(
          ValidationFailure(
            'Daily goal must be at least 1 page.',
            field: 'targetPages',
          ),
        ),
      );
    },
    build: () => GoalCubit(repo),
    act: (cubit) async {
      goalCtrl.add(null);
      await Future<void>.delayed(Duration.zero);
      final result = await cubit.setGoal(0);
      // The failure flows back through the RETURNED Result (and is also emitted).
      expect(result.isFailure, isTrue);
      expect(
        result.failureOrNull!.message,
        'Daily goal must be at least 1 page.',
      );
    },
    expect: () => [
      const GoalLoaded(null),
      const GoalEditError('Daily goal must be at least 1 page.'),
    ],
    verify: (_) {
      // No GoalLoaded with target 0 was emitted (asserted by the expect list).
      verify(() => repo.setDailyGoal(0)).called(1);
    },
  );

  blocTest<GoalCubit, GoalState>(
    'TC-G-GOALCUBIT-004: clearGoal() clears and re-emits no-goal',
    build: () => GoalCubit(repo),
    act: (cubit) async {
      goalCtrl.add(goal(50));
      await Future<void>.delayed(Duration.zero);
      final result = await cubit.clearGoal();
      expect(result.isSuccess, isTrue);
      goalCtrl.add(null);
    },
    expect: () => [
      GoalLoaded(goal(50)),
      const GoalLoaded(null),
    ],
    verify: (_) {
      verify(() => repo.clearDailyGoal()).called(1);
    },
  );

  blocTest<GoalCubit, GoalState>(
    'a repo failure on set surfaces a GoalEditError (defence in depth)',
    setUp: () {
      when(() => repo.setDailyGoal(50)).thenAnswer(
        (_) async => const Result.failure(
          DatabaseFailure('Something went wrong saving your data.'),
        ),
      );
    },
    build: () => GoalCubit(repo),
    act: (cubit) async {
      goalCtrl.add(null);
      await Future<void>.delayed(Duration.zero);
      await cubit.setGoal(50);
    },
    expect: () => [
      const GoalLoaded(null),
      const GoalEditError('Something went wrong saving your data.'),
    ],
  );
}
