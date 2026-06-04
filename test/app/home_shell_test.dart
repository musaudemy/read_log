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
import 'package:read_log/core/di/locator.dart';
import 'package:read_log/features/books/domain/book.dart';
import 'package:read_log/features/books/domain/book_repository.dart';
import 'package:read_log/features/books/presentation/cubit/books_cubit.dart';
import 'package:read_log/features/statistics/domain/statistics_repository.dart';
import 'package:read_log/features/statistics/presentation/cubit/statistics_cubit.dart';
import 'package:read_log/features/statistics/presentation/cubit/today_total_cubit.dart';

import '../helpers/mocks.dart';
import '../helpers/noop_scheduler.dart';

void main() {
  late MockBookRepository bookRepo;
  late MockStatisticsRepository statsRepo;
  late StreamController<List<Book>> activeBooks;
  late StreamController<List<Book>> finishedBooks;
  late StreamController<int> todayTotal;
  late StreamController<int> streak;

  // A fixed clock so "today" is deterministic for the cubits under test.
  DateTime fixedNow() => DateTime(2026, 6, 1, 9);

  setUpAll(registerCommonFallbacks);

  setUp(() async {
    bookRepo = MockBookRepository();
    statsRepo = MockStatisticsRepository();
    activeBooks = StreamController<List<Book>>.broadcast();
    finishedBooks = StreamController<List<Book>>.broadcast();
    todayTotal = StreamController<int>.broadcast();
    streak = StreamController<int>.broadcast();

    // ---- BookRepository: empty lists (Books tab shows its empty state) -------
    when(bookRepo.watchActiveBooks).thenAnswer((_) => activeBooks.stream);
    when(bookRepo.watchFinishedBooks).thenAnswer((_) => finishedBooks.stream);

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
      ..registerFactory<BooksCubit>(() => BooksCubit(getIt<BookRepository>()))
      ..registerFactory<StatisticsCubit>(
        () => StatisticsCubit(getIt<StatisticsRepository>(), clock: fixedNow),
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
    await activeBooks.close();
    await finishedBooks.close();
    await todayTotal.close();
    await streak.close();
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
    activeBooks.add(const []);
    finishedBooks.add(const []);
    streak.add(0);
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

      // Starts on Books: its add-book FAB is on top and the nav bar reflects 0.
      expect(selectedIndex(), 0);
      expect(
        find.byKey(const Key('add_book_fab')).hitTestable(),
        findsOneWidget,
      );

      // Switch to Stats.
      await tester.tap(find.byKey(const Key('tab_stats')));
      await tester.pumpAndSettle();

      // Now the nav bar reflects Stats and the Books FAB is no longer on top.
      expect(selectedIndex(), 1);
      expect(find.byKey(const Key('add_book_fab')).hitTestable(), findsNothing);
      // The Stats content (its empty-state copy) is reachable.
      expect(find.text('Log some pages to see your stats.'), findsWidgets);

      // Switch back to Books.
      await tester.tap(find.byKey(const Key('tab_books')));
      await tester.pumpAndSettle();
      expect(selectedIndex(), 0);
      expect(
        find.byKey(const Key('add_book_fab')).hitTestable(),
        findsOneWidget,
      );
    });

    testWidgets('FAB on Books pushes /book/new', (tester) async {
      await pumpShell(tester);
      todayTotal.add(0);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('add_book_fab')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('route_book_new')), findsOneWidget);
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
