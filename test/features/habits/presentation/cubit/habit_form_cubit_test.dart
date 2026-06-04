// HabitFormCubit specs — test-specs §7.2 (TC-HBLOC-FORM-001..012).
//
// Mocks the HabitRepository. Validation returns Result<T> + ValidationFailure
// (Q-3, no bespoke strings); switching type to yes/no clears the target, to
// count requires one (TC-HBLOC-FORM-007/008). Clock injected (anchor 06-15).
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/utils/failures.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/features/habits/domain/habit.dart';
import 'package:read_log/features/habits/presentation/cubit/habit_form_cubit.dart';

import '../../../../helpers/habit_fixtures.dart';
import '../../../../helpers/mocks.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  DateTime clock() => kAnchorToday;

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

  HabitFormCubit build({Habit? editing}) =>
      HabitFormCubit(repo, editing: editing, clock: clock);

  group('HabitFormCubit — add (valid)', () {
    blocTest<HabitFormCubit, HabitFormState>(
      'TC-HBLOC-FORM-001: yes/no submit → addHabit(target null) → success',
      build: build,
      act: (c) {
        c.nameChanged('Read every day');
        return c.submit();
      },
      verify: (c) {
        expect(c.state.isSuccess, isTrue);
        verify(
          () => repo.addHabit(
            name: 'Read every day',
            type: HabitType.yesno,
            targetPages: null,
            now: kAnchorToday,
          ),
        ).called(1);
      },
    );

    blocTest<HabitFormCubit, HabitFormState>(
      'TC-HBLOC-FORM-006: count submit → addHabit(target 50) → success',
      build: build,
      act: (c) async {
        c.nameChanged('Read 50 a day');
        c.typeChanged(HabitType.count);
        c.targetChanged('50');
        await c.submit();
      },
      verify: (c) {
        expect(c.state.isSuccess, isTrue);
        verify(
          () => repo.addHabit(
            name: 'Read 50 a day',
            type: HabitType.count,
            targetPages: 50,
            now: kAnchorToday,
          ),
        ).called(1);
      },
    );
  });

  group('HabitFormCubit — validation (no insert)', () {
    test('TC-HBLOC-FORM-002: empty name → ValidationFailure, no insert',
        () async {
      final cubit = build();
      final result = await cubit.submit();

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull, isA<ValidationFailure>());
      expect(cubit.state.nameError, isNotNull);
      verifyNever(
        () => repo.addHabit(
          name: any(named: 'name'),
          type: any(named: 'type'),
          targetPages: any(named: 'targetPages'),
          now: any(named: 'now'),
        ),
      );
      await cubit.close();
    });

    test('TC-HBLOC-FORM-003: count with null target → invalid, no insert',
        () async {
      final cubit = build();
      cubit.nameChanged('X');
      cubit.typeChanged(HabitType.count);
      final result = await cubit.submit();

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull, isA<ValidationFailure>());
      expect(cubit.state.targetError, isNotNull);
      verifyNever(
        () => repo.addHabit(
          name: any(named: 'name'),
          type: any(named: 'type'),
          targetPages: any(named: 'targetPages'),
          now: any(named: 'now'),
        ),
      );
      await cubit.close();
    });

    test('TC-HBLOC-FORM-004: count target 0 → invalid, no insert', () async {
      final cubit = build();
      cubit.nameChanged('X');
      cubit.typeChanged(HabitType.count);
      cubit.targetChanged('0');
      final result = await cubit.submit();

      expect(result.isFailure, isTrue);
      expect(cubit.state.targetError, isNotNull);
      verifyNever(
        () => repo.addHabit(
          name: any(named: 'name'),
          type: any(named: 'type'),
          targetPages: any(named: 'targetPages'),
          now: any(named: 'now'),
        ),
      );
      await cubit.close();
    });

    test('TC-HBLOC-FORM-005: count target -3 → invalid, no insert', () async {
      final cubit = build();
      cubit.nameChanged('X');
      cubit.typeChanged(HabitType.count);
      cubit.targetChanged('-3');
      final result = await cubit.submit();
      // digitsOnly is a UI formatter; the cubit still rejects a non-positive /
      // unparseable target defensively.
      expect(result.isFailure, isTrue);
      verifyNever(
        () => repo.addHabit(
          name: any(named: 'name'),
          type: any(named: 'type'),
          targetPages: any(named: 'targetPages'),
          now: any(named: 'now'),
        ),
      );
      await cubit.close();
    });
  });

  group('HabitFormCubit — type switch (target rule)', () {
    test('TC-HBLOC-FORM-007: switching count→yes/no clears the target',
        () async {
      final cubit = build();
      cubit.typeChanged(HabitType.count);
      cubit.targetChanged('50');
      expect(cubit.state.target, '50');

      cubit.typeChanged(HabitType.yesno);
      expect(cubit.state.type, HabitType.yesno);
      expect(cubit.state.target, isEmpty, reason: 'no stale 50');
      expect(cubit.state.showsTarget, isFalse);

      // Switching back to count needs a fresh target (no stale 50 reused).
      cubit.typeChanged(HabitType.count);
      expect(cubit.state.target, isEmpty);
      await cubit.close();
    });

    test('TC-HBLOC-FORM-008: switching yes/no→count requires a target',
        () async {
      final cubit = build();
      cubit.nameChanged('X');
      cubit.typeChanged(HabitType.count);
      expect(cubit.state.showsTarget, isTrue);

      final result = await cubit.submit();
      expect(result.isFailure, isTrue, reason: 'target now required');
      expect(cubit.state.targetError, isNotNull);
      await cubit.close();
    });
  });

  group('HabitFormCubit — edit', () {
    blocTest<HabitFormCubit, HabitFormState>(
      'TC-HBLOC-FORM-010: edit name → updateHabit(merged) → success',
      build: () => build(editing: habitFiftyADay()),
      act: (c) {
        c.nameChanged('Read 60 a day');
        c.targetChanged('60');
        return c.submit();
      },
      verify: (c) {
        expect(c.state.isSuccess, isTrue);
        final captured = verify(() => repo.updateHabit(captureAny()))
            .captured
            .single as Habit;
        expect(captured.id, 2);
        expect(captured.name, 'Read 60 a day');
        expect(captured.targetPages, 60);
        expect(captured.type, HabitType.count);
      },
    );

    test('TC-HBLOC-FORM-011: edit to empty name → invalid, no update',
        () async {
      final cubit = build(editing: habitFiftyADay());
      cubit.nameChanged('');
      final result = await cubit.submit();

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull, isA<ValidationFailure>());
      verifyNever(() => repo.updateHabit(any()));
      await cubit.close();
    });
  });

  group('HabitFormCubit — repo failure', () {
    blocTest<HabitFormCubit, HabitFormState>(
      'TC-HBLOC-FORM-012: repo.addHabit fails → failure state, no crash',
      build: () {
        when(
          () => repo.addHabit(
            name: any(named: 'name'),
            type: any(named: 'type'),
            targetPages: any(named: 'targetPages'),
            now: any(named: 'now'),
          ),
        ).thenAnswer(
          (_) async => const Result.failure(DatabaseFailure('nope')),
        );
        return build();
      },
      act: (c) {
        c.nameChanged('Read every day');
        return c.submit();
      },
      verify: (c) {
        expect(c.state.status, HabitFormStatus.failure);
        expect(c.state.failure, isA<DatabaseFailure>());
      },
    );
  });
}
