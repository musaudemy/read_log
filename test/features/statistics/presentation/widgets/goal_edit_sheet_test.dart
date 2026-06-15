// GoalEditSheet widget specs — goals-and-analytics Stage 3 §3.2
// (TC-G-SHEET-001..005). Pumps the sheet over a mock GoalCubit. Validates the
// `>= 1` form guard (an invalid value never reaches setGoal), the Save/Clear
// wiring, and a clean build under dark theme (tokens-only).
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/utils/failures.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/core/theme/theme.dart';
import 'package:read_log/features/statistics/domain/goal.dart';
import 'package:read_log/features/statistics/presentation/cubit/goal_cubit.dart';
import 'package:read_log/features/statistics/presentation/widgets/goal_edit_sheet.dart';

class MockGoalCubit extends MockCubit<GoalState> implements GoalCubit {}

void main() {
  late MockGoalCubit cubit;

  Goal goal(int target) => Goal(
        period: Goal.dailyPeriod,
        targetPages: target,
        createdAt: DateTime(2026, 6, 1),
        updatedAt: DateTime(2026, 6, 1),
      );

  setUp(() {
    cubit = MockGoalCubit();
    // set/clear now RETURN the repo Result; the sheet branches on it (not on
    // post-await state) to decide pop vs inline error.
    when(() => cubit.setGoal(any()))
        .thenAnswer((_) async => const Result.success(null));
    when(() => cubit.clearGoal())
        .thenAnswer((_) async => const Result.success(null));
  });

  /// Pumps the sheet as a pushed modal route so dismissal (a pop) is observable.
  /// A trailing `home` page hosts a button that pushes the sheet.
  Future<void> pumpSheet(
    WidgetTester tester, {
    Brightness brightness = Brightness.light,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: brightness == Brightness.dark ? AppTheme.dark : AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => BlocProvider<GoalCubit>.value(
                    value: cubit,
                    child: const GoalEditSheet(),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('TC-G-SHEET-001: enter a valid target and save → setGoal + pop',
      (tester) async {
    when(() => cubit.state).thenReturn(const GoalLoaded(null));

    await pumpSheet(tester);
    expect(find.byKey(const Key('goal_edit_sheet')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('goal_target_field')), '50');
    await tester.tap(find.byKey(const Key('goal_save_button')));
    await tester.pumpAndSettle();

    verify(() => cubit.setGoal(50)).called(1);
    // The sheet dismissed because setGoal RETURNED a success Result.
    expect(find.byKey(const Key('goal_edit_sheet')), findsNothing);
  });

  testWidgets(
      'TC-G-SHEET-006 (regression): after a first FAILED save, a second '
      'SUCCESSFUL save dismisses the sheet (the bug fix)', (tester) async {
    // The cubit stays in GoalEditError after the first failure (the async
    // watchDailyGoal stream hasn't caught up). The sheet must pop on the
    // SECOND call's success Result, not on the stale post-await state.
    when(() => cubit.state)
        .thenReturn(const GoalEditError('Something went wrong saving.'));
    var attempt = 0;
    when(() => cubit.setGoal(any())).thenAnswer((_) async {
      attempt++;
      // First attempt fails at the repo; second succeeds.
      return attempt == 1
          ? const Result.failure(
              DatabaseFailure('Something went wrong saving.'),
            )
          : const Result.success(null);
    });

    await pumpSheet(tester);

    // First attempt: fails → inline error, sheet stays open.
    await tester.enterText(find.byKey(const Key('goal_target_field')), '50');
    await tester.tap(find.byKey(const Key('goal_save_button')));
    await tester.pumpAndSettle();
    expect(find.text('Something went wrong saving.'), findsOneWidget);
    expect(find.byKey(const Key('goal_edit_sheet')), findsOneWidget);

    // Second attempt: succeeds at the repo. Even though cubit.state is STILL
    // the stale GoalEditError, the sheet pops because the RETURNED Result is a
    // success (the regression this fix addresses).
    await tester.tap(find.byKey(const Key('goal_save_button')));
    await tester.pumpAndSettle();

    verify(() => cubit.setGoal(50)).called(2);
    expect(find.byKey(const Key('goal_edit_sheet')), findsNothing);
  });

  testWidgets(
      'TC-G-SHEET-002: target < 1 is rejected inline; setGoal NOT called',
      (tester) async {
    when(() => cubit.state).thenReturn(const GoalLoaded(null));

    await pumpSheet(tester);
    await tester.enterText(find.byKey(const Key('goal_target_field')), '0');
    await tester.tap(find.byKey(const Key('goal_save_button')));
    await tester.pump();

    // The form-level guard blocks the write entirely.
    verifyNever(() => cubit.setGoal(any()));
    // An inline error message is shown; the sheet stays open.
    expect(
      find.text('Enter a whole number of pages (at least 1).'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('goal_edit_sheet')), findsOneWidget);
  });

  testWidgets('TC-G-SHEET-003: empty input is rejected, no crash, no setGoal',
      (tester) async {
    when(() => cubit.state).thenReturn(const GoalLoaded(null));

    await pumpSheet(tester);
    // Leave the field empty and tap Save.
    await tester.tap(find.byKey(const Key('goal_save_button')));
    await tester.pump();

    verifyNever(() => cubit.setGoal(any()));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('goal_edit_sheet')), findsOneWidget);
  });

  testWidgets(
      'TC-G-SHEET-004: "Clear goal" (with an existing goal) confirms then '
      'invokes clearGoal', (tester) async {
    when(() => cubit.state).thenReturn(GoalLoaded(goal(50)));

    await pumpSheet(tester);
    // The clear control only renders when a goal exists; the field is seeded.
    expect(find.text('50'), findsOneWidget);

    await tester.tap(find.byKey(const Key('goal_clear_button')));
    await tester.pumpAndSettle();
    // confirmDestructive dialog → tap the destructive action.
    await tester.tap(find.widgetWithText(FilledButton, 'Clear goal'));
    await tester.pumpAndSettle();

    verify(() => cubit.clearGoal()).called(1);
  });

  testWidgets('Clear control is absent when no goal is set', (tester) async {
    when(() => cubit.state).thenReturn(const GoalLoaded(null));

    await pumpSheet(tester);
    expect(find.byKey(const Key('goal_clear_button')), findsNothing);
  });

  testWidgets('TC-G-SHEET-005: builds under dark theme without exception',
      (tester) async {
    when(() => cubit.state).thenReturn(GoalLoaded(goal(50)));

    await pumpSheet(tester, brightness: Brightness.dark);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('goal_edit_sheet')), findsOneWidget);
  });
}
