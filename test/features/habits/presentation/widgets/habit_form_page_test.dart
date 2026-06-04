// HabitFormPage widget specs — test-specs §9.3 (TC-HWID-FORM-001..003).
//
// Drives HabitFormView with a REAL HabitFormCubit over a mock repo (the page's
// only job is wiring + the target-change confirm). Asserts: empty-name inline
// error blocks submit; the Yes/No·Count segmented control reveals/hides the
// target field; editing a count target pops a confirmDestructive dialog.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/theme/theme.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/features/habits/domain/habit.dart';
import 'package:read_log/features/habits/presentation/cubit/habit_form_cubit.dart';
import 'package:read_log/features/habits/presentation/pages/habit_form_page.dart';

import '../../../../helpers/habit_fixtures.dart';
import '../../../../helpers/mocks.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  late MockHabitRepository repo;

  setUp(() {
    repo = MockHabitRepository();
    when(
      () => repo.addHabit(
        name: any(named: 'name'),
        type: any(named: 'type'),
        targetPages: any(named: 'targetPages'),
        now: any(named: 'now'),
      ),
    ).thenAnswer((_) async => const Result.success(1));
    when(() => repo.updateHabit(any()))
        .thenAnswer((_) async => const Result.success(null));
  });

  // Pumps HabitFormView inside a real GoRouter (the page uses context.pop /
  // canPop on success) with the cubit provided above it.
  Future<HabitFormCubit> pumpForm(
    WidgetTester tester, {
    Habit? editing,
  }) async {
    final cubit =
        HabitFormCubit(repo, editing: editing, clock: () => kAnchorToday);
    final router = GoRouter(
      initialLocation: '/form',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => const Scaffold(body: Text('HOME')),
        ),
        GoRoute(
          path: '/form',
          builder: (_, __) => BlocProvider<HabitFormCubit>.value(
            value: cubit,
            child: const HabitFormView(),
          ),
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    );
    await tester.pumpAndSettle();
    return cubit;
  }

  testWidgets('TC-HWID-FORM-001: empty name → inline error, submit blocked',
      (tester) async {
    await pumpForm(tester);

    await tester.tap(find.byKey(const Key('habit_form_save')));
    await tester.pumpAndSettle();

    expect(find.text('Name is required'), findsOneWidget);
    verifyNever(
      () => repo.addHabit(
        name: any(named: 'name'),
        type: any(named: 'type'),
        targetPages: any(named: 'targetPages'),
        now: any(named: 'now'),
      ),
    );
  });

  testWidgets(
      'TC-HWID-FORM-002: Count reveals target; Yes/No hides + clears it',
      (tester) async {
    await pumpForm(tester);

    // Yes/No selected initially → no target field.
    expect(find.byKey(const Key('habit_target_field')), findsNothing);

    // Select Count → target field appears.
    await tester.tap(find.text('Count'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('habit_target_field')), findsOneWidget);

    // A blank target blocks submit with a field error.
    await tester.enterText(find.byKey(const Key('habit_name_field')), 'Goal');
    await tester.tap(find.byKey(const Key('habit_form_save')));
    await tester.pumpAndSettle();
    expect(find.text('Enter a daily page target of at least 1'), findsWidgets);

    // Switch back to Yes/No → the target field is hidden again (cleared).
    await tester.tap(find.text('Yes/No'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('habit_target_field')), findsNothing);
  });

  testWidgets('TC-HWID-FORM-002b: valid count submit calls addHabit(target)',
      (tester) async {
    await pumpForm(tester);
    await tester.enterText(
      find.byKey(const Key('habit_name_field')),
      'Read 50 a day',
    );
    await tester.tap(find.text('Count'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('habit_target_field')), '50');
    await tester.tap(find.byKey(const Key('habit_form_save')));
    await tester.pumpAndSettle();

    verify(
      () => repo.addHabit(
        name: 'Read 50 a day',
        type: HabitType.count,
        targetPages: 50,
        now: any(named: 'now'),
      ),
    ).called(1);
  });

  testWidgets(
      'TC-HWID-FORM-003: editing a count target pops a confirmDestructive',
      (tester) async {
    await pumpForm(tester, editing: habitFiftyADay());

    // The "history reflects your current goal" note shows on edit.
    expect(find.text('History reflects your current goal'), findsOneWidget);

    // Change the target and save → a confirm dialog appears (re-evaluates all).
    await tester.enterText(find.byKey(const Key('habit_target_field')), '80');
    await tester.tap(find.byKey(const Key('habit_form_save')));
    await tester.pumpAndSettle();

    expect(find.text('Change daily target?'), findsOneWidget);
    expect(
      find.textContaining('re-evaluates your whole history'),
      findsOneWidget,
    );
    // Not yet persisted — waiting on confirmation.
    verifyNever(() => repo.updateHabit(any()));

    // Confirm → the update proceeds.
    await tester.tap(find.text('Change target'));
    await tester.pumpAndSettle();
    verify(() => repo.updateHabit(any())).called(1);
  });

  testWidgets('TC-HWID-FORM-003b: cancelling the target-change confirm aborts',
      (tester) async {
    await pumpForm(tester, editing: habitFiftyADay());
    await tester.enterText(find.byKey(const Key('habit_target_field')), '80');
    await tester.tap(find.byKey(const Key('habit_form_save')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    verifyNever(() => repo.updateHabit(any()));
  });
}
