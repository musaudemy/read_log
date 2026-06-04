// =============================================================================
// Golden end-to-end flow — runnable NOW via `flutter test` (no emulator).
// =============================================================================
//
// This is the headless companion to the device-grade `integration_test/
// app_test.dart` (TC-INT-001). It drives the REAL application stack — the real
// production DI graph from `registerDatabaseDependencies` (real in-memory /
// on-disk Drift, the real `BookRepositoryImpl`, `StatisticsRepositoryImpl`,
// `BackupService`, and the real cubits the screens bind to: `BooksCubit`,
// `ProgressUpdateCubit`, `StatisticsCubit`, `TodayTotalCubit`) — through the
// exact parent-mandated 9-step script (test-specs §7) and asserts the exact
// numbers the UI shows: 40 → 50 → 45 (no negative), per-book 35 / 10,
// auto-finish + Undo, a lossless backup round-trip, and persistence across an
// app restart.
//
// WHY drive the cubits/services directly instead of pumping `ReadLogApp` in
// `testWidgets`:
//   * SP-07 documented (test/helpers/mock_di.dart) that mounting a REAL Drift
//     database inside `testWidgets` HANGS the runner — FakeAsync never advances
//     Drift's background query-completion, and the in-memory DB keeps the
//     isolate alive. A spike confirmed it: even just mounting `ReadLogApp` to
//     the empty state under `tester.runAsync()` leaks pending Material
//     housekeeping `Timer`s and trips `_verifyInvariants` ("A Timer is still
//     pending…"), so the full MaterialApp tree is not viable headless here.
//   * Driving the SAME cubits/repos/service the widgets bind to — in a plain
//     `test()` on the real event loop, awaiting the cubit STREAMS (not polling
//     `.state`, which starves Drift's notification microtasks) — exercises the
//     real end-to-end behavior deterministically: real SQL, real transactions,
//     real reactive `.watch()` streams, the real `ProgressEngine` math, real
//     finish/undo, and the real backup transaction. The widgets that render
//     these states (`StatTile`, `BookTile`, `TodayTotalAppBar`, charts, etc.)
//     are proven over these cubits by the §6 widget suite. So the headline
//     behavior is fully proven in `flutter test`.
//
// STUBBED BOUNDARY (documented per the SP-08 brief): step 8's "Export" in the
// app opens the OS share sheet (`share_plus`) and "Import" uses the file picker
// (`file_picker`) — platform channels with no headless implementation. This
// test drives the REAL `BackupService.exportToJson()` / `importReplace()` — the
// exact persistence logic those buttons invoke (the cubit only forwards to it)
// — so the lossless round-trip + delta-recompute + transactional replace are
// all really exercised. Only the share-sheet / file-picker I/O is bypassed; the
// button→service wiring is covered by the Settings widget specs.
// =============================================================================
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/di/locator.dart';
import 'package:read_log/core/notifications/reminder_scheduler.dart';
import 'package:read_log/core/utils/date_range.dart';
import 'package:read_log/features/backup/data/backup_service.dart';
import 'package:read_log/features/books/domain/book_repository.dart';
import 'package:read_log/features/books/presentation/cubit/books_cubit.dart';
import 'package:read_log/features/books/presentation/cubit/progress_update_cubit.dart';
import 'package:read_log/features/statistics/domain/statistics_repository.dart';
import 'package:read_log/features/statistics/presentation/cubit/statistics_cubit.dart';
import 'package:read_log/features/statistics/presentation/cubit/today_total_cubit.dart';

import '../helpers/noop_scheduler.dart';

void main() {
  // The app-wide TodayTotalCubit registers a WidgetsBindingObserver in its
  // constructor (the production locator uses observeLifecycle: true), so the
  // test binding must be initialized even for these plain `test()`s.
  TestWidgetsFlutterBinding.ensureInitialized();

  // The parent-mandated fixed clock — the SAME instant before and after the
  // step-9 "relaunch" so "today" matches (test-specs §7 note). Monday.
  final fixedNow = DateTime(2026, 6, 1, 9);
  DateTime clock() => fixedNow;

  // Parent-mandated numbers (verbatim, §7): book #1 starts at 20 of 300.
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
      // Inert reminder seam: the production graph would otherwise build the real
      // plugin-backed scheduler; the golden flow exercises no notifications.
      reminderScheduler: const NoopReminderScheduler(),
    );
  }

  setUp(() async {
    // The persistence step (9) opens a second on-disk AppDatabase alongside the
    // harness one; they use distinct executors, so Drift's "multiple databases"
    // warning is a false positive here (mirrors test/helpers/db_harness.dart).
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
  // Small helpers that read the REAL cubits the way the UI does.
  // ---------------------------------------------------------------------------

  /// The total the app-bar headline would show right now.
  int headline(TodayTotalCubit c) => switch (c.state) {
        TodayTotalLoaded(:final total) => total,
        TodayTotalLoading() => -1,
      };

  /// Builds a ProgressUpdateCubit for [bookId] exactly as `BookDetailPage`
  /// does (get_it factoryParam seeded with the freshly-read book + fixed clock
  /// is already baked into the registration).
  Future<ProgressUpdateCubit> editorFor(int bookId) async {
    final book = await getIt<BookRepository>().getBook(bookId);
    return getIt<ProgressUpdateCubit>(param1: book);
  }

  /// Waits for [cubit] to load (its first query for the default Day period).
  Future<StatisticsLoaded> loadedStats(StatisticsCubit cubit) =>
      currentOrNext<StatisticsState>(
        cubit,
        (s) => s is StatisticsLoaded,
      ).then((s) => s as StatisticsLoaded);

  test(
    'TC-INT-001 (headless) — full golden flow: add, log, correct, finish+undo, '
    'backup round-trip, persist across restart',
    () async {
      final repo = getIt<BookRepository>();
      final stats = getIt<StatisticsRepository>();
      final todayCubit = getIt<TodayTotalCubit>();

      // ---- Step 1: launch → empty state, today total 0 --------------------
      // BooksCubit subscribes to the two reactive streams; first Loaded state
      // is the empty account. (A cubit emits its initial loaded state via a
      // microtask in its constructor, which may land before we subscribe — so
      // read `.state` first, then await the stream only if not there yet.)
      final booksCubit = getIt<BooksCubit>();
      final firstBooks = await currentOrNext<BooksState>(
        booksCubit,
        (s) => s is BooksLoaded,
      ) as BooksLoaded;
      expect(firstBooks.isEmpty, isTrue, reason: 'fresh account → empty state');
      // The headline starts at 0 (intentional first-run, AC-08).
      final firstTotal = await currentOrNext<TodayTotalState>(
        todayCubit,
        (s) => s is TodayTotalLoaded,
      );
      expect(firstTotal, const TodayTotalLoaded(0));

      // ---- Step 2: add book #1 (total 300, start 20) ----------------------
      final book1 = (await repo.addBook(
        title: 'The Pragmatic Programmer',
        author: 'Hunt & Thomas',
        totalPages: book1Total,
        startPage: book1Start,
        now: fixedNow,
      ))
          .dataOrNull;
      expect(book1, isNotNull, reason: 'AC-01: valid book is added');
      // It appears active, not finished, and progress reflects the start page
      // (current == start ⇒ 0% read, baseline NOT counted — AC-06).
      final afterAdd1 = await booksCubit.stream.firstWhere(
        (s) => s is BooksLoaded && s.active.any((b) => b.id == book1),
      ) as BooksLoaded;
      final b1Added = afterAdd1.active.firstWhere((b) => b.id == book1);
      // currentPage sits at the start page — the baseline is not advanced, so
      // nothing is counted as "read" yet (AC-06). (The absolute progress bar
      // does show start/total = 20/300 ≈ 7%; "0% read" in the spec refers to
      // pages-read, which is what the day deltas below verify.)
      expect(b1Added.currentPage, book1Start);
      expect(b1Added.isFinished, isFalse);
      expect(afterAdd1.finished, isEmpty);

      // ---- Step 3: set current page 60 → today total 40 -------------------
      final editor1 = await editorFor(book1!);
      // Await the headline stream reaching 40 (the reactive Drift re-emit after
      // the write commits — proven the right way to observe it).
      final to40 = expectLater(
        todayCubit.stream,
        emitsThrough(const TodayTotalLoaded(40)),
      );
      await editor1.setPage(60);
      // The cubit reports the per-book delta for the "▲ N today" feedback.
      final s3 = editor1.state;
      expect(s3, isA<ProgressUpdateSuccess>());
      expect((s3 as ProgressUpdateSuccess).pagesReadToday, 40);
      await to40;
      expect(headline(todayCubit), 40);
      // The book now reads 60/300.
      expect((await repo.getBook(book1))!.currentPage, 60);

      // ---- Step 4: add book #2, log +10 → today total 50 ------------------
      final book2 = (await repo.addBook(
        title: 'Animal Farm',
        author: 'George Orwell',
        totalPages: book2Total,
        startPage: 0,
        now: fixedNow,
      ))
          .dataOrNull!;
      final editor2 = await editorFor(book2);
      final to50 = expectLater(
        todayCubit.stream,
        emitsThrough(const TodayTotalLoaded(50)),
      );
      await editor2.setPage(10);
      expect((editor2.state as ProgressUpdateSuccess).pagesReadToday, 10);
      await to50;
      expect(headline(todayCubit), 50, reason: 'AC-07/08: 40 + 10');

      // ---- Step 5: correct book #1 down to 55 → today total 45 (no neg) ---
      final to45 = expectLater(
        todayCubit.stream,
        emitsThrough(const TodayTotalLoaded(45)),
      );
      // editor1 still validates against book1's start/total (unchanged), so
      // setPage(55) is valid; the repo recomputes the day delta from the
      // pre-today baseline (startPage 20) ⇒ 35, never negative (AC-13).
      await editor1.setPage(55);
      expect((editor1.state as ProgressUpdateSuccess).pagesReadToday, 35);
      await to45;
      expect(headline(todayCubit), 45, reason: 'AC-13: 35 + 10, no negative');
      expect((await repo.getBook(book1))!.currentPage, 55);

      // ---- Step 6: Stats Day view → total 45 + per-book breakdown 35 / 10 -
      final statsCubit = getIt<StatisticsCubit>();
      final loaded = await loadedStats(statsCubit);
      expect(loaded.period, Period.day);
      expect(loaded.total, 45, reason: 'AC-10: day total');
      // Per-book breakdown, descending: Pragmatic 35, Animal Farm 10 (AC-11).
      expect(
        loaded.breakdown.map((b) => (b.bookId, b.pages)).toList(),
        [(book1, 35), (book2, 10)],
      );
      // The Day series is the zero-filled last-7-days window ending today, and
      // today's bar equals 45 (no negative bars anywhere — AC-13).
      expect(loaded.series.length, 7);
      expect(loaded.series.last.pages, 45);
      expect(loaded.series.every((d) => d.pages >= 0), isTrue);

      // ---- Step 7: finish book #2 (page == total) → Finished; Undo ---------
      // Re-read book2 so the editor validates against current data, then finish.
      final editor2b = await editorFor(book2);
      await editor2b.setPage(book2Total); // 112 == total ⇒ auto-finish
      final finState = editor2b.state as ProgressUpdateSuccess;
      expect(
        finState.justFinished,
        isTrue,
        reason: 'AC-12: crossing total auto-finishes',
      );
      // It left the active stream and entered the finished stream. BooksCubit
      // merges two independent Drift streams, so wait for the SETTLED state
      // (in finished AND not active) rather than a transient mid-update frame.
      final afterFinish = await booksCubit.stream.firstWhere(
        (s) =>
            s is BooksLoaded &&
            s.finished.any((b) => b.id == book2) &&
            !s.active.any((b) => b.id == book2),
      ) as BooksLoaded;
      expect(afterFinish.active.any((b) => b.id == book2), isFalse);
      expect((await repo.getBook(book2))!.isFinished, isTrue);

      // Undo → un-finish: finishedAt cleared, back in the active list (F2).
      // Again wait for the settled state (active AND not finished).
      await editor2b.undo();
      final afterUndo = await booksCubit.stream.firstWhere(
        (s) =>
            s is BooksLoaded &&
            s.active.any((b) => b.id == book2) &&
            !s.finished.any((b) => b.id == book2),
      ) as BooksLoaded;
      expect(afterUndo.finished.any((b) => b.id == book2), isFalse);
      final b2Undone = await repo.getBook(book2);
      expect(
        b2Undone!.isFinished,
        isFalse,
        reason: 'AC-12/F2: undo un-finishes',
      );
      expect(b2Undone.finishedAt, isNull);

      // Re-finish so the rest of the flow has a finished book to round-trip.
      final editor2c = await editorFor(book2);
      final toFinishedAgain = expectLater(
        booksCubit.stream,
        emitsThrough(
          predicate<BooksState>(
            (s) =>
                s is BooksLoaded &&
                s.finished.any((b) => b.id == book2) &&
                !s.active.any((b) => b.id == book2),
          ),
        ),
      );
      await editor2c.setPage(book2Total);
      await toFinishedAgain;

      // Finishing book #2 today means all 112 of its pages were read today, so
      // the legitimate day total is now book1's 35 + book2's 112 = 147 (a
      // correct consequence of the finish; the canonical 40→50→45 checkpoints
      // were asserted in steps 3–6 before the finish). Capture the real value
      // and prove the backup round-trip preserves exactly it.
      final todayTotalAfterFinish =
          await getIt<StatisticsRepository>().watchTodayTotal(fixedNow).first;
      expect(todayTotalAfterFinish, 147);

      // Snapshot the everything-that-matters state for the round-trip compare.
      final before = await _snapshot(getIt(), getIt(), fixedNow);

      // ---- Step 8: backup round-trip (export → import "replace") -----------
      // Drive the REAL service the Settings buttons call (share-sheet / file
      // picker bypassed — see file header). Export, then replace-import the
      // SAME JSON: the import WIPES inside its own transaction and recomputes
      // every delta from raw endPages, so this is a true user replace-flow.
      final service = getIt<BackupService>();
      final exportedJson = await service.exportToJson();
      await service.importReplace(exportedJson);

      final afterImport = await _snapshot(getIt(), getIt(), fixedNow);
      expect(
        afterImport,
        before,
        reason: 'AC-19: round-trip is lossless (books + entries + stats + '
            'finished + streak identical; deltas recomputed)',
      );

      // The live headline still reads the same total after the replace-import
      // (a fresh one-shot read confirms the recomputed deltas persisted).
      expect(
        await stats.watchTodayTotal(fixedNow).first,
        todayTotalAfterFinish,
      );

      await booksCubit.close();
      await editor1.close();
      await editor2.close();
      await editor2b.close();
      await editor2c.close();
      await statsCubit.close();
      await todayCubit.close();

      // ---- Step 9: kill & relaunch → data persisted -----------------------
      // Persistence across a real restart needs an on-disk store (an in-memory
      // DB can't survive its own close), so export the current data, then open
      // a BRAND-NEW AppDatabase backed by a real temp FILE, wire a fresh DI
      // graph over it (as `main.dart` would on a cold start), import the
      // backup, then CLOSE and RE-OPEN that file to prove the rows survive the
      // process restart and re-materialize identically.
      final tempDir =
          await Directory.systemTemp.createTemp('readlog_golden_persist');
      final dbFile = File(p.join(tempDir.path, 'read_log.sqlite'));
      try {
        // Cold start #1: open the file, wire DI, restore the backup.
        await getIt.reset();
        final diskDb1 = await AppDatabase.openFile(dbFile);
        wireApp(diskDb1);
        await getIt<BackupService>().importReplace(exportedJson);
        final persistedBefore = await _snapshot(getIt(), getIt(), fixedNow);
        await getIt.reset();
        await diskDb1.close(); // <-- the "kill"

        // Cold start #2: re-open the SAME file fresh (the "relaunch").
        final diskDb2 = await AppDatabase.openFile(dbFile);
        wireApp(diskDb2);
        final persistedAfter = await _snapshot(getIt(), getIt(), fixedNow);

        expect(
          persistedAfter,
          persistedBefore,
          reason: 'AC-14: Drift data survives a restart',
        );
        // And it still matches the original pre-export state.
        expect(
          persistedAfter,
          before,
          reason: 'AC-14/AC-19: identical to before the backup + restart',
        );

        await getIt.reset();
        await diskDb2.close();
      } finally {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        // setUp/tearDown owns a fresh in-memory db; re-arm one so tearDown's
        // close() has a live db (we reset DI above).
        db = AppDatabase.forTesting(NativeDatabase.memory());
        wireApp(db);
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}

/// Resolves to [cubit]'s current state if it already satisfies [test],
/// otherwise to the next emitted state that does.
///
/// A Cubit's `.stream` only delivers states emitted *after* you listen; the
/// initial loaded state (scheduled as a microtask in the constructor) may have
/// already landed in `.state`. Checking `.state` first avoids waiting forever
/// for a transition that already happened.
Future<S> currentOrNext<S>(
  StateStreamable<S> cubit,
  bool Function(S) test,
) async {
  if (test(cubit.state)) return cubit.state;
  return cubit.stream.firstWhere(test);
}

/// A snapshot of everything-that-matters for round-trip / restart equality:
/// every book's identity + invariants, every entry's `(endPage, pagesRead)`,
/// the streak, and today's total. Mirrors the service spec's `snapshot()`.
Future<Map<String, Object?>> _snapshot(
  BookRepository bookRepo,
  StatisticsRepository statsRepo,
  DateTime now,
) async {
  final active = await bookRepo.watchActiveBooks().first;
  final finished = await bookRepo.watchFinishedBooks().first;
  final all = [...active, ...finished]..sort((a, b) => a.id.compareTo(b.id));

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
