// Mock-backed get_it setup for app-shell / router widget tests.
//
// Per project convention (test-specs §1.1) widget tests mock the REPOSITORIES
// and seed reactive sources with test-owned StreamControllers; only DAO/repo
// tests use a real in-memory database (in plain `test()`, not `testWidgets`).
// Pumping a real Drift database inside `testWidgets` hangs the runner (FakeAsync
// never advances Drift's background query completion, and the in-memory DB keeps
// the isolate alive), so the shell/router tests register the real cubits over
// mock repos instead — fully deterministic, no hang.
import 'dart:async';

import 'package:read_log/core/database/daos/reading_entry_dao.dart';
import 'package:read_log/core/di/locator.dart';
import 'package:read_log/core/notifications/reminder_scheduler.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/features/backup/data/backup_service.dart';
import 'package:read_log/features/backup/presentation/cubit/backup_cubit.dart';
import 'package:read_log/features/books/domain/book.dart';
import 'package:read_log/features/books/domain/book_reading_entry.dart';
import 'package:read_log/features/books/domain/book_repository.dart';
import 'package:read_log/features/books/presentation/cubit/book_form_cubit.dart';
import 'package:read_log/features/books/presentation/cubit/book_reminder_cubit.dart';
import 'package:read_log/features/books/presentation/cubit/books_cubit.dart';
import 'package:read_log/features/books/presentation/cubit/progress_update_cubit.dart';
import 'package:read_log/features/habits/domain/habit.dart';
import 'package:read_log/features/habits/domain/habit_day.dart';
import 'package:read_log/features/habits/domain/habit_repository.dart';
import 'package:read_log/features/habits/presentation/cubit/habit_detail_cubit.dart';
import 'package:read_log/features/habits/presentation/cubit/habit_form_cubit.dart';
import 'package:read_log/features/habits/presentation/cubit/habits_cubit.dart';
import 'package:read_log/features/statistics/domain/statistics_repository.dart';
import 'package:read_log/features/statistics/presentation/cubit/statistics_cubit.dart';
import 'package:read_log/features/statistics/presentation/cubit/today_total_cubit.dart';
import 'package:mocktail/mocktail.dart';

import 'mocks.dart';
import 'noop_scheduler.dart';

/// Holds the mocks + controllers so a test can push live values and verify
/// calls. Built by [registerMockDi]; tear down with [disposeMockDi].
class MockDi {
  MockDi({
    required this.bookRepo,
    required this.statsRepo,
    required this.habitRepo,
    required this.entryDao,
    required this.activeBooks,
    required this.finishedBooks,
    required this.todayTotal,
    required this.streak,
    required this.activeHabits,
    required this.habitTotals,
    required this.backupService,
  });

  final MockBookRepository bookRepo;
  final MockStatisticsRepository statsRepo;
  final MockHabitRepository habitRepo;
  final MockReadingEntryDao entryDao;
  final StreamController<List<Book>> activeBooks;
  final StreamController<List<Book>> finishedBooks;
  final StreamController<int> todayTotal;
  final StreamController<int> streak;

  /// The Habits tab's active-habit list stream (seeded empty so the shell's
  /// Habits tab renders its empty state without a real DB).
  final StreamController<List<Habit>> activeHabits;

  /// The **one** shared per-day-totals stream the [HabitsCubit] subscribes to
  /// (P-1) — driven by tests, never a real Drift query.
  final StreamController<List<DatePagesRow>> habitTotals;

  /// Mock backing the `/settings` route's [BackupCubit]. Stubbed so export /
  /// import complete instantly — a REAL Drift service would hang `testWidgets`
  /// under FakeAsync (see header note). Settings specs stub/verify on this.
  final MockBackupService backupService;

  Future<void> dispose() async {
    await getIt.reset();
    await activeBooks.close();
    await finishedBooks.close();
    await todayTotal.close();
    await streak.close();
    await activeHabits.close();
    await habitTotals.close();
  }
}

/// The deterministic "today" the shell cubits anchor on.
DateTime mockToday() => DateTime(2026, 6, 1, 9);

/// Registers the real cubits over mock repositories in get_it, mirroring
/// `locator.dart`'s registration shapes. [books] seeds the active-books stream
/// (so detail/edit routes have a record); [getBook] resolves a single book for
/// the edit route. The today-total + streak streams are seeded to 0 and remain
/// open for live pushes.
MockDi registerMockDi({
  List<Book> books = const [],
  Book? getBook,
  Habit? getHabit,
}) {
  final bookRepo = MockBookRepository();
  final statsRepo = MockStatisticsRepository();
  final habitRepo = MockHabitRepository();
  final entryDao = MockReadingEntryDao();
  final activeBooks = StreamController<List<Book>>.broadcast();
  final finishedBooks = StreamController<List<Book>>.broadcast();
  final todayTotal = StreamController<int>.broadcast();
  final streak = StreamController<int>.broadcast();
  final activeHabits = StreamController<List<Habit>>.broadcast();
  final habitTotals = StreamController<List<DatePagesRow>>.broadcast();

  // ---- BookRepository -------------------------------------------------------
  when(bookRepo.watchActiveBooks).thenAnswer((_) => activeBooks.stream);
  when(bookRepo.watchFinishedBooks).thenAnswer((_) => finishedBooks.stream);
  when(() => bookRepo.watchBook(any()))
      .thenAnswer((_) => Stream<Book?>.value(getBook));
  when(() => bookRepo.getBook(any())).thenAnswer((_) async => getBook);
  when(bookRepo.getAllReminderBooks)
      .thenAnswer((_) async => const <ReminderBook>[]);
  when(
    () => bookRepo.setReminder(
      any(),
      enabled: any(named: 'enabled'),
      time: any(named: 'time'),
    ),
  ).thenAnswer((_) async => const Result.success(null));
  when(() => bookRepo.watchRecentEntries(any(), limit: any(named: 'limit')))
      .thenAnswer((_) => Stream.value(const <BookReadingEntry>[]));

  // ---- StatisticsRepository -------------------------------------------------
  when(() => statsRepo.watchTodayTotal(any()))
      .thenAnswer((_) => todayTotal.stream);
  when(() => statsRepo.watchCurrentStreak(any()))
      .thenAnswer((_) => streak.stream);
  when(() => statsRepo.totalForPeriod(any(), anchor: any(named: 'anchor')))
      .thenAnswer((_) async => 0);
  when(() => statsRepo.seriesForPeriod(any(), anchor: any(named: 'anchor')))
      .thenAnswer((_) async => const <DayPages>[]);
  when(() => statsRepo.breakdownForPeriod(any(), anchor: any(named: 'anchor')))
      .thenAnswer((_) async => const <BookPages>[]);
  when(() => statsRepo.currentStreak(any())).thenAnswer((_) async => 0);

  // ---- HabitRepository + ReadingEntryDao (Habits tab + detail/edit) ---------
  // Seeded so the shell's Habits tab renders (empty list → empty state). The
  // ONE shared per-day totals stream (P-1) is the entryDao's; seed it empty.
  // [getHabit] resolves a single habit for the detail/edit routes; its derived
  // read-paths are stubbed inert so the detail page renders without a real DB.
  when(habitRepo.watchActiveHabits).thenAnswer((_) => activeHabits.stream);
  when(() => entryDao.watchSumByDateInRange(any(), any()))
      .thenAnswer((_) => habitTotals.stream);
  when(() => habitRepo.getHabit(any())).thenAnswer((_) async => getHabit);
  when(() => habitRepo.watchHabit(any()))
      .thenAnswer((_) => Stream<Habit?>.value(getHabit));
  when(
    () => habitRepo.watchHistory(
      any(),
      any(),
      categoryId: any(named: 'categoryId'),
    ),
  ).thenAnswer((_) => Stream<List<HabitDay>>.value(const []));
  when(
    () => habitRepo.watchCurrentStreak(
      any(),
      categoryId: any(named: 'categoryId'),
    ),
  ).thenAnswer((_) => Stream<int>.value(0));
  when(() => habitRepo.bestStreak(any(), categoryId: any(named: 'categoryId')))
      .thenAnswer((_) async => 0);

  // ---- Cubits (same shapes as locator.dart) ---------------------------------
  getIt
    ..registerLazySingleton<BookRepository>(() => bookRepo)
    ..registerLazySingleton<StatisticsRepository>(() => statsRepo)
    // The notification seam: a noop in widget tests so the book-detail page
    // builds without touching the real plugin/timezone (mirrors locator.dart).
    ..registerSingleton<ReminderScheduler>(const NoopReminderScheduler())
    ..registerFactory<BooksCubit>(() => BooksCubit(getIt<BookRepository>()))
    ..registerFactoryParam<BookFormCubit, Book?, void>(
      (editing, _) => BookFormCubit(getIt<BookRepository>(), editing: editing),
    )
    ..registerFactoryParam<ProgressUpdateCubit, Book, void>(
      (book, _) => ProgressUpdateCubit(getIt<BookRepository>(), book: book),
    )
    ..registerFactoryParam<BookReminderCubit, Book, void>(
      (book, _) => BookReminderCubit(
        getIt<BookRepository>(),
        getIt<ReminderScheduler>(),
        book: book,
      ),
    )
    ..registerFactory<StatisticsCubit>(
      () => StatisticsCubit(getIt<StatisticsRepository>(), clock: mockToday),
    )
    ..registerLazySingleton<TodayTotalCubit>(
      () => TodayTotalCubit(
        getIt<StatisticsRepository>(),
        clock: mockToday,
        scheduler: noopMidnightScheduler,
      ),
      dispose: (cubit) => cubit.close(),
    )
    // ---- Habits cubits (same shapes as locator.dart) ------------------------
    ..registerLazySingleton<HabitRepository>(() => habitRepo)
    ..registerLazySingleton<ReadingEntryDao>(() => entryDao)
    ..registerFactory<HabitsCubit>(
      () => HabitsCubit(
        getIt<HabitRepository>(),
        getIt<ReadingEntryDao>(),
        clock: mockToday,
        scheduler: noopMidnightScheduler,
      ),
    )
    ..registerFactoryParam<HabitFormCubit, Habit?, void>(
      (editing, _) => HabitFormCubit(
        getIt<HabitRepository>(),
        editing: editing,
        clock: mockToday,
      ),
    )
    ..registerFactoryParam<HabitDetailCubit, Habit, void>(
      (habit, _) => HabitDetailCubit(
        getIt<HabitRepository>(),
        habit,
        clock: mockToday,
        scheduler: noopMidnightScheduler,
      ),
    );

  // ---- Backup (SP-10): MOCK service so /settings renders without a real DB --
  // A real Drift-backed BackupService would run queries under FakeAsync inside
  // testWidgets and hang the runner; the mock completes synchronously. Settings
  // specs override these stubs to drive success/error and verify calls.
  final backupService = MockBackupService();
  when(backupService.exportToJson).thenAnswer((_) async => '{}');
  when(backupService.shareBackup).thenAnswer((_) async {});
  when(() => backupService.importReplace(any())).thenAnswer((_) async {});
  getIt
    ..registerLazySingleton<BackupService>(() => backupService)
    ..registerFactory<BackupCubit>(() => BackupCubit(getIt<BackupService>()));

  return MockDi(
    bookRepo: bookRepo,
    statsRepo: statsRepo,
    habitRepo: habitRepo,
    entryDao: entryDao,
    activeBooks: activeBooks,
    finishedBooks: finishedBooks,
    todayTotal: todayTotal,
    streak: streak,
    activeHabits: activeHabits,
    habitTotals: habitTotals,
    backupService: backupService,
  );
}
