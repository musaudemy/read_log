// =============================================================================
// Golden end-to-end flow — runnable NOW via `flutter test` (no emulator).
// =============================================================================
//
// The headless companion to the device-grade integration flow. It drives the
// REAL application stack — the real production DI graph from
// `registerDatabaseDependencies` (real in-memory / on-disk Drift, the real
// `BookRepositoryImpl`, `StatisticsRepositoryImpl`, `BackupService`, and the
// real `BookshelfCubit` / `StatisticsCubit` / `TodayTotalCubit` the screens
// bind to) — through the parent-mandated numeric script and asserts the exact
// numbers the UI shows: 40 → 50 → 45 (no negative), per-book 35 / 10,
// auto-finish + un-finish, a lossless backup round-trip, and persistence across
// an app restart.
//
// sp-r5 retarget: the manual `ProgressUpdateCubit` / `BookFormCubit` /
// `repo.addBook` write surface was REMOVED (AC-R6). The engine money-path is now
// driven the way the **reader** drives it (sp-r6/r7) — directly through
// `BookRepository.updateCurrentPage(...)`, the unchanged single-transaction
// engine call. Books are seeded via the DAO insert path (import/restore-only,
// NOT a manual UI surface); the 3-shelf library is observed through the real
// `BookshelfCubit` (Reading / Not started / Finished). The engine math + the
// 301-test net it guards are untouched.
//
// WHY drive the cubits/services directly instead of pumping `ReadLogApp` in
// `testWidgets`: SP-07 documented (test/helpers/mock_di.dart) that mounting a
// REAL Drift database inside `testWidgets` HANGS the runner; driving the SAME
// cubits/repos/service the widgets bind to — in a plain `test()` on the real
// event loop, awaiting the cubit STREAMS — exercises the real end-to-end
// behavior deterministically.
// =============================================================================
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/book_dao.dart';
import 'package:read_log/core/di/locator.dart';
import 'package:read_log/core/notifications/reminder_scheduler.dart';
import 'package:read_log/core/utils/date_range.dart';
import 'package:read_log/features/backup/data/backup_service.dart';
import 'package:read_log/features/books/domain/book_repository.dart';
import 'package:read_log/features/books/presentation/cubit/bookshelf_cubit.dart';
import 'package:read_log/features/statistics/domain/statistics_repository.dart';
import 'package:read_log/features/statistics/presentation/cubit/statistics_cubit.dart';
import 'package:read_log/features/statistics/presentation/cubit/today_total_cubit.dart';

import '../helpers/db_harness.dart';
import '../helpers/noop_scheduler.dart';

void main() {
  // The app-wide TodayTotalCubit registers a WidgetsBindingObserver in its
  // constructor, so the test binding must be initialized even for plain `test()`s.
  TestWidgetsFlutterBinding.ensureInitialized();

  // The parent-mandated fixed clock — the SAME instant before and after the
  // step-9 "relaunch" so "today" matches. Monday.
  final fixedNow = DateTime(2026, 6, 1, 9);
  DateTime clock() => fixedNow;

  // Parent-mandated numbers (verbatim): book #1 starts at 20 of 300.
  const book1Start = 20;
  const book1Total = 300;
  const book2Total = 112; // a short book we can finish

  late AppDatabase db;

  /// Registers the REAL production DI graph over [database], with the fixed
  /// clock + an inert midnight scheduler (no real Timer armed). Mirrors exactly
  /// how `main.dart` wires the app, only with the clock/DB injected.
  void wireApp(AppDatabase database) {
    registerDatabaseDependencies(
      database,
      clock: clock,
      todayTotalScheduler: noopMidnightScheduler,
      reminderScheduler: const NoopReminderScheduler(),
    );
  }

  setUp(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await getIt.reset();
    db = AppDatabase.forTesting(NativeDatabase.memory());
    wireApp(db);
  });

  tearDown(() async {
    await getIt.reset();
    await db.close();
  });

  // ---------------------------------------------------------------------------
  // Small helpers.
  // ---------------------------------------------------------------------------

  /// The total the app-bar headline would show right now.
  int headline(TodayTotalCubit c) => switch (c.state) {
        TodayTotalLoaded(:final total) => total,
        TodayTotalLoading() => -1,
      };

  /// Waits for [cubit] to load (its first query for the default Day period).
  Future<StatisticsLoaded> loadedStats(StatisticsCubit cubit) =>
      currentOrNext<StatisticsState>(
        cubit,
        (s) => s is StatisticsLoaded,
      ).then((s) => s as StatisticsLoaded);

  test(
    'TC-INT-001 (headless) — full golden flow: seed, read, correct, finish+undo, '
    'backup round-trip, persist across restart',
    () async {
      final repo = getIt<BookRepository>();
      final bookDao = getIt<BookDao>();
      final stats = getIt<StatisticsRepository>();
      final todayCubit = getIt<TodayTotalCubit>();

      // ---- Step 1: launch → empty library, today total 0 ------------------
      final shelfCubit = getIt<BookshelfCubit>();
      final firstShelf = await currentOrNext<BookshelfState>(
        shelfCubit,
        (s) => s is BookshelfLoaded,
      ) as BookshelfLoaded;
      expect(firstShelf.isCompletelyEmpty, isTrue, reason: 'fresh → empty');
      final firstTotal = await currentOrNext<TodayTotalState>(
        todayCubit,
        (s) => s is TodayTotalLoaded,
      );
      expect(firstTotal, const TodayTotalLoaded(0));

      // ---- Step 2: seed book #1 (total 300, start 20) ---------------------
      // Seeded via the DAO insert path (import/restore-only — NOT a manual UI
      // surface; the manual addBook was removed in sp-r5).
      final book1 = await seedBook(
        bookDao,
        title: 'The Pragmatic Programmer',
        author: 'Hunt & Thomas',
        totalPages: book1Total,
        startPage: book1Start,
        createdAt: fixedNow,
      );
      // It appears in Not-started (currentPage == startPage ⇒ unstarted).
      final afterAdd1 = await shelfCubit.stream.firstWhere(
        (s) => s is BookshelfLoaded && s.notStarted.any((b) => b.id == book1),
      ) as BookshelfLoaded;
      final b1Added = afterAdd1.notStarted.firstWhere((b) => b.id == book1);
      expect(b1Added.currentPage, book1Start);
      expect(b1Added.isFinished, isFalse);
      expect(afterAdd1.finished, isEmpty);

      // ---- Step 3: read book #1 to page 60 → today total 40 ---------------
      // updateCurrentPage is the unchanged engine call the reader exit drives.
      final to40 = expectLater(
        todayCubit.stream,
        emitsThrough(const TodayTotalLoaded(40)),
      );
      final s3 = await repo.updateCurrentPage(book1, 60, now: fixedNow);
      expect(s3.isSuccess, isTrue);
      expect(s3.dataOrNull, 40, reason: 'per-book delta 60 - 20');
      await to40;
      expect(headline(todayCubit), 40);
      expect((await repo.getBook(book1))!.currentPage, 60);

      // ---- Step 4: seed book #2, read +10 → today total 50 ----------------
      final book2 = await seedBook(
        bookDao,
        title: 'Animal Farm',
        author: 'George Orwell',
        totalPages: book2Total,
        startPage: 0,
        createdAt: fixedNow,
      );
      final to50 = expectLater(
        todayCubit.stream,
        emitsThrough(const TodayTotalLoaded(50)),
      );
      final s4 = await repo.updateCurrentPage(book2, 10, now: fixedNow);
      expect(s4.dataOrNull, 10);
      await to50;
      expect(headline(todayCubit), 50, reason: 'AC-07/08: 40 + 10');

      // ---- Step 5: correct book #1 down to 55 → today total 45 (no neg) ---
      final to45 = expectLater(
        todayCubit.stream,
        emitsThrough(const TodayTotalLoaded(45)),
      );
      final s5 = await repo.updateCurrentPage(book1, 55, now: fixedNow);
      expect(s5.dataOrNull, 35, reason: 'max(0, 55-20); never negative');
      await to45;
      expect(headline(todayCubit), 45, reason: 'AC-13: 35 + 10, no negative');
      expect((await repo.getBook(book1))!.currentPage, 55);

      // ---- Step 6: Stats Day view → total 45 + per-book breakdown 35 / 10 -
      final statsCubit = getIt<StatisticsCubit>();
      final loaded = await loadedStats(statsCubit);
      expect(loaded.period, Period.day);
      expect(loaded.total, 45, reason: 'AC-10: day total (June month)');
      expect(
        loaded.breakdown.map((b) => (b.bookId, b.pages)).toList(),
        [(book1, 35), (book2, 10)],
      );
      // New Day semantics: the series is the whole anchor month (June → 30 days,
      // zero-filled). All reading is on 2026-06-01 (the month's first day).
      expect(loaded.series.length, 30);
      expect(loaded.series.first.date, DateTime(2026, 6, 1));
      expect(
        loaded.series.first.pages,
        45,
        reason: 'all reading lands on 06-01',
      );
      expect(loaded.series.last.date, DateTime(2026, 6, 30));
      expect(
        loaded.series.fold<int>(0, (a, d) => a + d.pages),
        45,
        reason: 'the month series sums to the day total',
      );
      expect(loaded.series.every((d) => d.pages >= 0), isTrue);

      // ---- Step 7: finish book #2 (page == total) → Finished; un-finish ----
      await repo.updateCurrentPage(book2, book2Total, now: fixedNow);
      // It left Reading/Not-started and entered the Finished shelf.
      final afterFinish = await shelfCubit.stream.firstWhere(
        (s) =>
            s is BookshelfLoaded &&
            s.finished.any((b) => b.id == book2) &&
            !s.reading.any((b) => b.id == book2),
      ) as BookshelfLoaded;
      expect(afterFinish.notStarted.any((b) => b.id == book2), isFalse);
      expect((await repo.getBook(book2))!.isFinished, isTrue);

      // Downward correction below total un-finishes (F2): finishedAt cleared.
      await repo.updateCurrentPage(book2, book2Total - 1, now: fixedNow);
      final afterUndo = await shelfCubit.stream.firstWhere(
        (s) =>
            s is BookshelfLoaded &&
            s.reading.any((b) => b.id == book2) &&
            !s.finished.any((b) => b.id == book2),
      ) as BookshelfLoaded;
      expect(afterUndo.finished.any((b) => b.id == book2), isFalse);
      final b2Undone = await repo.getBook(book2);
      expect(
        b2Undone!.isFinished,
        isFalse,
        reason: 'AC-12/F2: undo un-finishes',
      );
      expect(b2Undone.finishedAt, isNull);

      // Re-finish so the rest of the flow has a finished book to round-trip.
      final toFinishedAgain = expectLater(
        shelfCubit.stream,
        emitsThrough(
          predicate<BookshelfState>(
            (s) =>
                s is BookshelfLoaded &&
                s.finished.any((b) => b.id == book2) &&
                !s.reading.any((b) => b.id == book2),
          ),
        ),
      );
      await repo.updateCurrentPage(book2, book2Total, now: fixedNow);
      await toFinishedAgain;

      // Finishing book #2 today means all 112 of its pages were read today, so
      // the legitimate day total is now book1's 35 + book2's 112 = 147.
      final todayTotalAfterFinish =
          await getIt<StatisticsRepository>().watchTodayTotal(fixedNow).first;
      expect(todayTotalAfterFinish, 147);

      // Snapshot the everything-that-matters state for the round-trip compare.
      final before = await _snapshot(getIt(), getIt(), fixedNow);

      // ---- Step 8: backup round-trip (export → import "replace") -----------
      // Backup v3: export a `.zip` (schema-driven snapshot + FB2 files) and
      // re-import it. The DAO-seeded books here carry no FB2 file, so the zip
      // bundles only the manifest; the round-trip still recomputes deltas.
      final service = getIt<BackupService>();
      final exportedZip = await service.exportToBytes();
      await service.importFromBytes(exportedZip);

      final afterImport = await _snapshot(getIt(), getIt(), fixedNow);
      expect(
        afterImport,
        before,
        reason: 'AC-R18: round-trip is lossless (books + entries + stats + '
            'finished + streak identical; deltas recomputed)',
      );
      expect(
        await stats.watchTodayTotal(fixedNow).first,
        todayTotalAfterFinish,
      );

      await shelfCubit.close();
      await statsCubit.close();
      await todayCubit.close();

      // ---- Step 9: kill & relaunch → data persisted -----------------------
      final tempDir =
          await Directory.systemTemp.createTemp('readlog_golden_persist');
      final dbFile = File(p.join(tempDir.path, 'read_log.sqlite'));
      try {
        await getIt.reset();
        final diskDb1 = await AppDatabase.openFile(dbFile);
        wireApp(diskDb1);
        await getIt<BackupService>().importFromBytes(exportedZip);
        final persistedBefore = await _snapshot(getIt(), getIt(), fixedNow);
        await getIt.reset();
        await diskDb1.close(); // <-- the "kill"

        final diskDb2 = await AppDatabase.openFile(dbFile);
        wireApp(diskDb2);
        final persistedAfter = await _snapshot(getIt(), getIt(), fixedNow);

        expect(
          persistedAfter,
          persistedBefore,
          reason: 'AC-14: Drift data survives a restart',
        );
        expect(
          persistedAfter,
          before,
          reason: 'AC-14/AC-19: identical to before the backup + restart',
        );

        await getIt.reset();
        await diskDb2.close();
      } finally {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        db = AppDatabase.forTesting(NativeDatabase.memory());
        wireApp(db);
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}

/// Resolves to [cubit]'s current state if it already satisfies [test],
/// otherwise to the next emitted state that does.
Future<S> currentOrNext<S>(
  StateStreamable<S> cubit,
  bool Function(S) test,
) async {
  if (test(cubit.state)) return cubit.state;
  return cubit.stream.firstWhere(test);
}

/// A snapshot of everything-that-matters for round-trip / restart equality.
Future<Map<String, Object?>> _snapshot(
  BookRepository bookRepo,
  StatisticsRepository statsRepo,
  DateTime now,
) async {
  final all = await bookRepo.watchAllBooks().first
    ..sort((a, b) => a.id.compareTo(b.id));

  final books = <String, Object?>{};
  final entries = <String, Object?>{};
  for (final b in all) {
    books['${b.id}'] = {
      'title': b.title,
      'author': b.author,
      'totalPages': b.totalPages,
      'startPage': b.startPage,
      'currentPage': b.currentPage,
      'isFinished': b.isFinished,
      'finishedAt': b.finishedAt != null,
    };
    final recent = await bookRepo.watchRecentEntries(b.id, limit: 1000).first;
    for (final e in recent) {
      final d = e.date;
      entries['${b.id}@${d.year}-${d.month}-${d.day}'] = {
        'endPage': e.endPage,
        'pagesRead': e.pagesRead,
      };
    }
  }

  return {
    'books': books,
    'entries': entries,
    'streak': await statsRepo.currentStreak(now),
    'todayTotal': await statsRepo.watchTodayTotal(now).first,
  };
}
