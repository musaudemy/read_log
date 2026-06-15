// =============================================================================
// TC-G-E2E-001 — Reading Goals + Tracking analytics golden flow (HEADLESS).
// =============================================================================
//
// The single end-to-end script for the goals-and-analytics epic (schema v8) —
// it REPLACES the deleted `habits_flow_test.dart`. It drives the REAL
// production DI graph from `registerDatabaseDependencies` (real in-memory Drift,
// real `BookRepositoryImpl` over a real `BookFileStore`, real
// `StatisticsRepositoryImpl` + `GoalDao`, the real `StatisticsCubit` /
// `GoalCubit` / `TodayTotalCubit` the Tracking screen binds to, the real
// `BackupService`) with an injected fixed/advanceable clock, an inert midnight
// scheduler (no armed Timer), and a noop reminder scheduler.
//
// The money-path it asserts, step by step:
//
//   1. import one FB2 book (the REAL preview→commit path); seed a little PAST
//      reading history chronologically — 06-13 (a big day) + 06-14 (a small
//      day) — so the current-month calendar has real cells to mark. Headline
//      "pages today" (06-15) is still 0 (the past seeds aren't today).
//   2. set a daily goal (target 50) via the real `GoalCubit` → the Day month
//      calendar's marks appear LIVE: 06-13 ✓ (≥ 50), 06-14 ✗ (< 50, a past
//      miss), and TODAY 06-15 is **neutral** (never ✗). Setting the goal leaves
//      the headline UNAFFECTED (still 0).
//   3. log 30 pages today (< 50) → today cell STILL neutral (today is never a
//      miss); headline == 30.
//   4. log +25 (55 ≥ 50) → today cell flips to **✓** LIVE; headline == 55.
//   5. clear the goal → ALL marks gone (every day's met == null), the page
//      counts remain, and the headline is STILL 55 (clearing a goal touches no
//      reading data — AC-G8).
//   6. navigation: Day = month / Week = 3-month-of-weeks / Month = 12 months all
//      render; `next()` is CLAMPED at the present (no future window); prev/next
//      page and re-clamp.
//   7. backup round-trip: re-set the goal, export→import → the `Goals` row and
//      the recomputed reading + derived marks survive (regression of
//      TC-G-BACKUP-001); headline unchanged.
//
// WHY drive the cubits/services directly instead of pumping `ReadLogApp`: SP-07
// documented (and every later golden flow re-confirmed) that mounting a REAL
// Drift DB inside `testWidgets`'s FakeAsync runner HANGS — FakeAsync never
// advances Drift's background query completion. Driving the SAME cubits/repos/
// service the widgets bind to — in a plain `test()` on the real event loop,
// awaiting their streams — exercises the genuine end-to-end behaviour
// deterministically. The calendar's per-cell tri-state mark is read off the
// `StatisticsCubit.state.metByDate` map the `MonthCalendarView` consumes
// verbatim (the widget does NO `isMet` math itself — asserted in the widget
// suite); here we prove the cubit produces the right marks for real reading +
// goal data, end to end.
//
// DETERMINISM SEAMS: one app-wide MUTABLE injected `clock()` (so past-day reads
// are seeded by advancing it CHRONOLOGICALLY, then restored to ANCHOR_TODAY —
// the engine's recompute walk is only stable for monotonic-by-date endPages, so
// the seeds read forward in time, never backdated past a later day); the shared
// midnight scheduler is the inert `noopMidnightScheduler` (no real Timer is ever
// armed for the headline OR the stats cubit — the DI graph threads the same seam
// to both); a `NoopReminderScheduler`; a deterministic id sequence so import
// UUIDs are stable; a real `BookFileStore` over a tracked `systemTemp` dir torn
// down each test (so the import file-copy + backup zip run for real).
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
import 'package:read_log/core/utils/date_x.dart';
import 'package:read_log/features/backup/data/backup_service.dart';
import 'package:read_log/features/books/data/book_file_store.dart';
import 'package:read_log/features/books/domain/book_repository.dart';
import 'package:read_log/features/books/presentation/cubit/import_cubit.dart';
import 'package:read_log/features/statistics/domain/goal.dart';
import 'package:read_log/features/statistics/domain/statistics_repository.dart';
import 'package:read_log/features/statistics/presentation/cubit/goal_cubit.dart';
import 'package:read_log/features/statistics/presentation/cubit/statistics_cubit.dart';
import 'package:read_log/features/statistics/presentation/cubit/today_total_cubit.dart';

import '../helpers/fb2_fixtures.dart';
import '../helpers/noop_scheduler.dart';

void main() {
  // The app-wide TodayTotalCubit + the StatisticsCubit register a
  // WidgetsBindingObserver in their ctors, so the test binding must be
  // initialized even for a plain `test()`.
  TestWidgetsFlutterBinding.ensureInitialized();

  // A single, MUTABLE app-wide clock: every "today" decision reads it. We move
  // it forward in time to seed PAST June reading days (so the current-month
  // calendar has real ✓/✗ cells), then restore it to ANCHOR_TODAY so the cubit's
  // "today" resolves to 2026-06-15.
  final anchor = DateTime(2026, 6, 15, 9); // ANCHOR_TODAY (Monday 09:00 June).
  var now = anchor;
  DateTime clock() => now;

  // Deterministic id sequence so import UUIDs are stable.
  final ids = _SequenceIds();

  late AppDatabase db;
  late Directory tempRoot;
  late BookFileStore fileStore;

  /// Wires the REAL production DI graph over [database] with the fixed/mutable
  /// clock, an inert midnight scheduler (threaded to BOTH the headline and the
  /// stats cubit — no armed Timer), a noop reminder scheduler, the deterministic
  /// id seam, and a real `BookFileStore` rooted at [tempRoot]/books so the import
  /// file-copy + backup zip run for real.
  void wireApp(AppDatabase database) {
    fileStore = BookFileStore(
      booksDir: Directory(p.join(tempRoot.path, 'books')),
      newId: ids.next,
    );
    registerDatabaseDependencies(
      database,
      clock: clock,
      todayTotalScheduler: noopMidnightScheduler,
      reminderScheduler: const NoopReminderScheduler(),
      newId: ids.next,
      fileStore: fileStore,
    );
  }

  setUp(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    now = anchor;
    ids.reset();
    await getIt.reset();
    tempRoot = await Directory.systemTemp.createTemp('readlog_goals_golden');
    db = AppDatabase.forTesting(NativeDatabase.memory(), newId: ids.next);
    wireApp(db);
  });

  tearDown(() async {
    await getIt.reset();
    await db.close();
    if (tempRoot.existsSync()) tempRoot.deleteSync(recursive: true);
  });

  // ---- Helpers --------------------------------------------------------------

  /// Writes [fb2Xml] to a picked-file path in the temp root (the importer reads
  /// the path with `File(...).readAsBytes()`, so it must exist on disk).
  Future<String> writePicked(String name, String fb2Xml) async {
    final f = File(p.join(tempRoot.path, name));
    await f.writeAsString(fb2Xml);
    return f.path;
  }

  /// The headline "pages read today" the app bar shows right now.
  int headline(TodayTotalCubit c) => switch (c.state) {
        TodayTotalLoaded(:final total) => total,
        TodayTotalLoading() => -1,
      };

  /// Resolves to [cubit]'s current state if it already satisfies [match],
  /// else to the next emitted state that does (avoids missing a past emission).
  Future<S> currentOrNext<S>(
    StateStreamable<S> cubit,
    bool Function(S) match,
  ) async {
    if (match(cubit.state)) return cubit.state;
    return cubit.stream.firstWhere(match);
  }

  /// The latest loaded statistics snapshot (waits if the first query is still
  /// in flight). Used to read the calendar marks after a goal/read step.
  Future<StatisticsLoaded> loadedStats(StatisticsCubit cubit) async =>
      await currentOrNext<StatisticsState>(
        cubit,
        (s) => s is StatisticsLoaded,
      ) as StatisticsLoaded;

  /// The next loaded snapshot whose calendar marks satisfy [match] — the cubit
  /// re-queries on every goal/entry write, so a write is observed by waiting for
  /// the first snapshot whose state reflects it.
  Future<StatisticsLoaded> nextStatsWhere(
    StatisticsCubit cubit,
    bool Function(StatisticsLoaded) match,
  ) async =>
      await currentOrNext<StatisticsState>(
        cubit,
        (s) => s is StatisticsLoaded && match(s),
      ) as StatisticsLoaded;

  /// The tri-state goal mark for civil [day] in the loaded snapshot:
  ///  * the WHOLE map null ⇒ no goal set (no marks anywhere) — returns `null`;
  ///  * `true`  ⇒ ✓ (met);
  ///  * `false` ⇒ ✗ (a past miss);
  ///  * per-day `null` ⇒ neutral (today/future not-yet-met — never ✗).
  bool? markFor(StatisticsLoaded s, DateTime day) =>
      s.metByDate?[civilDate(day)];

  /// The stored pages-read for civil [day] in the snapshot's zero-filled series.
  int pagesOn(StatisticsLoaded s, DateTime day) =>
      s.series.firstWhere((d) => civilDate(d.date) == civilDate(day)).pages;

  // ---------------------------------------------------------------------------

  test(
    'TC-G-E2E-001 (headless) — set goal → log reading → calendar tri-state '
    'marks (✓ / today-neutral / past-✗) → clear goal → marks gone; headline '
    'unaffected throughout; Day/Week/Month nav renders + next clamped; backup '
    'round-trips the goal',
    () async {
      final repo = getIt<BookRepository>();
      final stats = getIt<StatisticsRepository>();
      final todayCubit = getIt<TodayTotalCubit>();

      // ===== Step 1: import a book + seed PAST reading history (chrono) ======
      final importCubit = getIt<ImportCubit>();
      // A large book so the synthetic page indices used below (up to ~125) stay
      // well under totalPages (≈200) and never auto-finish the book.
      final bookPath = await writePicked('dune.fb2', fb2MultiPage(pages: 200));
      await importCubit.importFromPath(bookPath); // full metadata → commits.
      final imp = await currentOrNext<ImportState>(
        importCubit,
        (s) => s is ImportDone,
      ) as ImportDone;
      final bookId = imp.bookId;
      await importCubit.close();

      // Seed two PAST June days CHRONOLOGICALLY (forward in time — never
      // backdated past a later entry, so the import recompute walk stays stable):
      //   06-13: read to endPage 60 → that day's delta = 60 (a big day).
      //   06-14: read to endPage 70 → that day's delta = 10 (a small day).
      now = DateTime(2026, 6, 13, 9);
      final past1 = await repo.updateCurrentPage(bookId, 60, now: now);
      expect(past1.dataOrNull, 60, reason: '06-13 delta 60 - 0');
      now = DateTime(2026, 6, 14, 9);
      final past2 = await repo.updateCurrentPage(bookId, 70, now: now);
      expect(past2.dataOrNull, 10, reason: '06-14 delta 70 - 60');
      // Restore ANCHOR_TODAY so "today" is 06-15 for the headline + stats cubit.
      now = anchor;

      // Headline reads only TODAY (06-15) — nothing read on 06-15 yet → 0.
      final firstTotal = await currentOrNext<TodayTotalState>(
        todayCubit,
        (s) => s is TodayTotalLoaded && s.total == 0,
      ) as TodayTotalLoaded;
      expect(firstTotal.total, 0, reason: 'past seeds are not "today"');

      // ===== Step 2: set a daily goal → marks appear (✓ / ✗ / today-neutral) =
      const target = 50;
      final goalCubit = getIt<GoalCubit>();
      final statsCubit = getIt<StatisticsCubit>();
      expect(statsCubit.period, Period.day, reason: 'opens on the Day view');

      // Before any goal: the Day calendar renders the whole month (zero-filled),
      // with NO marks.
      final noGoalYet = await loadedStats(statsCubit);
      expect(noGoalYet.metByDate, isNull, reason: 'no goal → no marks');
      expect(
        noGoalYet.series.length,
        30,
        reason: 'Day view = the whole anchor month (June, 30 days)',
      );
      expect(pagesOn(noGoalYet, DateTime(2026, 6, 13)), 60);
      expect(pagesOn(noGoalYet, DateTime(2026, 6, 14)), 10);

      await goalCubit.setGoal(target);
      // The goal stream re-emits → the stats cubit re-queries → marks appear.
      final afterGoal = await nextStatsWhere(
        statsCubit,
        (s) => s.metByDate != null,
      );
      expect(
        markFor(afterGoal, DateTime(2026, 6, 13)),
        isTrue,
        reason: 'AC-G4: a past day ≥ target shows ✓',
      );
      expect(
        markFor(afterGoal, DateTime(2026, 6, 14)),
        isFalse,
        reason: 'AC-G4: a past day < target shows ✗ (past-miss)',
      );
      expect(
        markFor(afterGoal, anchor),
        isNull,
        reason: 'today (06-15) not yet met → NEUTRAL, never ✗ (D-GOAL-MET)',
      );
      // A future day in the current month is likewise neutral (never ✗).
      expect(
        markFor(afterGoal, DateTime(2026, 6, 20)),
        isNull,
        reason: 'a future day is neutral, never a miss',
      );
      // Setting the goal touched NO reading data — the headline is unaffected.
      expect(headline(todayCubit), 0, reason: 'AC-G8: goal write ≠ reading');

      // ===== Step 3: log 30 pages today (< 50) → today STILL neutral ========
      // Baseline for 06-15 is 06-14's endPage 70, so endPage 100 → delta 30.
      final to30 = expectLater(
        todayCubit.stream,
        emitsThrough(const TodayTotalLoaded(30)),
      );
      final s3 = await repo.updateCurrentPage(bookId, 100, now: now);
      expect(s3.dataOrNull, 30, reason: 'today delta 100 - 70');
      await to30;
      expect(headline(todayCubit), 30);
      final after30 = await nextStatsWhere(
        statsCubit,
        (s) => pagesOn(s, anchor) == 30,
      );
      expect(
        markFor(after30, anchor),
        isNull,
        reason: 'AC-G4: today below target stays NEUTRAL, never ✗',
      );

      // ===== Step 4: log +25 (55 ≥ 50) → today flips to ✓ live ==============
      // endPage 125 → today delta = 125 - 70 = 55.
      final to55 = expectLater(
        todayCubit.stream,
        emitsThrough(const TodayTotalLoaded(55)),
      );
      final s4 = await repo.updateCurrentPage(bookId, 125, now: now);
      expect(s4.dataOrNull, 55, reason: 'today delta 125 - 70');
      await to55;
      expect(
        headline(todayCubit),
        55,
        reason: 'AC-G8: reading drives headline',
      );
      final after55 = await nextStatsWhere(
        statsCubit,
        (s) => markFor(s, anchor) == true,
      );
      expect(
        markFor(after55, anchor),
        isTrue,
        reason: 'AC-G4: today reaching the target flips the cell to ✓ live',
      );
      // The past marks are unchanged by today's reading.
      expect(markFor(after55, DateTime(2026, 6, 13)), isTrue);
      expect(markFor(after55, DateTime(2026, 6, 14)), isFalse);

      // ===== Step 5: clear the goal → ALL marks gone, counts remain =========
      await goalCubit.clearGoal();
      final afterClear = await nextStatsWhere(
        statsCubit,
        (s) => s.metByDate == null,
      );
      expect(
        afterClear.metByDate,
        isNull,
        reason: 'AC-G2/TC-G-MARK-002: clearing the goal removes ALL marks',
      );
      // The page counts (the calendar still renders) are untouched.
      expect(pagesOn(afterClear, anchor), 55, reason: 'counts remain');
      expect(pagesOn(afterClear, DateTime(2026, 6, 13)), 60);
      expect(
        headline(todayCubit),
        55,
        reason: 'AC-G8: clearing a goal touches no reading data',
      );
      await goalCubit.close();

      // ===== Step 6: Day / Week / Month nav renders; next clamped ===========
      // Day (current month) — next is CLAMPED at the present (D-FUTURE).
      expect(statsCubit.period, Period.day);
      expect(
        statsCubit.canGoNext,
        isFalse,
        reason: 'D-FUTURE: already on the current month → next disabled',
      );
      final dayView = await loadedStats(statsCubit);
      expect(dayView.monthGrid.length % 7, 0, reason: 'whole Mon–Sun rows');
      expect(
        dayView.monthGrid.where((c) => !c.isBlank).length,
        30,
        reason: 'June has 30 day cells',
      );
      expect(dayView.canGoNext, isFalse);

      // Week = a ~3-month window of weeks.
      statsCubit.setPeriod(Period.week);
      final weekView = await nextStatsWhere(
        statsCubit,
        (s) => s.period == Period.week,
      );
      expect(weekView.weekRows, isNotEmpty, reason: 'AC-G5: week rows render');
      expect(
        weekView.canGoNext,
        isFalse,
        reason: 'AC-G5: next clamped at the present window',
      );

      // Month = 12 months ending the current month.
      statsCubit.setPeriod(Period.month);
      final monthView = await nextStatsWhere(
        statsCubit,
        (s) => s.period == Period.month,
      );
      expect(
        monthView.monthRows.length,
        12,
        reason: 'AC-G6: rolling 12 months',
      );
      expect(
        monthView.canGoNext,
        isFalse,
        reason: 'AC-G6: next clamped at the present',
      );

      // prev() pages back; next() returns to the present; a 2nd next() clamps.
      statsCubit.prev();
      await nextStatsWhere(statsCubit, (s) => s.canGoNext);
      expect(
        statsCubit.canGoNext,
        isTrue,
        reason: 'paged into the past → next now allowed',
      );
      statsCubit.next();
      await nextStatsWhere(statsCubit, (s) => !s.canGoNext);
      expect(
        statsCubit.canGoNext,
        isFalse,
        reason: 'D-FUTURE: back at the present window → next clamped again',
      );
      // Back to Day for the remaining steps.
      statsCubit.setPeriod(Period.day);
      await nextStatsWhere(statsCubit, (s) => s.period == Period.day);
      await statsCubit.close();

      // ===== Step 7: backup round-trip preserves the goal + derived marks ===
      // Re-set the goal so there is a Goals row to round-trip.
      final setAgain = await stats.setDailyGoal(target);
      expect(setAgain.isSuccess, isTrue);
      expect(
        (await stats.watchDailyGoal().first)?.targetPages,
        target,
        reason: 'goal persisted before export',
      );

      final service = getIt<BackupService>();
      final zip = await service.exportToBytes();
      // Import (wipe + restore + recompute) over the same DB.
      await service.importFromBytes(zip);

      // The Goals row survives the generic snapshot round-trip (AC-G9 /
      // TC-G-BACKUP-001).
      final restoredGoal = await stats.watchDailyGoal().first;
      expect(restoredGoal, isNotNull, reason: 'AC-G9: Goals row round-trips');
      expect(restoredGoal!.targetPages, target);
      expect(restoredGoal.period, Goal.dailyPeriod);

      // Re-derive the calendar marks from the RECOMPUTED reading: the entries
      // were logged monotonically by date (60 → 70 → 125), so recompute is
      // identity (06-13: 60, 06-14: 10, 06-15: 55) and the marks are unchanged.
      final marks = await stats.goalMetByDate(Period.day, anchor: anchor);
      GoalDayMark markOn(DateTime d) =>
          marks.firstWhere((m) => civilDate(m.date) == civilDate(d));
      expect(markOn(anchor).pages, 55, reason: 'today recomputes to 55');
      expect(markOn(anchor).met, isTrue, reason: 'today 55 ≥ 50 → met');
      expect(markOn(DateTime(2026, 6, 13)).pages, 60);
      expect(markOn(DateTime(2026, 6, 13)).met, isTrue, reason: '60 ≥ 50');
      expect(markOn(DateTime(2026, 6, 14)).pages, 10);
      expect(markOn(DateTime(2026, 6, 14)).met, isFalse, reason: '10 < 50');
      expect(markOn(DateTime(2026, 6, 10)).met, isFalse, reason: '0 < 50');

      // The headline is unchanged across the round-trip (reading recomputed,
      // not goal-driven) — 06-15 still totals 55.
      expect(
        await stats.watchTodayTotal(now).first,
        55,
        reason: 'AC-G8: backup recomputes reading; headline unchanged',
      );

      await todayCubit.close();
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}

/// A deterministic uuid sequence (`uuid-0001`, `uuid-0002`, …) for assertable
/// import ids — mirrors `test/helpers/fake_id_generator.dart` but local so the
/// e2e file is self-contained (same pattern as the FB2 golden flow).
class _SequenceIds {
  int _n = 0;
  String next() => 'uuid-${(++_n).toString().padLeft(4, '0')}';
  void reset() => _n = 0;
}
