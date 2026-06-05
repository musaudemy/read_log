// =============================================================================
// Headless habit golden flow — runnable NOW via `flutter test` (no emulator).
// TC-HINT-001 (test-specs §12) — covers ACH-01, 03, 04, 05, 06, 12, 13, 14.
// =============================================================================
//
// The habit companion to `test/e2e/golden_flow_test.dart`. It drives the REAL
// production DI graph (`registerDatabaseDependencies`) over a REAL in-memory
// Drift database — the real `HabitRepositoryImpl`, `HabitsCubit`,
// `HabitDetailCubit`, the unchanged `BookRepository.updateCurrentPage` engine
// call for page logging (sp-r5: the manual page editor was removed — AC-R6), the
// real `ProgressEngine.currentStreak` + `HabitEngine.isMet` math, the real
// `BackupService`, and the real reactive `.watch()` streams the screens bind to
// — through the exact parent-mandated habit script:
//
//   create a COUNT habit (target 50)
//     → habit grid all ✗, current streak 0                          (ACH-01/03)
//   add book #1 (Dune), log 30 pages today (< 50)
//     → today cell NEUTRAL (not-yet-met, never red ✗), streak 0     (ACH-04/13/14)
//   log +25 more on book #1 (55 total today, ≥ 50)
//     → today flips to ✓, current streak 1 (live re-emit)           (ACH-12/04)
//   open the detail cubit
//     → default 21-day grid, today ✓, currentStreak 1, bestStreak ≥1 (ACH-05)
//   add book #2 (Sapiens), log 10 pages today (global total 65)
//     → habit STAYS ✓ — a 2nd book's pages count toward the SAME
//       global habit                                                 (ACH-06)
//   relaunch (export → open a fresh on-disk DB → import → close → re-open)
//     → the habit + its derived grid (today ✓) + streak persist      (ACH-12 persist)
//
// WHY drive the cubits/repos directly instead of pumping `ReadLogApp` in
// `testWidgets`: the same documented reason as `golden_flow_test.dart` —
// mounting a REAL Drift database inside `testWidgets` HANGS the runner
// (FakeAsync never advances Drift's background query-completion; the in-memory
// DB keeps the isolate alive and leaks pending Material housekeeping Timers).
// Driving the SAME cubits/repos the widgets bind to, in a plain `test()` on the
// real event loop, awaiting the cubit STREAMS (never polling `.state`, which
// starves Drift's notification microtasks), exercises the real end-to-end
// behaviour deterministically. The widgets that render these states
// (`HabitTile`, `HabitHistoryGrid`, the day cells) are proven over these cubits
// by the §9 widget suite, so the headline habit behaviour is fully proven here.
//
// STUBBED BOUNDARY (documented): the `ReminderScheduler` is registered as a
// `NoopReminderScheduler` (reminders are device-tested — test-specs §11.4); the
// `TodayTotalCubit`/habit-cubit midnight rollover uses the inert
// `noopMidnightScheduler` so no real Timer is armed. Habit *derivation* — the
// focus of this flow — is fully real. Step "relaunch" persistence uses a real
// temp FILE + two cold starts (an in-memory DB can't survive its own close),
// reusing the persistence pattern from `golden_flow_test.dart`.
// =============================================================================
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/book_dao.dart';
import 'package:read_log/core/di/locator.dart';
import 'package:read_log/core/notifications/reminder_scheduler.dart';
import 'package:read_log/core/utils/date_range.dart';
import 'package:read_log/features/backup/data/backup_service.dart';
import 'package:read_log/features/books/domain/book_repository.dart';
import 'package:read_log/features/habits/domain/habit.dart';
import 'package:read_log/features/habits/domain/habit_repository.dart';
import 'package:read_log/features/habits/presentation/cubit/habit_detail_cubit.dart';
import 'package:read_log/features/habits/presentation/cubit/habits_cubit.dart';

import '../helpers/db_harness.dart';
import '../helpers/noop_scheduler.dart';

void main() {
  // HabitsCubit/HabitDetailCubit register a WidgetsBindingObserver in their
  // constructors (the production locator uses observeLifecycle: true), so the
  // test binding must be initialized even for these plain `test()`s.
  TestWidgetsFlutterBinding.ensureInitialized();

  // The parent-mandated fixed clock — the SAME instant before and after the
  // "relaunch" so "today" matches (test-specs §12 note). Monday 2026-06-15.
  final fixedNow = DateTime(2026, 6, 15, 9);
  DateTime clock() => fixedNow;

  // Parent-mandated count target (verbatim, §12) + two books that start at 0 so
  // setPage(N) ≡ "N pages read today".
  const habitTarget = 50;
  const duneTotal = 412; // Dune / Frank Herbert
  const sapiensTotal = 443; // Sapiens / Yuval Noah Harari

  /// A one-day [DateRange] over [day]'s civil date — the today-only grid window
  /// used to read the single "is the habit met today" cell.
  DateRange todayOnly(DateTime day) {
    final start = DateRange.startOfDay(day);
    return DateRange(start, start);
  }

  late AppDatabase db;

  /// Registers the REAL production DI graph over [database] with the fixed clock,
  /// an inert midnight scheduler (no real Timer armed), and a noop reminder
  /// scheduler (no plugin/timezone channel). Mirrors how `main.dart` wires the
  /// app, only with the clock/DB/seams injected (identical to the MVP golden
  /// flow's `wireApp`).
  void wireApp(AppDatabase database) {
    registerDatabaseDependencies(
      database,
      clock: clock,
      todayTotalScheduler: noopMidnightScheduler,
      reminderScheduler: const NoopReminderScheduler(),
    );
  }

  setUp(() async {
    // The persistence step opens a second on-disk AppDatabase alongside the
    // harness one; they use distinct executors, so Drift's "multiple databases"
    // warning is a false positive here (mirrors db_harness.dart / golden flow).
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
  // Helpers that read the REAL cubits/repos the way the UI does.
  // ---------------------------------------------------------------------------

  // sp-r5 retarget: the manual `ProgressUpdateCubit` / `repo.addBook` write
  // surface was removed (AC-R6). Page logging now drives the unchanged engine
  // call `BookRepository.updateCurrentPage(...)` directly — the same call the
  // reader exit drives (sp-r6/r7) — and books are seeded via the DAO insert path
  // (import/restore-only, not a manual UI surface). Habit *derivation* (the
  // focus of this flow) is unchanged.

  /// A snapshot of the habit's DERIVED state for the relaunch equality compare:
  /// the habit identity + today's met flag + the current streak (the visible
  /// habit state, both derived from the recomputed `ReadingEntries`, not
  /// stored).
  Future<Map<String, Object?>> habitSnapshot(
    HabitRepository habitRepo,
    DateTime now,
  ) async {
    final habit = (await habitRepo.watchActiveHabits().first).single;
    final todayGrid = await habitRepo.watchHistory(habit, todayOnly(now)).first;
    final streak = await habitRepo.watchCurrentStreak(habit).first;
    return {
      'name': habit.name,
      'targetPages': habit.targetPages,
      'todayMet': todayGrid.single.met,
      'currentStreak': streak,
    };
  }

  test(
    'TC-HINT-001 (headless) — count habit derives ✗→✓ from real reading: '
    'streak 0→1, today-neutral tri-state, multi-book global total, persists',
    () async {
      final habitRepo = getIt<HabitRepository>();
      final bookRepo = getIt<BookRepository>();

      // ---- Step a: create a COUNT habit (target 50) -----------------------
      // Created with NO reading yet → its derived grid is all ✗ and the current
      // streak is 0 (ACH-01/03). The habit definition is the only thing stored;
      // every ✓/✗ is derived from the (currently empty) reading data.
      final habitId = (await habitRepo.addHabit(
        name: 'Read 50 pages a day',
        type: HabitType.count,
        targetPages: habitTarget,
        now: fixedNow,
      ))
          .dataOrNull;
      expect(
        habitId,
        isNotNull,
        reason: 'ACH-01: a valid count habit is added',
      );
      final habit = (await habitRepo.getHabit(habitId!))!;
      expect(habit.type, HabitType.count);
      expect(habit.targetPages, habitTarget);

      // The Habits tab lists it (ACH-03). Wait for the first COMPLETE Loaded
      // (the cubit merges the habits stream + the shared per-day-totals stream,
      // so the first emission carries both — never a half-populated row).
      final habitsCubit = getIt<HabitsCubit>();
      final firstRow = await habitsCubit.stream.firstWhere(
        (s) => s is HabitsLoaded && s.items.any((i) => i.habit.id == habitId),
      ) as HabitsLoaded;
      final created = firstRow.items.single;
      expect(created.habit.id, habitId);
      // No reading anywhere yet → recent run is all ✗ and the streak is 0.
      expect(created.todayMet, isFalse, reason: 'nothing read → today not met');
      expect(created.streak, 0, reason: 'ACH-03/13: no met-days → streak 0');
      expect(
        created.recent.where((d) => d.met),
        isEmpty,
        reason: 'every recent cell is ✗ before any reading',
      );

      // ---- Step b: add book #1 (Dune), log 30 pages today (< 50) -----------
      // 30 < target 50 → the habit is NOT met today, and the current streak
      // stays 0 (the day is not met — the headline ACH-13 guarantee: a "≥50
      // pages" habit must NOT count a 30-page day, which feeding raw entry-dates
      // would wrongly do). This is the count-streak-from-met-days contract.
      final dune = await seedBook(
        getIt<BookDao>(),
        title: 'Dune',
        author: 'Frank Herbert',
        totalPages: duneTotal,
        startPage: 0,
        createdAt: fixedNow,
      );
      await bookRepo.updateCurrentPage(dune, 30, now: fixedNow);

      // Await the row reflecting 30 pages logged but still NOT met (✗): the
      // nudge says 20 pages to go (50 − 30).
      final afterUnder = await habitsCubit.stream.firstWhere(
        (s) =>
            s is HabitsLoaded &&
            s.items.isNotEmpty &&
            s.items.first.pagesToGoToday == habitTarget - 30,
      ) as HabitsLoaded;
      final underRow = afterUnder.items.single;
      expect(underRow.todayMet, isFalse, reason: 'ACH-04: 30 < 50 → not met');
      expect(underRow.streak, 0, reason: 'ACH-13: under-target day ⇒ streak 0');
      expect(
        underRow.pagesToGoToday,
        habitTarget - 30,
        reason: 'the "pages to go today" nudge = 50 − 30 = 20',
      );

      // ---- Step c: today-not-yet-met → NEUTRAL, not ✗ (tri-state, ACH-14) --
      // The today cell is the newest cell in the recent run; with met == false
      // AND isToday == true it must render NEUTRAL (never a red ✗). The today
      // cell + the streak derive from the SAME met(today) == false boolean.
      final todayCell = underRow.recent.first;
      expect(todayCell.isToday, isTrue, reason: 'newest recent cell is today');
      expect(
        todayCell.met,
        isFalse,
        reason: 'ACH-14: today is not-yet-met (neutral), the same boolean the '
            'streak (0) is derived from — they can never disagree',
      );

      // ---- Step d: log +25 more on book #1 (55 total) → ✓, streak 1 -------
      // 55 ≥ 50 → today flips ✗→✓ and the current streak becomes 1, proving the
      // grid + streak ride the same live Drift `.watch()` stream (ACH-12).
      await bookRepo.updateCurrentPage(dune, 55, now: fixedNow);
      final metState = await habitsCubit.stream.firstWhere(
        (s) =>
            s is HabitsLoaded && s.items.isNotEmpty && s.items.first.todayMet,
      ) as HabitsLoaded;
      final metRow = metState.items.single;
      expect(metRow.todayMet, isTrue, reason: 'ACH-04: 55 ≥ 50 → met today');
      expect(metRow.streak, 1, reason: 'ACH-12/13: met today → streak 1');
      expect(metRow.recent.first.met, isTrue, reason: 'today cell is now ✓');
      expect(metRow.pagesToGoToday, 0, reason: 'met ⇒ no pages-to-go nudge');

      // ---- Step e: open the detail cubit → 21-day grid, today ✓, streaks ---
      // The detail cubit merges three independent async sources (watchHabit,
      // watchHistory, watchCurrentStreak) plus a one-shot bestStreak future, so
      // the current streak and the best streak settle on (possibly) different
      // emissions. Await the SETTLED snapshot where BOTH have arrived (today met
      // ⇒ current 1 AND best ≥ 1) rather than the first that merely has current
      // ≥ 1 (whose bestStreak future may not have resolved yet).
      final detailCubit = getIt<HabitDetailCubit>(param1: habit);
      final detail = await detailCubit.stream.firstWhere(
        (s) =>
            s is HabitDetailLoaded && s.currentStreak >= 1 && s.bestStreak >= 1,
      ) as HabitDetailLoaded;
      expect(
        detail.range,
        HabitRange.threeWeeks,
        reason: 'ACH-05: default detail window is 3 weeks',
      );
      expect(detail.grid, hasLength(21), reason: 'ACH-05: 21-day grid');
      // The grid is ascending; the last cell is today and it is ✓.
      final detailToday = detail.grid.last;
      expect(detailToday.isToday, isTrue);
      expect(detailToday.met, isTrue, reason: 'today ✓ on the detail grid');
      expect(detail.currentStreak, 1, reason: 'ACH-05: current streak 1');
      expect(
        detail.bestStreak,
        greaterThanOrEqualTo(1),
        reason: 'ACH-05: best streak ≥ 1 once a day is met',
      );

      // ---- Step f: add book #2 (Sapiens), log 10 today → STAYS ✓ (ACH-06) -
      // Global today total becomes 55 + 10 = 65 (still ≥ 50). The habit reads
      // the SUM across ALL books, so a 2nd simultaneous book's pages count
      // toward the SAME global habit — the habit stays met.
      final sapiens = await seedBook(
        getIt<BookDao>(),
        title: 'Sapiens',
        author: 'Yuval Noah Harari',
        totalPages: sapiensTotal,
        startPage: 0,
        createdAt: fixedNow,
      );
      await bookRepo.updateCurrentPage(sapiens, 10, now: fixedNow);

      // The global per-day total the habit sees is now 65 (proves both books are
      // summed): the today cell stays ✓ and the streak stays 1 across the two
      // books.
      final globalTodayGrid =
          await habitRepo.watchHistory(habit, todayOnly(fixedNow)).first;
      expect(
        globalTodayGrid.single.met,
        isTrue,
        reason: 'ACH-06: 55 (Dune) + 10 (Sapiens) = 65 ≥ 50 → still met',
      );
      final streakAfterTwoBooks =
          await habitRepo.watchCurrentStreak(habit).first;
      expect(
        streakAfterTwoBooks,
        1,
        reason: 'ACH-06: a 2nd book keeps the global total ≥ 50 → still ✓',
      );

      // Snapshot the derived habit state we will compare across the relaunch.
      final before = await habitSnapshot(habitRepo, fixedNow);
      expect(before['todayMet'], isTrue);
      expect(before['currentStreak'], 1);

      // Export via the real BackupService (the persistence logic the Settings
      // export button forwards to) before tearing the cubits down — backup v3
      // returns the `.zip` bytes.
      final exportedZip = await getIt<BackupService>().exportToBytes();

      await habitsCubit.close();
      await detailCubit.close();

      // ---- Step g: relaunch → habit + derived grid + streak persist -------
      // Persistence across a real restart needs an on-disk store (an in-memory
      // DB can't survive its own close), so open a brand-new AppDatabase on a
      // real temp FILE → wire a fresh DI graph (as a cold start would) → import
      // → CLOSE → RE-OPEN the file, then re-derive the habit's grid + streak and
      // assert they are identical.
      final tempDir =
          await Directory.systemTemp.createTemp('readlog_habit_persist');
      final dbFile = File(p.join(tempDir.path, 'read_log.sqlite'));
      try {
        // Cold start #1: open the file, wire DI, restore the backup.
        await getIt.reset();
        final diskDb1 = await AppDatabase.openFile(dbFile);
        wireApp(diskDb1);
        await getIt<BackupService>().importFromBytes(exportedZip);
        final persistedHabit =
            (await getIt<HabitRepository>().watchActiveHabits().first).single;
        final persistedBefore =
            await habitSnapshot(getIt<HabitRepository>(), fixedNow);
        await getIt.reset();
        await diskDb1.close(); // <-- the "kill"

        // Cold start #2: re-open the SAME file fresh (the "relaunch").
        final diskDb2 = await AppDatabase.openFile(dbFile);
        wireApp(diskDb2);
        final persistedAfter =
            await habitSnapshot(getIt<HabitRepository>(), fixedNow);

        // The habit definition survived, and so did everything DERIVED from the
        // reading data: the today ✓ cell and the current streak.
        expect(persistedHabit.name, 'Read 50 pages a day');
        expect(persistedHabit.targetPages, habitTarget);
        expect(
          persistedAfter,
          persistedBefore,
          reason: 'ACH-12 persist: derived grid + streak survive a restart',
        );
        expect(
          persistedAfter,
          before,
          reason: 'persisted derived state == the pre-relaunch state '
              '(today ✓, streak 1)',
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
