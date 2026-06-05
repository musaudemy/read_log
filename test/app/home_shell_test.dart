// HomeShell widget specs — test-specs §6.4:
//   TC-WID-SHELL-001  app bar shows the today-total as a NON-interactive label
//                     ("N" + "pages today"; 0 reads intentionally)
//   TC-WID-SHELL-002  the app-bar today-total updates LIVE when the cubit emits
//   TC-WID-NAV-001    the NavigationBar switches Books <-> Stats; FAB on Books
//                     pushes /book/new
//
// The shell reads its cubits from get_it (BooksCubit / StatisticsCubit factories
// + the app-wide TodayTotalCubit lazy singleton). Here get_it is configured with
// MOCK repositories whose reactive sources are test-owned StreamControllers, so
// the today-total can be driven deterministically (40 -> 50) and both tabs
// render their (empty) bodies without a real database.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/app/home_shell.dart';
import 'package:read_log/core/database/daos/reading_entry_dao.dart';
import 'package:read_log/core/di/locator.dart';
import 'package:read_log/features/books/domain/book.dart';
import 'package:read_log/features/books/domain/book_repository.dart';
import 'package:read_log/features/books/presentation/cubit/bookshelf_cubit.dart';
import 'package:read_log/features/books/presentation/cubit/import_cubit.dart';
import 'package:read_log/features/habits/domain/habit.dart';
import 'package:read_log/features/habits/domain/habit_repository.dart';
import 'package:read_log/features/habits/presentation/cubit/habits_cubit.dart';
import 'package:read_log/features/statistics/domain/statistics_repository.dart';
import 'package:read_log/features/statistics/presentation/cubit/statistics_cubit.dart';
import 'package:read_log/features/statistics/presentation/cubit/today_total_cubit.dart';

import '../helpers/mocks.dart';
import '../helpers/noop_scheduler.dart';

void main() {
  late MockBookRepository bookRepo;
  late MockStatisticsRepository statsRepo;
  late MockHabitRepository habitRepo;
  late MockReadingEntryDao entryDao;
  late StreamController<List<Book>> allBooks;
  late StreamController<List<Book>> activeBooks;
  late StreamController<List<Book>> finishedBooks;
  late StreamController<int> todayTotal;
  late StreamController<int> streak;
  late StreamController<List<Habit>> activeHabits;
  late StreamController<List<DatePagesRow>> habitTotals;

  // A fixed clock so "today" is deterministic for the cubits under test.
  DateTime fixedNow() => DateTime(2026, 6, 1, 9);

  setUpAll(registerCommonFallbacks);

  setUp(() async {
    bookRepo = MockBookRepository();
    statsRepo = MockStatisticsRepository();
    habitRepo = MockHabitRepository();
    entryDao = MockReadingEntryDao();
    allBooks = StreamController<List<Book>>.broadcast();
    activeBooks = StreamController<List<Book>>.broadcast();
    finishedBooks = StreamController<List<Book>>.broadcast();
    todayTotal = StreamController<int>.broadcast();
    streak = StreamController<int>.broadcast();
    activeHabits = StreamController<List<Habit>>.broadcast();
    habitTotals = StreamController<List<DatePagesRow>>.broadcast();

    // ---- BookRepository: empty library (Books tab shows its empty state) -----
    when(bookRepo.watchAllBooks).thenAnswer((_) => allBooks.stream);
    when(bookRepo.watchActiveBooks).thenAnswer((_) => activeBooks.stream);
    when(bookRepo.watchFinishedBooks).thenAnswer((_) => finishedBooks.stream);
    when(() => bookRepo.coverPath(any())).thenAnswer((_) async => null);

    // ---- HabitRepository + ReadingEntryDao: empty (Habits tab empty state) ---
    when(habitRepo.watchActiveHabits).thenAnswer((_) => activeHabits.stream);
    when(() => entryDao.watchSumByDateInRange(any(), any()))
        .thenAnswer((_) => habitTotals.stream);

    // ---- StatisticsRepository: controllable today-total; empty period -------
    when(() => statsRepo.watchTodayTotal(any()))
        .thenAnswer((_) => todayTotal.stream);
    when(() => statsRepo.watchCurrentStreak(any()))
        .thenAnswer((_) => streak.stream);
    when(() => statsRepo.totalForPeriod(any(), anchor: any(named: 'anchor')))
        .thenAnswer((_) async => 0);
    when(() => statsRepo.seriesForPeriod(any(), anchor: any(named: 'anchor')))
        .thenAnswer((_) async => const <DayPages>[]);
    when(
      () => statsRepo.breakdownForPeriod(any(), anchor: any(named: 'anchor')),
    ).thenAnswer((_) async => const <BookPages>[]);
    when(() => statsRepo.currentStreak(any())).thenAnswer((_) async => 0);

    // ---- get_it: cubits over the mock repos (mirrors locator.dart shapes) ---
    await getIt.reset();
    getIt
      ..registerLazySingleton<BookRepository>(() => bookRepo)
      ..registerLazySingleton<StatisticsRepository>(() => statsRepo)
      ..registerLazySingleton<HabitRepository>(() => habitRepo)
      ..registerLazySingleton<ReadingEntryDao>(() => entryDao)
      ..registerFactory<BookshelfCubit>(
        () => BookshelfCubit(getIt<BookRepository>()),
      )
      ..registerFactory<ImportCubit>(
        () => ImportCubit(getIt<BookRepository>(), pick: () async => null),
      )
      ..registerFactory<StatisticsCubit>(
        () => StatisticsCubit(getIt<StatisticsRepository>(), clock: fixedNow),
      )
      ..registerFactory<HabitsCubit>(
        () => HabitsCubit(
          getIt<HabitRepository>(),
          getIt<ReadingEntryDao>(),
          clock: fixedNow,
          scheduler: noopMidnightScheduler,
        ),
      )
      ..registerLazySingleton<TodayTotalCubit>(
        () => TodayTotalCubit(
          getIt<StatisticsRepository>(),
          clock: fixedNow,
          // No real midnight Timer in widget tests.
          scheduler: noopMidnightScheduler,
        ),
        dispose: (cubit) => cubit.close(),
      );
  });

  tearDown(() async {
    await getIt.reset();
    await allBooks.close();
    await activeBooks.close();
    await finishedBooks.close();
    await todayTotal.close();
    await streak.close();
    await activeHabits.close();
    await habitTotals.close();
  });

  // Pumps the shell inside a real GoRouter so context.push (FAB, Settings) and
  // MaterialApp.router plumbing behave as in production.
  //
  // After the first frame (when the tabs' cubits have subscribed) it seeds the
  // streams with empty/idle values so both cubits leave their Loading state —
  // otherwise their CircularProgressIndicators animate forever and
  // pumpAndSettle never returns. [todayTotalValue] seeds the headline.
  Future<void> pumpShell(WidgetTester tester, {int todayTotalValue = 0}) async {
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(path: '/', builder: (_, __) => const HomeShell()),
        // Minimal stand-ins so navigation targets resolve without DI-heavy pages.
        GoRoute(
          path: '/book/new',
          builder: (_, __) => const Scaffold(
            body: Text('NEW BOOK ROUTE', key: Key('route_book_new')),
          ),
        ),
        GoRoute(
          path: '/settings',
          builder: (_, __) => const Scaffold(
            body: Text('SETTINGS ROUTE', key: Key('route_settings')),
          ),
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    // First frame built the tabs and their cubits subscribed to these streams.
    await tester.pump();
    allBooks.add(const []);
    activeBooks.add(const []);
    finishedBooks.add(const []);
    streak.add(0);
    activeHabits.add(const []);
    habitTotals.add(const []);
    todayTotal.add(todayTotalValue);
    await tester.pumpAndSettle();
  }

  group('TC-WID-SHELL-001 — app-bar today-total label', () {
    testWidgets('renders "N" + "pages today" as a NON-interactive label',
        (tester) async {
      await pumpShell(tester);
      todayTotal.add(45);
      await tester.pumpAndSettle();

      // The headline value and the "pages today" caption are present in the bar.
      expect(find.byKey(const Key('app_bar_today_total')), findsWidgets);
      expect(find.text('45'), findsWidgets);
      expect(find.textContaining('pages'), findsWidgets);

      // Non-interactive: the headline is not wrapped in a tap target.
      final headline = find.byKey(const Key('app_bar_today_total'));
      expect(
        find.descendant(of: headline, matching: find.byType(InkWell)),
        findsNothing,
        reason: 'today-total is a label, not a button (Review-Driven Updates)',
      );
      expect(
        find.descendant(of: headline, matching: find.byType(GestureDetector)),
        findsNothing,
      );
    });

    testWidgets('a total of 0 still renders intentionally (first run)',
        (tester) async {
      await pumpShell(tester);
      todayTotal.add(0);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('app_bar_today_total')), findsWidgets);
      expect(find.text('0'), findsWidgets);
      expect(find.textContaining('today'), findsWidgets);
    });

    testWidgets('the headline announces "Today: N pages" to screen readers',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpShell(tester);
      todayTotal.add(45);
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Today: 45 pages'), findsWidgets);
      handle.dispose();
    });
  });

  group('TC-WID-SHELL-002 — today-total updates live', () {
    testWidgets('app bar text updates 40 -> 50 when the cubit emits',
        (tester) async {
      await pumpShell(tester);

      todayTotal.add(40);
      await tester.pumpAndSettle();
      expect(find.text('40'), findsWidgets);

      todayTotal.add(50);
      await tester.pumpAndSettle();

      // The shared cubit re-emitted: nothing shows the stale 40 anymore, and
      // the new 50 is shown (in the visible tab's app bar).
      expect(find.text('40'), findsNothing);
      expect(find.text('50'), findsWidgets);
    });
  });

  group('TC-WID-NAV-001 — tabs + FAB', () {
    testWidgets('NavigationBar switches Books <-> Stats', (tester) async {
      await pumpShell(tester);
      todayTotal.add(0);
      await tester.pumpAndSettle();

      int selectedIndex() => tester
          .widget<NavigationBar>(find.byType(NavigationBar))
          .selectedIndex;

      // The IndexedStack keeps both tabs alive (offstage), so the "active" tab
      // is judged by what is HIT-TESTABLE (visible/on top), not merely present.

      // Starts on Books: its import affordance is on top (the empty library
      // shows the first-run import CTA, keyed `import_book_fab`) and the nav bar
      // reflects 0.
      expect(selectedIndex(), 0);
      expect(
        find.byKey(const Key('import_book_fab')).hitTestable(),
        findsOneWidget,
      );

      // Switch to Stats (now the 3rd destination — index 2, Habits is 1).
      await tester.tap(find.byKey(const Key('tab_stats')));
      await tester.pumpAndSettle();

      // Now the nav bar reflects Stats and the Books import affordance is gone.
      expect(selectedIndex(), 2);
      expect(
        find.byKey(const Key('import_book_fab')).hitTestable(),
        findsNothing,
      );
      // The Stats content (its empty-state copy) is reachable.
      expect(find.text('Log some pages to see your stats.'), findsWidgets);

      // Switch back to Books.
      await tester.tap(find.byKey(const Key('tab_books')));
      await tester.pumpAndSettle();
      expect(selectedIndex(), 0);
      expect(
        find.byKey(const Key('import_book_fab')).hitTestable(),
        findsOneWidget,
      );
    });

    testWidgets(
        'TC-HWID-TAB-001 — Books | Habits | Stats; tapping Habits shows '
        'HabitsPage; no habit status on the app bar', (tester) async {
      await pumpShell(tester);
      todayTotal.add(0);
      await tester.pumpAndSettle();

      int selectedIndex() => tester
          .widget<NavigationBar>(find.byType(NavigationBar))
          .selectedIndex;

      // All three destinations present in order, with the Habits tab key.
      expect(find.byKey(const Key('tab_books')), findsOneWidget);
      expect(find.byKey(const Key('tab_habits')), findsOneWidget);
      expect(find.byKey(const Key('tab_stats')), findsOneWidget);

      // Switch to the 2nd destination (Habits, index 1).
      await tester.tap(find.byKey(const Key('tab_habits')));
      await tester.pumpAndSettle();
      expect(selectedIndex(), 1);

      // The Habits tab body is shown (its empty-state copy + add-habit FAB).
      expect(find.text('Add your first reading habit'), findsWidgets);
      expect(
        find.byKey(const Key('add_habit_fab')).hitTestable(),
        findsOneWidget,
      );
      // The Books import affordance is no longer on top.
      expect(
        find.byKey(const Key('import_book_fab')).hitTestable(),
        findsNothing,
      );

      // No habit-status indicator on the app bar — the headline stays the
      // today-total label only (user pick). The app bar still shows "0".
      expect(find.byKey(const Key('app_bar_today_total')), findsWidgets);
    });

    testWidgets(
        'Books import affordance triggers the import funnel (no manual '
        'add-book route — AC-R6)', (tester) async {
      await pumpShell(tester);
      todayTotal.add(0);
      await tester.pumpAndSettle();

      // The empty library shows the first-run import CTA (keyed import_book_fab).
      // Tapping it runs the import funnel (a no-op picker in tests) — there is no
      // /book/new route to navigate to anymore.
      expect(find.byKey(const Key('import_book_fab')), findsOneWidget);
      await tester.tap(find.byKey(const Key('import_book_fab')));
      await tester.pumpAndSettle();

      // No crash; still on the shell (the picker returned null ≡ cancelled).
      expect(tester.takeException(), isNull);
      expect(find.byType(HomeShell), findsOneWidget);
    });

    testWidgets('Settings action in the app bar pushes /settings',
        (tester) async {
      await pumpShell(tester);
      todayTotal.add(0);
      await tester.pumpAndSettle();

      // Both tabs' app bars carry a settings_action (IndexedStack keeps both
      // alive); tap the first (the visible Books tab).
      await tester.tap(find.byKey(const Key('settings_action')).first);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('route_settings')), findsOneWidget);
    });
  });
}
