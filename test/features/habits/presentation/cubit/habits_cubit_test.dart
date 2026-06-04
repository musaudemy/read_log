// HabitsCubit specs — test-specs §7.1 (TC-HBLOC-LIST-001..006).
//
// Mocks HabitRepository.watchActiveHabits + ReadingEntryDao.watchSumByDateInRange
// (the ONE shared per-day-totals stream). The cubit applies each habit's isMet
// in-memory — NOT one DAO stream per tile (P-1 / TC-HBLOC-LIST-006). Clock +
// noop midnight scheduler injected; lifecycle observer off in tests.
import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/database/daos/reading_entry_dao.dart';
import 'package:read_log/features/habits/domain/habit.dart';
import 'package:read_log/features/habits/presentation/cubit/habits_cubit.dart';

import '../../../../helpers/habit_fixtures.dart';
import '../../../../helpers/mocks.dart';
import '../../../../helpers/noop_scheduler.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  DateTime clock() => kAnchorToday;

  late MockHabitRepository repo;
  late MockReadingEntryDao entryDao;
  late StreamController<List<Habit>> habitsCtrl;
  late StreamController<List<DatePagesRow>> totalsCtrl;

  setUp(() {
    repo = MockHabitRepository();
    entryDao = MockReadingEntryDao();
    habitsCtrl = StreamController<List<Habit>>.broadcast();
    totalsCtrl = StreamController<List<DatePagesRow>>.broadcast();
    when(repo.watchActiveHabits).thenAnswer((_) => habitsCtrl.stream);
    when(() => entryDao.watchSumByDateInRange(any(), any()))
        .thenAnswer((_) => totalsCtrl.stream);
  });

  tearDown(() async {
    await habitsCtrl.close();
    await totalsCtrl.close();
  });

  HabitsCubit build() => HabitsCubit(
        repo,
        entryDao,
        clock: clock,
        scheduler: noopMidnightScheduler,
        observeLifecycle: false,
      );

  HabitsLoaded loaded(HabitsState s) => s as HabitsLoaded;

  group('HabitsCubit — list', () {
    blocTest<HabitsCubit, HabitsState>(
      'TC-HBLOC-LIST-001: no habits → Loaded(empty)',
      build: build,
      act: (_) {
        habitsCtrl.add(const []);
        totalsCtrl.add(const []);
      },
      verify: (c) {
        expect(c.state, isA<HabitsLoaded>());
        expect(loaded(c.state).isEmpty, isTrue);
      },
    );

    blocTest<HabitsCubit, HabitsState>(
      'TC-HBLOC-LIST-002: two habits → rows w/ recent ✓/✗ + streak',
      build: build,
      act: (_) {
        habitsCtrl.add([habitReadToday(), habitFiftyADay()]);
        // Today (06-15) total 60 → yes/no met; count(50) met.
        totalsCtrl.add([dayTotal(kAnchorToday, 60)]);
      },
      verify: (c) {
        final items = loaded(c.state).items;
        expect(items.length, 2);
        // Each row carries a recent run + a today-met flag.
        expect(items[0].recent, isNotEmpty);
        expect(items[0].todayMet, isTrue); // yes/no, 60 > 0
        expect(items[1].todayMet, isTrue); // count 50, 60 >= 50
        expect(items[1].streak, greaterThanOrEqualTo(1));
      },
    );

    blocTest<HabitsCubit, HabitsState>(
      'TC-HBLOC-LIST-003: list re-emits reactively when habits change',
      build: build,
      act: (_) async {
        habitsCtrl.add([habitReadToday()]);
        totalsCtrl.add(const []);
        await Future<void>.delayed(Duration.zero);
        habitsCtrl.add([habitReadToday(), habitFiftyADay()]);
      },
      skip: 0,
      verify: (c) {
        expect(loaded(c.state).items.length, 2);
      },
    );

    blocTest<HabitsCubit, HabitsState>(
      'TC-HBLOC-LIST-004: active stream error → Error (no crash)',
      build: build,
      act: (_) => habitsCtrl.addError(Exception('boom')),
      expect: () => [isA<HabitsError>()],
    );

    blocTest<HabitsCubit, HabitsState>(
      'TC-HBLOC-LIST-005 (live met-flip): totals crossing target updates today',
      build: build,
      act: (_) async {
        habitsCtrl.add([habitFiftyADay()]);
        totalsCtrl.add([dayTotal(kAnchorToday, 30)]); // < 50 → not met
        await Future<void>.delayed(Duration.zero);
        totalsCtrl.add([dayTotal(kAnchorToday, 55)]); // crosses 50 → met
      },
      verify: (c) {
        final item = loaded(c.state).items.single;
        expect(item.todayMet, isTrue);
        expect(item.pagesToGoToday, 0);
      },
    );
  });

  group('HabitsCubit — single subscription (P-1)', () {
    test(
        'TC-HBLOC-LIST-006: exactly ONE per-day-totals subscription for N habits',
        () async {
      // A spy stream counting concurrent listeners on the per-day totals.
      var listeners = 0;
      var maxListeners = 0;
      final controller = StreamController<List<DatePagesRow>>(
        onListen: () {
          listeners++;
          if (listeners > maxListeners) maxListeners = listeners;
        },
        onCancel: () => listeners--,
      );
      when(() => entryDao.watchSumByDateInRange(any(), any()))
          .thenAnswer((_) => controller.stream);

      final cubit = build();
      // Five habits in the list window.
      habitsCtrl.add([
        habitReadToday(id: 1),
        habitFiftyADay(id: 2),
        habitFiftyADay(id: 3),
        habitReadToday(id: 4),
        habitFiftyADay(id: 5),
      ]);
      controller.add([dayTotal(kAnchorToday, 60)]);
      await Future<void>.delayed(Duration.zero);

      expect(loaded(cubit.state).items.length, 5);
      // The crux: never more than one active listener on the totals stream,
      // regardless of how many habits the list shows (not one stream per tile).
      expect(maxListeners, 1);

      await cubit.close();
      await controller.close();
    });
  });
}
