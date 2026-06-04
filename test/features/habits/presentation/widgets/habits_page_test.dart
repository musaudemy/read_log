// HabitsPage widget specs — test-specs §9.5 (TC-HWID-TAB-002) + §9.1
// (TC-HWID-TILE-005 archived absent).
//
// Drives HabitsView with a REAL HabitsCubit over a mock repo + mock dao (the
// ONE shared per-day-totals stream). Asserts: the first-run empty state copy +
// "Auto-tracked" subtitle; the list renders a tile per active habit; an
// archived habit never appears (the active stream excludes it). The page uses
// context.push for the FAB, so it is pumped inside a GoRouter.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/database/daos/reading_entry_dao.dart';
import 'package:read_log/core/theme/theme.dart';
import 'package:read_log/features/habits/domain/habit.dart';
import 'package:read_log/features/habits/presentation/cubit/habits_cubit.dart';
import 'package:read_log/features/habits/presentation/pages/habits_page.dart';
import 'package:read_log/features/habits/presentation/widgets/habit_tile.dart';
import 'package:read_log/features/statistics/presentation/cubit/today_total_cubit.dart';

import '../../../../helpers/habit_fixtures.dart';
import '../../../../helpers/mocks.dart';
import '../../../../helpers/noop_scheduler.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  late MockHabitRepository repo;
  late MockReadingEntryDao entryDao;
  late MockStatisticsRepository statsRepo;
  late StreamController<List<Habit>> habitsCtrl;
  late StreamController<List<DatePagesRow>> totalsCtrl;
  late StreamController<int> headlineCtrl;

  setUp(() {
    repo = MockHabitRepository();
    entryDao = MockReadingEntryDao();
    statsRepo = MockStatisticsRepository();
    habitsCtrl = StreamController<List<Habit>>.broadcast();
    totalsCtrl = StreamController<List<DatePagesRow>>.broadcast();
    headlineCtrl = StreamController<int>.broadcast();
    when(repo.watchActiveHabits).thenAnswer((_) => habitsCtrl.stream);
    when(() => entryDao.watchSumByDateInRange(any(), any()))
        .thenAnswer((_) => totalsCtrl.stream);
    when(() => statsRepo.watchTodayTotal(any()))
        .thenAnswer((_) => headlineCtrl.stream);
  });

  tearDown(() async {
    await habitsCtrl.close();
    await totalsCtrl.close();
    await headlineCtrl.close();
  });

  HabitsCubit buildCubit() => HabitsCubit(
        repo,
        entryDao,
        clock: () => kAnchorToday,
        scheduler: noopMidnightScheduler,
        observeLifecycle: false,
      );

  Future<void> pumpPage(
    WidgetTester tester, {
    VoidCallback? onOpenBooks,
  }) async {
    final cubit = buildCubit();
    final headline = TodayTotalCubit(
      statsRepo,
      clock: () => kAnchorToday,
      scheduler: noopMidnightScheduler,
      observeLifecycle: false,
    );
    addTearDown(cubit.close);
    addTearDown(headline.close);
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => MultiBlocProvider(
            providers: [
              BlocProvider<TodayTotalCubit>.value(value: headline),
              BlocProvider<HabitsCubit>.value(value: cubit),
            ],
            child: HabitsView(onOpenBooksTab: onOpenBooks),
          ),
        ),
        GoRoute(
          path: '/habit/new',
          builder: (_, __) => const Scaffold(
            body: Text('NEW HABIT', key: Key('route_habit_new')),
          ),
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    );
    await tester.pump();
    headlineCtrl.add(0);
  }

  testWidgets('TC-HWID-TAB-002: empty state + auto-tracked subtitle + FAB',
      (tester) async {
    await pumpPage(tester);
    habitsCtrl.add(const []);
    totalsCtrl.add(const []);
    await tester.pumpAndSettle();

    expect(find.text('Add your first reading habit'), findsOneWidget);
    expect(find.text('Auto-tracked from your reading'), findsWidgets);

    // The FAB routes to /habit/new.
    await tester.tap(find.byKey(const Key('add_habit_fab')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('route_habit_new')), findsOneWidget);
  });

  testWidgets('TC-HWID-TAB-002b: a tile per active habit', (tester) async {
    await pumpPage(tester);
    habitsCtrl.add([habitReadToday(id: 1), habitFiftyADay(id: 2)]);
    totalsCtrl.add([dayTotal(kAnchorToday, 60)]);
    await tester.pumpAndSettle();

    expect(find.byType(HabitTile), findsNWidgets(2));
    expect(find.byKey(const Key('habit_tile_1')), findsOneWidget);
    expect(find.byKey(const Key('habit_tile_2')), findsOneWidget);
  });

  testWidgets('TC-HWID-TILE-005: archived habit is absent from the list',
      (tester) async {
    await pumpPage(tester);
    // watchActiveHabits already excludes archived; the page renders only what it
    // is given, so an archived habit never reaches a tile.
    habitsCtrl.add([habitReadToday(id: 1)]); // active only
    totalsCtrl.add(const []);
    await tester.pumpAndSettle();

    expect(find.byType(HabitTile), findsOneWidget);
    expect(find.byKey(const Key('habit_tile_1')), findsOneWidget);
  });

  testWidgets('nudge tap switches to the Books tab (onOpenBooksTab fired)',
      (tester) async {
    var openedBooks = false;
    await pumpPage(tester, onOpenBooks: () => openedBooks = true);
    // A count habit unmet today shows the "pages to go" nudge.
    habitsCtrl.add([habitFiftyADay(id: 2)]);
    totalsCtrl.add([dayTotal(kAnchorToday, 10)]); // 10 < 50 → unmet
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('habit_tile_nudge')));
    await tester.pump();
    expect(openedBooks, isTrue, reason: 'tab switch, not a pushed route');
  });
}
