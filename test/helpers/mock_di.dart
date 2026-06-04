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

import 'package:read_log/core/di/locator.dart';
import 'package:read_log/features/backup/data/backup_service.dart';
import 'package:read_log/features/backup/presentation/cubit/backup_cubit.dart';
import 'package:read_log/features/books/domain/book.dart';
import 'package:read_log/features/books/domain/book_reading_entry.dart';
import 'package:read_log/features/books/domain/book_repository.dart';
import 'package:read_log/features/books/presentation/cubit/book_form_cubit.dart';
import 'package:read_log/features/books/presentation/cubit/books_cubit.dart';
import 'package:read_log/features/books/presentation/cubit/progress_update_cubit.dart';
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
    required this.activeBooks,
    required this.finishedBooks,
    required this.todayTotal,
    required this.streak,
    required this.backupService,
  });

  final MockBookRepository bookRepo;
  final MockStatisticsRepository statsRepo;
  final StreamController<List<Book>> activeBooks;
  final StreamController<List<Book>> finishedBooks;
  final StreamController<int> todayTotal;
  final StreamController<int> streak;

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
  }
}

/// The deterministic "today" the shell cubits anchor on.
DateTime mockToday() => DateTime(2026, 6, 1, 9);

/// Registers the real cubits over mock repositories in get_it, mirroring
/// `locator.dart`'s registration shapes. [books] seeds the active-books stream
/// (so detail/edit routes have a record); [getBook] resolves a single book for
/// the edit route. The today-total + streak streams are seeded to 0 and remain
/// open for live pushes.
MockDi registerMockDi({List<Book> books = const [], Book? getBook}) {
  final bookRepo = MockBookRepository();
  final statsRepo = MockStatisticsRepository();
  final activeBooks = StreamController<List<Book>>.broadcast();
  final finishedBooks = StreamController<List<Book>>.broadcast();
  final todayTotal = StreamController<int>.broadcast();
  final streak = StreamController<int>.broadcast();

  // ---- BookRepository -------------------------------------------------------
  when(bookRepo.watchActiveBooks).thenAnswer((_) => activeBooks.stream);
  when(bookRepo.watchFinishedBooks).thenAnswer((_) => finishedBooks.stream);
  when(() => bookRepo.watchBook(any()))
      .thenAnswer((_) => Stream<Book?>.value(getBook));
  when(() => bookRepo.getBook(any())).thenAnswer((_) async => getBook);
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

  // ---- Cubits (same shapes as locator.dart) ---------------------------------
  getIt
    ..registerLazySingleton<BookRepository>(() => bookRepo)
    ..registerLazySingleton<StatisticsRepository>(() => statsRepo)
    ..registerFactory<BooksCubit>(() => BooksCubit(getIt<BookRepository>()))
    ..registerFactoryParam<BookFormCubit, Book?, void>(
      (editing, _) => BookFormCubit(getIt<BookRepository>(), editing: editing),
    )
    ..registerFactoryParam<ProgressUpdateCubit, Book, void>(
      (book, _) => ProgressUpdateCubit(getIt<BookRepository>(), book: book),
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
    activeBooks: activeBooks,
    finishedBooks: finishedBooks,
    todayTotal: todayTotal,
    streak: streak,
    backupService: backupService,
  );
}
