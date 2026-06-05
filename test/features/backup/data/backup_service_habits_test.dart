// BackupService v2 specs (test-specs §10.2 — TC-HBAK-SVC-001..007).
//
// Real in-memory Drift (no DB mocks) so the three-table wipe/reinsert
// transaction, the FK and the UNIQUE(bookId,date) constraint are all exercised.
// The ReminderScheduler is the ONE mocked seam (mocktail) so the post-commit
// rescheduleAll contract can be verified without the real plugin. A throwing
// DAO decorator is injected ONLY for the rollback test.
//
// The CRITICAL test (TC-HBAK-SVC-002) re-derives the habit's grid (✓/✗ per day)
// AND current streak via the REAL HabitRepositoryImpl before export and after
// import, asserting they are byte-identical — proving the visible habit state
// survives the round-trip (it derives from the recomputed ReadingEntries, not
// from the Habits row alone).
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/backup/backup_model.dart';
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/book_dao.dart';
import 'package:read_log/core/database/daos/habit_dao.dart';
import 'package:read_log/core/database/daos/reading_entry_dao.dart';
import 'package:read_log/core/notifications/reminder_scheduler.dart';
import 'package:read_log/core/utils/date_range.dart';
import 'package:read_log/features/backup/data/backup_service.dart';
import 'package:read_log/features/books/data/book_repository_impl.dart';
import 'package:read_log/features/habits/data/habit_repository_impl.dart';
import 'package:read_log/features/habits/domain/habit.dart';
import 'package:read_log/features/habits/domain/habit_day.dart';

import '../../../helpers/db_harness.dart';
import '../../../helpers/mocks.dart';

/// A [ReadingEntryDao] decorator (same DB ⇒ same transaction) whose
/// [insertEntry] throws on the **2nd** call, to prove the whole replace-import
/// rolls back (TC-HBAK-SVC-005).
class _ThrowingOnSecondEntryDao extends ReadingEntryDao {
  _ThrowingOnSecondEntryDao(super.db);

  int _inserts = 0;

  @override
  Future<void> insertEntry(ReadingEntriesCompanion entry) {
    _inserts++;
    if (_inserts >= 2) {
      return Future<void>.error(Exception('injected mid-import failure'));
    }
    return super.insertEntry(entry);
  }
}

void main() {
  late AppDatabase db;
  late BookDao bookDao;
  late ReadingEntryDao entryDao;
  late HabitDao habitDao;
  late BookRepositoryImpl bookRepo;
  late HabitRepositoryImpl habitRepo;
  late MockReminderScheduler scheduler;
  late BackupService service;

  // Anchor "today" = Monday 2026-06-15 09:00 (test-specs §1.3). The habit
  // repository + the service share this clock so "today" agrees across export
  // and re-derivation.
  final clock = DateTime(2026, 6, 15, 9);

  setUpAll(() {
    // rescheduleAll(any()) takes an Iterable<ReminderBook>.
    registerFallbackValue(<ReminderBook>[]);
  });

  setUp(() {
    db = newTestDatabase();
    bookDao = db.bookDao;
    entryDao = db.readingEntryDao;
    habitDao = db.habitDao;
    bookRepo = BookRepositoryImpl(
      db,
      bookDao,
      entryDao,
      const NoopReminderScheduler(),
      tempBookFileStore(),
    );
    habitRepo = HabitRepositoryImpl(habitDao, entryDao, clock: () => clock);
    scheduler = MockReminderScheduler();
    when(() => scheduler.rescheduleAll(any())).thenAnswer((_) async {});
    service = BackupService(
      db,
      bookDao,
      entryDao,
      habitDao,
      scheduler,
      clock: () => clock,
    );
  });

  tearDown(() async => db.close());

  // ---------------------------------------------------------------------------
  // Shared seed: one book + a count habit (target 50) whose derived grid is a
  // KNOWN shape over the days around today:
  //   06-13 dayTotal 50 (✓), 06-14 dayTotal 10 (✗), 06-15 (today) dayTotal 60 (✓)
  // Written via the REAL book write-path so each delta is correct; the habit is
  // inserted via the real habit repo. Returns the habit id.
  // ---------------------------------------------------------------------------
  Future<({int book, int habit})> seedKnownGrid() async {
    final book = await seedBook(
      bookDao,
      title: 'Dune',
      totalPages: 412,
      startPage: 0,
    );
    // Sequential endPages: 50 (06-13), 60 (06-14), 120 (06-15) ⇒ day deltas
    // 50, 10, 60 ⇒ met (≥50) on 06-13 and 06-15; missed on 06-14.
    await bookRepo.updateCurrentPage(book, 50, now: DateTime(2026, 6, 13, 20));
    await bookRepo.updateCurrentPage(book, 60, now: DateTime(2026, 6, 14, 20));
    await bookRepo.updateCurrentPage(book, 120, now: clock);

    final result = await habitRepo.addHabit(
      name: 'Read 50 pages a day',
      type: HabitType.count,
      targetPages: 50,
      now: DateTime(2026, 6, 1),
    );
    return (book: book, habit: result.dataOrNull!);
  }

  // A 21-day grid ending today (the detail default window) for the habit.
  final gridRange = DateRange(DateTime(2026, 5, 26), DateTime(2026, 6, 15));

  Future<List<HabitDay>> deriveGrid(int habitId) async {
    final habit = (await habitRepo.getHabit(habitId))!;
    return habitRepo.watchHistory(habit, gridRange).first;
  }

  Future<int> deriveStreak(int habitId) async {
    final habit = (await habitRepo.getHabit(habitId))!;
    return habitRepo.watchCurrentStreak(habit).first;
  }

  // Row-level snapshot for the equal-after-import assertions (TC-HBAK-SVC-001).
  Future<Map<String, Object?>> rowSnapshot() async {
    final books = await bookDao.getAllBooks();
    final entries = await entryDao.getAllEntries();
    final habits = await habitDao.getAllHabits();
    return {
      'books': {
        for (final b in books)
          b.id: {
            'title': b.title,
            'totalPages': b.totalPages,
            'startPage': b.startPage,
            'currentPage': b.currentPage,
            'finishedAt': b.finishedAt?.toIso8601String(),
            'reminderEnabled': b.reminderEnabled,
            'reminderTime': b.reminderTime,
            'categoryId': b.categoryId,
          },
      },
      'entries': {
        for (final e in entries)
          '${e.bookId}@${e.date}': {
            'endPage': e.endPage,
            'pagesRead': e.pagesRead,
          },
      },
      'habits': {
        for (final h in habits)
          h.id: {
            'name': h.name,
            'type': h.type,
            'targetPages': h.targetPages,
            'archivedAt': h.archivedAt?.toIso8601String(),
            'sortOrder': h.sortOrder,
            'categoryId': h.categoryId,
          },
      },
    };
  }

  group('TC-HBAK-SVC-001 export → wipe → import equal (rows incl. habits)', () {
    test('books (with reminder), entries and habits all reinserted', () async {
      await seedKnownGrid();
      // Add a 2nd habit (yes/no) + a reminder on the book so the snapshot covers
      // both habit types and the reminder columns.
      await habitRepo.addHabit(
        name: 'Read every day',
        type: HabitType.yesno,
        now: DateTime(2026, 6, 2),
      );
      final books = await bookDao.getAllBooks();
      await bookRepo.setReminder(books.first.id, enabled: true, time: '20:30');

      final before = await rowSnapshot();

      final json = await service.exportToJson();
      await service.importReplace(json);

      final after = await rowSnapshot();
      expect(after, equals(before));
    });

    test('exported envelope is v2 and carries the habits', () async {
      await seedKnownGrid();
      final model = BackupModel.fromJsonString(await service.exportToJson());
      expect(model.schemaVersion, 2);
      expect(model.habits.length, 1);
      expect(model.habits.single.type, HabitType.count);
      expect(model.habits.single.targetPages, 50);
    });
  });

  group('TC-HBAK-SVC-002 CRITICAL — habit grid + streak survive round-trip',
      () {
    test('derived grid (✓/✗ per day) AND current streak identical post-import',
        () async {
      final ids = await seedKnownGrid();

      // Derive the VISIBLE state from the recomputed reading data BEFORE export.
      final gridBefore = await deriveGrid(ids.habit);
      final streakBefore = await deriveStreak(ids.habit);

      // Sanity-anchor the fixture so a silent shape change is caught: the known
      // grid has met on 06-13 and 06-15, missed on 06-14; today (06-15) is met
      // ⇒ a 1-day current streak (06-14 breaks any longer run).
      Map<String, bool> byDate(List<HabitDay> g) => {
            for (final d in g) civilOf(d.date): d.met,
          };
      final shapeBefore = byDate(gridBefore);
      expect(shapeBefore['2026-06-13'], isTrue);
      expect(shapeBefore['2026-06-14'], isFalse);
      expect(shapeBefore['2026-06-15'], isTrue);
      expect(streakBefore, 1);

      // Round-trip through the file.
      final json = await service.exportToJson();
      await service.importReplace(json);

      // Re-derive AFTER import and assert byte-identical (HabitDay is Equatable
      // over date+met+isToday, so this compares the whole grid deeply).
      final gridAfter = await deriveGrid(ids.habit);
      final streakAfter = await deriveStreak(ids.habit);

      expect(
        gridAfter,
        equals(gridBefore),
        reason: 'the ✓/✗ grid derives from the recomputed entries — must match',
      );
      expect(
        streakAfter,
        equals(streakBefore),
        reason: 'current streak derives from the same met-days — must match',
      );
    });
  });

  group('TC-HBAK-SVC-003 a v1 file imports cleanly', () {
    test('books + entries restored, 0 habits, reminders all off', () async {
      // A genuine v1 file (schemaVersion 1, no habits key, no reminder fields).
      const v1Json = '{"schemaVersion":1,"exportedAt":'
          '"2026-06-15T09:00:00.000","books":[{"id":1,"title":"Dune",'
          '"author":"Frank Herbert","totalPages":412,"startPage":0,'
          '"currentPage":0,"createdAt":"2026-06-01T08:00:00.000",'
          '"finishedAt":null}],"readingEntries":[{"id":10,"bookId":1,'
          '"date":"2026-06-14","endPage":40,"pagesRead":40,'
          '"updatedAt":"2026-06-14T20:00:00.000"}]}';

      await service.importReplace(v1Json);

      final books = await bookDao.getAllBooks();
      final entries = await entryDao.getAllEntries();
      final habits = await habitDao.getAllHabits();

      expect(books.length, 1);
      expect(books.single.reminderEnabled, isFalse);
      expect(books.single.reminderTime, isNull);
      expect(books.single.categoryId, isNull);
      // currentPage recomputed from endPage 40 (not the file's 0).
      expect(books.single.currentPage, 40);
      expect(entries.single.endPage, 40);
      expect(habits, isEmpty);
    });
  });

  group('TC-HBAK-SVC-004 rescheduleAll after commit (mocked scheduler)', () {
    test('called once post-commit with the restored enabled books', () async {
      final ids = await seedKnownGrid();
      await bookRepo.setReminder(ids.book, enabled: true, time: '20:30');

      final json = await service.exportToJson();
      await service.importReplace(json);

      final captured = verify(() => scheduler.rescheduleAll(captureAny()))
          .captured
          .single as Iterable<ReminderBook>;
      final books = captured.toList();
      expect(books, hasLength(1));
      expect(books.single.id, ids.book);
      expect(books.single.reminderEnabled, isTrue);
      expect(books.single.reminderTime, '20:30');
    });

    test('a disabled book is still passed (scheduler skips it itself)',
        () async {
      await seedKnownGrid(); // book has no reminder
      await service.importReplace(await service.exportToJson());

      final captured = verify(() => scheduler.rescheduleAll(captureAny()))
          .captured
          .single as Iterable<ReminderBook>;
      // The one seeded book is passed but flagged disabled (rescheduleAll's own
      // enabled-only filter is unit-tested separately in TC-REM-010).
      expect(captured, hasLength(1));
      expect(captured.single.reminderEnabled, isFalse);
    });
  });

  group('TC-HBAK-SVC-005 transactional rollback (no reschedule)', () {
    test('failure mid-import rolls back all three tables; no reschedule',
        () async {
      final ids = await seedKnownGrid();
      await bookRepo.setReminder(ids.book, enabled: true, time: '20:30');
      final before = await rowSnapshot();

      // Export a valid v2 file from the intact DB, then import through a service
      // whose entry DAO throws on the 2nd insert (inside the txn, after wipe).
      final json = await service.exportToJson();
      final failingScheduler = MockReminderScheduler();
      final failing = BackupService(
        db,
        bookDao,
        _ThrowingOnSecondEntryDao(db),
        habitDao,
        failingScheduler,
        clock: () => clock,
      );

      await expectLater(
        () => failing.importReplace(json),
        throwsA(isA<Exception>()),
      );

      // Rollback restored the pre-import state across books + entries + habits.
      expect(await rowSnapshot(), equals(before));
      // Never schedule after a rolled-back import (post-commit only).
      verifyNever(() => failingScheduler.rescheduleAll(any()));
    });
  });

  group('TC-HBAK-SVC-006 habits inserted verbatim', () {
    test('an archived count habit round-trips with all fields preserved',
        () async {
      // Insert directly so we control id/sortOrder/archivedAt verbatim.
      await habitDao.insertHabit(
        HabitsCompanion.insert(
          name: 'Read 20 pages a day',
          type: 'count',
          targetPages: const Value(20),
          sortOrder: const Value(3),
          createdAt: DateTime(2026, 6, 1),
          archivedAt: Value(DateTime(2026, 6, 10)),
        ),
      );

      final before = (await habitDao.getAllHabits()).single;
      await service.importReplace(await service.exportToJson());
      final after = (await habitDao.getAllHabits()).single;

      expect(after.id, before.id);
      expect(after.name, 'Read 20 pages a day');
      expect(after.type, 'count');
      expect(after.targetPages, 20);
      expect(after.sortOrder, 3);
      expect(after.archivedAt, DateTime(2026, 6, 10));
      expect(after.categoryId, isNull);
    });
  });

  group('TC-HBAK-SVC-007 version > 2 rejected before any mutation', () {
    test('schemaVersion 3 throws BackupVersionException, DB untouched',
        () async {
      final ids = await seedKnownGrid();
      await bookRepo.setReminder(ids.book, enabled: true, time: '20:30');
      final before = await rowSnapshot();

      const futureFile = '{"schemaVersion":3,"exportedAt":'
          '"2026-06-15T09:00:00.000","books":[],"readingEntries":[],'
          '"habits":[]}';

      await expectLater(
        () => service.importReplace(futureFile),
        throwsA(isA<BackupVersionException>()),
      );

      expect(await rowSnapshot(), equals(before));
      verifyNever(() => scheduler.rescheduleAll(any()));
    });
  });
}

/// ISO `yyyy-MM-dd` for a civil [date] (local, day granularity) — local helper
/// so the grid-shape assertions read clearly without importing date_x here.
String civilOf(DateTime date) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${date.year}-${two(date.month)}-${two(date.day)}';
}
