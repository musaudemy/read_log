// HabitRepositoryImpl specs (test-specs §5): the SP-H1 CRUD/watch + row<->domain
// mapping AND the SP-H2 derived grid/streak read-paths (the CRITICAL
// count-streak-from-met-days gate). Real in-memory Drift; injected fixed clock.
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/book_dao.dart';
import 'package:read_log/core/database/daos/habit_dao.dart';
import 'package:read_log/core/database/daos/reading_entry_dao.dart';
import 'package:read_log/core/utils/date_range.dart';
import 'package:read_log/core/utils/date_x.dart';
import 'package:read_log/core/utils/failures.dart';
import 'package:read_log/features/habits/data/habit_repository_impl.dart';
import 'package:read_log/features/habits/domain/habit.dart';
import 'package:read_log/features/habits/domain/habit_day.dart';

import '../../../helpers/db_harness.dart';

void main() {
  late AppDatabase db;
  late HabitRepositoryImpl repo;

  // Local DateTime (not .utc): Drift's default datetime storage reads instants
  // back in local time, so a local seed round-trips to an equal DateTime.
  final now = DateTime(2026, 6, 15);

  setUp(() {
    db = newTestDatabase();
    repo = HabitRepositoryImpl(
      db.habitDao,
      db.readingEntryDao,
      clock: () => now,
    );
  });

  tearDown(() => db.close());

  group('addHabit + mapping', () {
    test('count habit maps row -> domain with the count type + target',
        () async {
      final result = await repo.addHabit(
        name: 'Read 50 pages a day',
        type: HabitType.count,
        targetPages: 50,
        now: now,
      );
      expect(result.isSuccess, isTrue);

      final habit = await repo.getHabit(result.dataOrNull!);
      expect(habit, isNotNull);
      expect(habit!.name, 'Read 50 pages a day');
      expect(habit.type, HabitType.count);
      expect(habit.targetPages, 50);
      expect(habit.isCount, isTrue);
      expect(habit.createdAt, now);
      expect(habit.categoryId, isNull);
    });

    test('yes/no habit stores null target (TC-HREPO mapping)', () async {
      final result = await repo.addHabit(
        name: 'Read every day',
        type: HabitType.yesno,
        // Even if a stray target is passed, yes/no normalizes it to null.
        targetPages: 99,
        now: now,
      );
      final habit = await repo.getHabit(result.dataOrNull!);
      expect(habit!.type, HabitType.yesno);
      expect(habit.targetPages, isNull);
    });

    test('persisted token is the canonical HabitType.toStorage()', () async {
      final yes = await repo.addHabit(
        name: 'Read every day',
        type: HabitType.yesno,
        now: now,
      );
      final cnt = await repo.addHabit(
        name: 'Read 20 a day',
        type: HabitType.count,
        targetPages: 20,
        now: now,
      );
      final yesRow = await db.habitDao.getById(yes.dataOrNull!);
      final cntRow = await db.habitDao.getById(cnt.dataOrNull!);
      expect(yesRow!.type, 'yesno');
      expect(cntRow!.type, 'count');
    });

    test('appends with an increasing sortOrder', () async {
      final a = await repo.addHabit(name: 'A', type: HabitType.yesno, now: now);
      final b = await repo.addHabit(name: 'B', type: HabitType.yesno, now: now);
      final rowA = await db.habitDao.getById(a.dataOrNull!);
      final rowB = await db.habitDao.getById(b.dataOrNull!);
      expect(rowA!.sortOrder, 0);
      expect(rowB!.sortOrder, 1);
    });

    test('count without a valid target -> ValidationFailure, no insert',
        () async {
      final r1 = await repo.addHabit(
        name: 'X',
        type: HabitType.count,
        targetPages: null,
        now: now,
      );
      final r2 = await repo.addHabit(
        name: 'X',
        type: HabitType.count,
        targetPages: 0,
        now: now,
      );
      expect(r1.failureOrNull, isA<ValidationFailure>());
      expect(r2.failureOrNull, isA<ValidationFailure>());
      expect(await db.habitDao.watchAllHabits().first, isEmpty);
    });

    test('empty name -> ValidationFailure, no insert', () async {
      final r =
          await repo.addHabit(name: '   ', type: HabitType.yesno, now: now);
      expect(r.failureOrNull, isA<ValidationFailure>());
      expect((r.failureOrNull! as ValidationFailure).field, 'name');
      expect(await db.habitDao.watchAllHabits().first, isEmpty);
    });
  });

  group('updateHabit', () {
    test('switching count -> yes/no clears the stale target', () async {
      final added = await repo.addHabit(
        name: 'Read 50 a day',
        type: HabitType.count,
        targetPages: 50,
        now: now,
      );
      final habit = (await repo.getHabit(added.dataOrNull!))!;

      final updated = habit.copyWith(type: HabitType.yesno);
      final result = await repo.updateHabit(updated);
      expect(result.isSuccess, isTrue);

      final reread = await repo.getHabit(habit.id);
      expect(reread!.type, HabitType.yesno);
      expect(reread.targetPages, isNull);
    });

    test('invalid edit -> ValidationFailure, row unchanged', () async {
      final added = await repo.addHabit(
        name: 'Read 50 a day',
        type: HabitType.count,
        targetPages: 50,
        now: now,
      );
      final habit = (await repo.getHabit(added.dataOrNull!))!;

      final bad = habit.copyWith(targetPages: 0);
      final result = await repo.updateHabit(bad);
      expect(result.failureOrNull, isA<ValidationFailure>());

      final reread = await repo.getHabit(habit.id);
      expect(reread!.targetPages, 50); // untouched
    });
  });

  group('archive / unarchive / delete + watch', () {
    test('archive hides from watchActiveHabits, kept in watchAllHabits',
        () async {
      final added = await repo.addHabit(
        name: 'Read every day',
        type: HabitType.yesno,
        now: now,
      );
      final id = added.dataOrNull!;
      final at = DateTime(2026, 6, 16);

      final result = await repo.archiveHabit(id, at: at);
      expect(result.isSuccess, isTrue);

      expect(await repo.watchActiveHabits().first, isEmpty);
      final all = await repo.watchAllHabits().first;
      expect(all.single.archivedAt, at);
      expect(all.single.isArchived, isTrue);

      await repo.unarchiveHabit(id);
      final active = await repo.watchActiveHabits().first;
      expect(active.single.id, id);
      expect(active.single.isArchived, isFalse);
    });

    test('delete removes the habit', () async {
      final added = await repo.addHabit(
        name: 'Read every day',
        type: HabitType.yesno,
        now: now,
      );
      await repo.deleteHabit(added.dataOrNull!);
      expect(await repo.watchAllHabits().first, isEmpty);
    });

    test('watchHabit emits null for a missing id', () async {
      expect(await repo.watchHabit(999).first, isNull);
    });
  });

  // ===========================================================================
  // SP-H2 derived read-paths: watchHistory grid + current/best streak.
  // ===========================================================================

  group('SP-H2 read-paths (watchHistory / streak)', () {
    late BookDao bookDao;
    late HabitDao habitDao;
    late ReadingEntryDao entryDao;
    late int bookId;

    // Default injected "today": 2026-06-15 (Monday) 09:00 (test-specs §1.3).
    final today = DateTime(2026, 6, 15, 9);

    // 21-day window ending today: 2026-05-26 .. 2026-06-15.
    DateRange last21() {
      final end = DateRange.startOfDay(today);
      final start = DateTime(end.year, end.month, end.day - 20);
      return DateRange(start, end);
    }

    setUp(() async {
      bookDao = db.bookDao;
      habitDao = db.habitDao;
      entryDao = db.readingEntryDao;
      // Re-create the repo anchored on the §1.3 clock (09:00 vs the CRUD now).
      repo = HabitRepositoryImpl(habitDao, entryDao, clock: () => today);
      bookId = await seedBook(bookDao, title: 'Dune', totalPages: 412);
    });

    // One day's reading via the real upsert path; `endPage` keeps same-book
    // days monotonic, `pages` is the day delta the grid sees.
    Future<void> seedReading(
      String isoDate,
      int endPage,
      int pages, {
      int? book,
    }) =>
        entryDao.upsertForDay(
          bookId: book ?? bookId,
          isoDate: isoDate,
          endPage: endPage,
          pagesRead: pages,
          updatedAt: today,
        );

    Future<int> insertHabit({
      required HabitType type,
      int? target,
      DateTime? archivedAt,
    }) =>
        seedHabit(
          habitDao,
          name: type == HabitType.count ? 'Read $target a day' : 'Read daily',
          type: type.toStorage(),
          targetPages: target,
          createdAt: DateTime(2026, 1, 1),
          archivedAt: archivedAt,
        );

    Future<Habit> habitById(int id) async => (await repo.getHabit(id))!;
    Map<String, HabitDay> byIso(List<HabitDay> grid) =>
        {for (final d in grid) d.date.civilDate: d};

    test('TC-HREPO-010 yes/no grid: 21 days, no gaps, met iff total > 0',
        () async {
      final id = await insertHabit(type: HabitType.yesno);
      await seedReading('2026-06-13', 30, 30);
      // 06-14 has no entry → total 0 → ✗.
      await seedReading('2026-06-15', 42, 12); // today, read → ✓

      final grid = await repo.watchHistory(await habitById(id), last21()).first;
      expect(grid.length, 21);
      expect(grid.first.date.civilDate, '2026-05-26'); // ascending
      expect(grid.last.date.civilDate, '2026-06-15');
      final m = byIso(grid);
      expect(m['2026-06-13']!.met, isTrue);
      expect(m['2026-06-14']!.met, isFalse);
      expect(m['2026-06-15']!.met, isTrue);
      expect(m['2026-05-29']!.met, isFalse); // a gap day is a miss
    });

    test('TC-HREPO-011 count target 50: boundary target vs target−1', () async {
      final id = await insertHabit(type: HabitType.count, target: 50);
      await seedReading('2026-06-13', 50, 50); // exactly target → ✓
      await seedReading('2026-06-14', 99, 49); // target−1 → ✗
      final m = byIso(
        await repo.watchHistory(await habitById(id), last21()).first,
      );
      expect(m['2026-06-13']!.met, isTrue);
      expect(m['2026-06-14']!.met, isFalse);
    });

    test('TC-HREPO-012 zero-fill: every gap day present as a miss', () async {
      final id = await insertHabit(type: HabitType.count, target: 50);
      final grid = await repo.watchHistory(await habitById(id), last21()).first;
      expect(grid.length, 21);
      expect(grid.every((d) => d.met == false), isTrue);
    });

    test(
        'TC-HREPO-013 CRITICAL — count target 50, 10 pages/day x5 → grid all ✗ '
        'AND streak == 0 (met-dates, NOT distinctEntryDates)', () async {
      final id = await insertHabit(type: HabitType.count, target: 50);
      // 06-11..06-15: dayTotal 10 each — never reaches 50.
      var end = 0;
      for (final day in ['11', '12', '13', '14', '15']) {
        end += 10;
        await seedReading('2026-06-$day', end, 10);
      }

      final habit = await habitById(id);
      final m = byIso(await repo.watchHistory(habit, last21()).first);
      for (final day in ['11', '12', '13', '14', '15']) {
        expect(m['2026-06-$day']!.met, isFalse, reason: '06-$day must be ✗');
      }
      // The crux: streak is 0 because metDates is empty. Feeding
      // distinctEntryDates (the anti-pattern) would wrongly give 5.
      expect(await repo.watchCurrentStreak(habit).first, 0);
      expect(await repo.bestStreak(habit), 0);
    });

    test(
        'TC-HREPO-014 today under target → neutral (not ✗) + streak counts the '
        'prior run', () async {
      final id = await insertHabit(type: HabitType.count, target: 50);
      await seedReading('2026-06-13', 60, 60); // ✓
      await seedReading('2026-06-14', 115, 55); // ✓
      await seedReading('2026-06-15', 135, 20); // today, < 50 → not yet met

      final habit = await habitById(id);
      final m = byIso(await repo.watchHistory(habit, last21()).first);

      final todayCell = m['2026-06-15']!;
      expect(todayCell.met, isFalse, reason: '20 < 50 → not met');
      expect(todayCell.isToday, isTrue, reason: 'today → neutral, never ✗');
      expect(m['2026-06-13']!.isToday, isFalse); // prior days not flagged

      // currentStreak counts the 06-13/06-14 run ending yesterday; same
      // met(today)==false the cell uses.
      expect(await repo.watchCurrentStreak(habit).first, 2);
    });

    test('TC-HREPO-015 today met → ✓ and the streak extends to include today',
        () async {
      final id = await insertHabit(type: HabitType.count, target: 50);
      await seedReading('2026-06-13', 60, 60);
      await seedReading('2026-06-14', 115, 55);
      await seedReading('2026-06-15', 185, 70); // today ✓

      final habit = await habitById(id);
      final m = byIso(await repo.watchHistory(habit, last21()).first);
      expect(m['2026-06-15']!.met, isTrue);
      expect(m['2026-06-15']!.isToday, isTrue);
      expect(await repo.watchCurrentStreak(habit).first, 3);
    });

    test('TC-HREPO-016 range spanning month boundary maps to the right dates',
        () async {
      final id = await insertHabit(type: HabitType.count, target: 50);
      await seedReading('2026-05-30', 50, 50); // ✓ (May)
      await seedReading('2026-06-01', 110, 60); // ✓ (June)
      final m = byIso(
        await repo.watchHistory(await habitById(id), last21()).first,
      );
      expect(m['2026-05-30']!.met, isTrue);
      expect(m['2026-05-31']!.met, isFalse);
      expect(m['2026-06-01']!.met, isTrue);
    });

    test('TC-HREPO-017 yes/no streak: met-days == entry-days → 5', () async {
      final id = await insertHabit(type: HabitType.yesno);
      var end = 0;
      for (final day in ['11', '12', '13', '14', '15']) {
        end += 5;
        await seedReading('2026-06-$day', end, 5);
      }
      expect(await repo.watchCurrentStreak(await habitById(id)).first, 5);
    });

    test('exactly one cell is flagged isToday (today); the rest are false',
        () async {
      final id = await insertHabit(type: HabitType.yesno);
      final grid = await repo.watchHistory(await habitById(id), last21()).first;
      final todays = grid.where((d) => d.isToday).toList();
      expect(todays, hasLength(1));
      expect(todays.single.date.civilDate, '2026-06-15');
    });

    test('TC-HREPO-020 multi-book global: both books sum into the day total',
        () async {
      final id = await insertHabit(type: HabitType.count, target: 50);
      final sapiens =
          await seedBook(bookDao, title: 'Sapiens', totalPages: 443);
      await seedReading('2026-06-15', 30, 30); // Dune +30
      await seedReading('2026-06-15', 25, 25, book: sapiens); // Sapiens +25
      final m = byIso(
        await repo.watchHistory(await habitById(id), last21()).first,
      );
      expect(m['2026-06-15']!.met, isTrue); // 55 ≥ 50
    });

    test('TC-HREPO-030 live update after a page write (grid + streak re-emit)',
        () async {
      final id = await insertHabit(type: HabitType.count, target: 50);
      await seedReading('2026-06-15', 30, 30); // today ✗ (30 < 50)
      final habit = await habitById(id);

      // Capture the first two emissions of each stream (initial + post-write).
      final historyF = repo.watchHistory(habit, last21()).take(2).toList();
      final streakF = repo.watchCurrentStreak(habit).take(2).toList();

      await Future<void>.delayed(Duration.zero); // let initial settle
      await seedReading('2026-06-15', 55, 55); // +25 → 55 ≥ 50

      final grids = await historyF;
      final streaks = await streakF;
      expect(byIso(grids.first)['2026-06-15']!.met, isFalse); // before
      expect(byIso(grids.last)['2026-06-15']!.met, isTrue); // after ✗→✓
      expect(streaks.first, 0); // before
      expect(streaks.last, 1); // after — today now counts
    });

    test('TC-HREPO-031 bestStreak across history → longest met-run', () async {
      final id = await insertHabit(type: HabitType.count, target: 50);
      for (final day in ['08', '09', '10']) {
        await seedReading('2026-06-$day', 9999, 60);
      }
      await seedReading('2026-06-14', 99999, 60); // gap 11..13
      expect(await repo.bestStreak(await habitById(id)), 3);
    });

    test('TC-HREPO-032 mid-history target change re-evaluates the grid',
        () async {
      final id = await insertHabit(type: HabitType.count, target: 20);
      await seedReading('2026-06-13', 30, 30);
      await seedReading('2026-06-14', 60, 30);

      final low = await habitById(id); // target 20 → both met
      expect(await repo.bestStreak(low), 2);

      // Raise target to 50 → the SAME past days now miss (history reflects the
      // CURRENT goal — no per-day snapshot).
      await repo.updateHabit(low.copyWith(targetPages: 50));
      final high = await habitById(id);
      final m = byIso(await repo.watchHistory(high, last21()).first);
      expect(m['2026-06-13']!.met, isFalse);
      expect(m['2026-06-14']!.met, isFalse);
      expect(await repo.bestStreak(high), 0);
    });

    test('TC-HREPO-033 archived habit grid is bounded at archivedAt', () async {
      final id = await insertHabit(
        type: HabitType.yesno,
        archivedAt: DateTime(2026, 6, 10),
      );
      var end = 0;
      for (var d = 8; d <= 15; d++) {
        end += 5;
        await seedReading('2026-06-${d.toString().padLeft(2, '0')}', end, 5);
      }
      final grid = await repo.watchHistory(await habitById(id), last21()).first;
      expect(grid.every((d) => !d.date.isAfter(DateTime(2026, 6, 10))), isTrue);
      expect(grid.last.date.civilDate, '2026-06-10');
    });

    test('TC-HREPO-034 category hook is inert (null ⇒ identical to no-arg)',
        () async {
      final id = await insertHabit(type: HabitType.count, target: 50);
      await seedReading('2026-06-13', 60, 60);
      final habit = await habitById(id);

      expect(
        await repo.watchHistory(habit, last21(), categoryId: null).first,
        await repo.watchHistory(habit, last21()).first,
      );
      expect(
        await repo.watchCurrentStreak(habit, categoryId: null).first,
        await repo.watchCurrentStreak(habit).first,
      );
      expect(
        await repo.bestStreak(habit, categoryId: null),
        await repo.bestStreak(habit),
      );
    });

    test('empty DB / no reading → all-miss grid + zero streaks', () async {
      final id = await insertHabit(type: HabitType.count, target: 50);
      final habit = await habitById(id);
      expect(await repo.watchCurrentStreak(habit).first, 0);
      expect(await repo.bestStreak(habit), 0);
      final grid = await repo.watchHistory(habit, last21()).first;
      expect(grid.length, 21);
      expect(grid.every((d) => !d.met), isTrue);
    });
  });
}
