// HabitDetailCubit specs — test-specs §7.3 (TC-HBLOC-DETAIL-001..005).
//
// Mocks HabitRepository (watchHabit / watchHistory / watchCurrentStreak /
// bestStreak). Default range 3 weeks (21 days); expand 3w→6w→12w re-queries
// watchHistory for 42/84 days (12w cap). Clock + noop scheduler; observer off.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/utils/date_range.dart';
import 'package:read_log/features/habits/domain/habit.dart';
import 'package:read_log/features/habits/domain/habit_day.dart';
import 'package:read_log/features/habits/presentation/cubit/habit_detail_cubit.dart';

import '../../../../helpers/habit_fixtures.dart';
import '../../../../helpers/mocks.dart';
import '../../../../helpers/noop_scheduler.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  DateTime clock() => kAnchorToday;

  late MockHabitRepository repo;
  late StreamController<Habit?> habitCtrl;
  late StreamController<int> streakCtrl;
  // Records the day-count of every watchHistory range the cubit requests.
  late List<int> requestedDays;

  setUp(() {
    repo = MockHabitRepository();
    habitCtrl = StreamController<Habit?>.broadcast();
    streakCtrl = StreamController<int>.broadcast();
    requestedDays = [];

    when(() => repo.watchHabit(any())).thenAnswer((_) => habitCtrl.stream);
    when(
      () => repo.watchCurrentStreak(
        any(),
        categoryId: any(named: 'categoryId'),
      ),
    ).thenAnswer((_) => streakCtrl.stream);
    when(
      () => repo.bestStreak(any(), categoryId: any(named: 'categoryId')),
    ).thenAnswer((_) async => 5);
    when(
      () => repo.watchHistory(
        any(),
        any(),
        categoryId: any(named: 'categoryId'),
      ),
    ).thenAnswer((inv) {
      final range = inv.positionalArguments[1] as DateRange;
      requestedDays.add(DateRange.daysIn(range).length);
      return Stream<List<HabitDay>>.value(
        gridEndingToday(DateRange.daysIn(range).length),
      );
    });
  });

  tearDown(() async {
    await habitCtrl.close();
    await streakCtrl.close();
  });

  HabitDetailCubit build({Habit? habit}) => HabitDetailCubit(
        repo,
        habit ?? habitFiftyADay(),
        clock: clock,
        scheduler: noopMidnightScheduler,
        observeLifecycle: false,
      );

  HabitDetailLoaded loaded(HabitDetailState s) => s as HabitDetailLoaded;

  test('TC-HBLOC-DETAIL-001: default range 3 weeks (21 days) + streaks',
      () async {
    final cubit = build();
    habitCtrl.add(habitFiftyADay());
    streakCtrl.add(3);
    await Future<void>.delayed(Duration.zero);

    final state = loaded(cubit.state);
    expect(state.range, HabitRange.threeWeeks);
    expect(state.grid.length, 21);
    expect(state.currentStreak, 3);
    expect(state.bestStreak, 5);
    expect(requestedDays.first, 21);
    await cubit.close();
  });

  test('TC-HBLOC-DETAIL-002: expand 3w→6w re-queries 42 days', () async {
    final cubit = build();
    habitCtrl.add(habitFiftyADay());
    streakCtrl.add(3);
    await Future<void>.delayed(Duration.zero);

    cubit.expandRange();
    await Future<void>.delayed(Duration.zero);

    expect(loaded(cubit.state).range, HabitRange.sixWeeks);
    expect(loaded(cubit.state).grid.length, 42);
    expect(requestedDays, contains(42));
    await cubit.close();
  });

  test('TC-HBLOC-DETAIL-003: expand 6w→12w (84 days), capped at 12w', () async {
    final cubit = build();
    habitCtrl.add(habitFiftyADay());
    streakCtrl.add(3);
    await Future<void>.delayed(Duration.zero);

    cubit.setRange(HabitRange.sixWeeks);
    await Future<void>.delayed(Duration.zero);
    cubit.expandRange(); // → 12w
    await Future<void>.delayed(Duration.zero);
    cubit.expandRange(); // capped — no further widening
    await Future<void>.delayed(Duration.zero);

    expect(loaded(cubit.state).range, HabitRange.twelveWeeks);
    expect(loaded(cubit.state).grid.length, 84);
    expect(requestedDays, contains(84));
    expect(requestedDays.where((d) => d > 84), isEmpty, reason: '12w cap');
    await cubit.close();
  });

  test('TC-HBLOC-DETAIL-004 (live): a re-emitted grid + streak update live',
      () async {
    // Use a controllable history stream for this one so we can push twice.
    final historyCtrl = StreamController<List<HabitDay>>.broadcast();
    when(() => repo.watchHistory(any(), any()))
        .thenAnswer((_) => historyCtrl.stream);

    final cubit = build();
    habitCtrl.add(habitFiftyADay());
    streakCtrl.add(0);
    historyCtrl.add(gridEndingToday(21)); // today not met
    await Future<void>.delayed(Duration.zero);
    expect(loaded(cubit.state).currentStreak, 0);

    // A page logged today crosses target: streak + today flip live.
    streakCtrl.add(1);
    historyCtrl.add(gridEndingToday(21, metDaysAgo: {0}));
    await Future<void>.delayed(Duration.zero);

    expect(loaded(cubit.state).currentStreak, 1);
    expect(loaded(cubit.state).grid.last.met, isTrue);

    await cubit.close();
    await historyCtrl.close();
  });

  test('TC-HBLOC-DETAIL-005: deleted habit → Gone', () async {
    final cubit = build();
    habitCtrl.add(habitFiftyADay());
    streakCtrl.add(0);
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state, isA<HabitDetailLoaded>());

    habitCtrl.add(null); // deleted while open
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state, isA<HabitDetailGone>());
    await cubit.close();
  });

  test('TC-HBLOC-DETAIL-005b: archived habit re-subscribes (bounded history)',
      () async {
    final archived = habitFiftyADay(archivedAt: daysBeforeAnchor(5));
    final cubit = build(habit: archived);
    habitCtrl.add(archived);
    streakCtrl.add(0);
    await Future<void>.delayed(Duration.zero);

    expect(cubit.isArchived, isTrue);
    // The repo bounds the grid at archivedAt; the cubit exposes the archived
    // state so the page can show an un-archive action.
    expect(loaded(cubit.state).habit.isArchived, isTrue);
    await cubit.close();
  });
}
