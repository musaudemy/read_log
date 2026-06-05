// BackupService specs (test-specs §11 — TC-BAK-SVC-001/002/003 + version).
//
// Real in-memory Drift (no mocks) so the wipe/reinsert transaction, the FK and
// the UNIQUE(bookId,date) constraint are all exercised. A throwing DAO
// decorator is injected ONLY for the rollback test (§1.1), mirroring the
// repository's atomic-rollback pattern.
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/backup/backup_model.dart';
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/book_dao.dart';
import 'package:read_log/core/database/daos/habit_dao.dart';
import 'package:read_log/core/database/daos/reading_entry_dao.dart';
import 'package:read_log/core/notifications/reminder_scheduler.dart';
import 'package:read_log/core/progress/progress_engine.dart';
import 'package:read_log/features/backup/data/backup_service.dart';
import 'package:read_log/features/books/data/book_repository_impl.dart';

import '../../../helpers/db_harness.dart';

/// A [ReadingEntryDao] decorator (same DB ⇒ same transaction) whose
/// [insertEntry] throws on the **2nd** call, to prove the whole replace-import
/// rolls back (TC-BAK-SVC-002).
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
  late BookRepositoryImpl repo;
  late BackupService service;

  // Fixed clock so exportedAt and the finish-instant fallback are deterministic.
  final clock = DateTime(2026, 6, 1, 9);

  setUp(() {
    db = newTestDatabase();
    bookDao = db.bookDao;
    entryDao = db.readingEntryDao;
    habitDao = db.habitDao;
    repo = BookRepositoryImpl(
      db,
      bookDao,
      entryDao,
      const NoopReminderScheduler(),
      tempBookFileStore(),
    );
    // v2 service: habit DAO + a noop scheduler (this suite does not assert
    // reschedule — that lives in backup_service_habits_test.dart).
    service = BackupService(
      db,
      bookDao,
      entryDao,
      habitDao,
      const NoopReminderScheduler(),
      clock: () => clock,
    );
  });

  tearDown(() async => db.close());

  // -------------------------------------------------------------------------
  // Shared seed: two books with multi-day reading, one finished (Animal Farm),
  // one mid-started (Pragmatic). Written via the REAL repository write-path so
  // every derived field (pagesRead/currentPage/finishedAt) is correct.
  // -------------------------------------------------------------------------
  Future<({int dune, int pragmatic, int farm})> seedRealistic() async {
    final dune =
        await seedBook(bookDao, title: 'Dune', totalPages: 412, startPage: 0);
    final pragmatic = await seedBook(
      bookDao,
      title: 'Pragmatic',
      totalPages: 352,
      startPage: 20,
    );
    final farm = await seedBook(
      bookDao,
      title: 'Animal Farm',
      totalPages: 112,
      startPage: 0,
    );

    // Dune: 05-31 → 50, 06-01 → 90 (deltas 50, 40).
    await repo.updateCurrentPage(dune, 50, now: DateTime(2026, 5, 31, 20));
    await repo.updateCurrentPage(dune, 90, now: clock);
    // Pragmatic: starts at 20; 06-01 → 60 (delta 40, baseline = startPage 20).
    await repo.updateCurrentPage(pragmatic, 60, now: clock);
    // Animal Farm: 05-30 → 60, 06-01 → 112 (finished; deltas 60, 52).
    await repo.updateCurrentPage(farm, 60, now: DateTime(2026, 5, 30, 18));
    await repo.updateCurrentPage(farm, 112, now: clock);

    return (dune: dune, pragmatic: pragmatic, farm: farm);
  }

  // A snapshot of the everything-that-matters state, for round-trip equality.
  Future<Map<String, Object?>> snapshot() async {
    final books = await bookDao.getAllBooks();
    final entries = await entryDao.getAllEntries();
    final dates = await entryDao.distinctEntryDates();
    return {
      'books': {
        for (final b in books)
          b.id: {
            'title': b.title,
            'author': b.author,
            'totalPages': b.totalPages,
            'startPage': b.startPage,
            'currentPage': b.currentPage,
            'finishedAt': b.finishedAt?.toIso8601String(),
          },
      },
      'entries': {
        for (final e in entries)
          '${e.bookId}@${e.date}': {
            'endPage': e.endPage,
            'pagesRead': e.pagesRead,
          },
      },
      'streak': ProgressEngine.currentStreak(
        dates.map(DateTime.parse),
        today: clock,
      ),
      'todayTotal': await entryDao.sumPagesInRange('2026-06-01', '2026-06-01'),
    };
  }

  group('TC-BAK-SVC-003 full round-trip is lossless', () {
    test('export → wipe → import → books + entries + stats identical',
        () async {
      await seedRealistic();
      final before = await snapshot();

      final json = await service.exportToJson();

      // importReplace wipes inside its own transaction, so this is a real
      // user replace-flow (no manual DB teardown — §7 step-8 note).
      await service.importReplace(json);

      final after = await snapshot();
      expect(after, equals(before));
    });

    test('streak + today total survive the round-trip', () async {
      await seedRealistic();
      final beforeStreak = (await snapshot())['streak'];
      final beforeTotal = (await snapshot())['todayTotal'];

      await service.importReplace(await service.exportToJson());

      final after = await snapshot();
      // Dune+Pragmatic+Farm all read on 06-01 ⇒ today total 40+40+52 = 132.
      expect(after['todayTotal'], 132);
      expect(after['todayTotal'], beforeTotal);
      // Entries span 05-30, 05-31, 06-01 → consecutive run ending today = 3.
      expect(after['streak'], 3);
      expect(after['streak'], beforeStreak);
    });

    test('round-trip preserves the finished book (finishedAt non-null)',
        () async {
      final ids = await seedRealistic();
      final farmBefore = await bookDao.getById(ids.farm);
      expect(farmBefore!.finishedAt, isNotNull);

      await service.importReplace(await service.exportToJson());

      final farmAfter = await bookDao.getById(ids.farm);
      expect(
        farmAfter!.finishedAt,
        farmBefore.finishedAt,
        reason: 'imported finish instant preserved',
      );
      expect(farmAfter.currentPage, 112);
    });

    test('empty DB round-trips to empty (no rows, no crash)', () async {
      final json = await service.exportToJson();
      await service.importReplace(json);
      expect(await bookDao.getAllBooks(), isEmpty);
      expect(await entryDao.getAllEntries(), isEmpty);
    });
  });

  group('TC-BAK-SVC-001 import RECOMPUTES deltas (does not trust the file)',
      () {
    test(
        'wrong pagesRead/currentPage/finishedAt in file → recomputed on import',
        () async {
      // Hand-crafted backup with DELIBERATELY WRONG derived fields:
      //  * pagesRead values are nonsense (999, -5 won't appear but 999/7);
      //  * currentPage claims 5 (below real 90);
      //  * finishedAt set on a book that is NOT finished.
      // Raw endPage sequence is the only trustworthy input.
      final model = BackupModel.export(
        exportedAt: clock,
        books: [
          BackupBook(
            id: 1,
            title: 'Dune',
            author: 'Frank Herbert',
            totalPages: 412,
            startPage: 0,
            currentPage: 5, // WRONG (real = latest endPage 90)
            createdAt: DateTime(2026, 5, 30),
            finishedAt: DateTime(2026, 6, 1), // WRONG (not finished)
          ),
          BackupBook(
            id: 2,
            title: 'Pragmatic',
            author: 'Hunt & Thomas',
            totalPages: 352,
            startPage: 20,
            currentPage: 999, // WRONG
            createdAt: DateTime(2026, 5, 30),
            finishedAt: null,
          ),
        ],
        readingEntries: [
          // Dune: 30 then 90 → recomputed deltas 30, 60 (NOT the file's 999/7).
          BackupReadingEntry(
            id: 100,
            bookId: 1,
            date: '2026-05-31',
            endPage: 30,
            pagesRead: 999,
            updatedAt: clock,
          ),
          BackupReadingEntry(
            id: 101,
            bookId: 1,
            date: '2026-06-01',
            endPage: 90,
            pagesRead: 7,
            updatedAt: clock,
          ),
          // Pragmatic: first read at endPage 60, baseline = startPage 20 →
          // recomputed delta 40 (NOT the file's -3-ish nonsense 1).
          BackupReadingEntry(
            id: 102,
            bookId: 2,
            date: '2026-06-01',
            endPage: 60,
            pagesRead: 1,
            updatedAt: clock,
          ),
        ],
      );

      await service.importReplace(model.toPrettyJson());

      // pagesRead recomputed from endPage sequence, ordered by date.
      final dune531 = await entryDao.entryForDay(1, '2026-05-31');
      final dune601 = await entryDao.entryForDay(1, '2026-06-01');
      expect(dune531!.pagesRead, 30, reason: 'max(0, 30 - 0)');
      expect(dune601!.pagesRead, 60, reason: 'max(0, 90 - 30) — not file 7');

      final prag601 = await entryDao.entryForDay(2, '2026-06-01');
      expect(
        prag601!.pagesRead,
        40,
        reason: 'max(0, 60 - 20) baseline=startPage — not file 1',
      );

      // currentPage recomputed = max(startPage, latest endPage).
      final dune = await bookDao.getById(1);
      final prag = await bookDao.getById(2);
      expect(dune!.currentPage, 90, reason: 'not the file\'s 5');
      expect(prag!.currentPage, 60, reason: 'not the file\'s 999');

      // finishedAt recomputed: Dune (90/412) is NOT finished → cleared despite
      // the file claiming a finish instant.
      expect(
        dune.finishedAt,
        isNull,
        reason: 'recomputed: 90 < 412 ⇒ not finished, file value ignored',
      );
    });

    test('downward correction in sequence never yields a negative delta',
        () async {
      // endPage goes 100 then DOWN to 40 the next day; recomputed delta = 0.
      final model = BackupModel.export(
        exportedAt: clock,
        books: [
          BackupBook(
            id: 1,
            title: 'Dune',
            author: 'Frank Herbert',
            totalPages: 412,
            startPage: 0,
            currentPage: 0,
            createdAt: DateTime(2026, 5, 30),
            finishedAt: null,
          ),
        ],
        readingEntries: [
          BackupReadingEntry(
            id: 1,
            bookId: 1,
            date: '2026-05-31',
            endPage: 100,
            pagesRead: 100,
            updatedAt: clock,
          ),
          BackupReadingEntry(
            id: 2,
            bookId: 1,
            date: '2026-06-01',
            endPage: 40, // correction down
            pagesRead: 40, // file is wrong
            updatedAt: clock,
          ),
        ],
      );

      await service.importReplace(model.toPrettyJson());

      final d2 = await entryDao.entryForDay(1, '2026-06-01');
      expect(d2!.pagesRead, 0, reason: 'max(0, 40 - 100) = 0');
      // currentPage = max(startPage 0, latest endPage 40) = 40.
      expect((await bookDao.getById(1))!.currentPage, 40);
    });

    test('a book whose endPage reaches total IS marked finished on import',
        () async {
      final model = BackupModel.export(
        exportedAt: clock,
        books: [
          BackupBook(
            id: 1,
            title: 'Animal Farm',
            author: 'George Orwell',
            totalPages: 112,
            startPage: 0,
            currentPage: 0, // file under-reports
            createdAt: DateTime(2026, 6, 1),
            finishedAt: null, // file says not finished…
          ),
        ],
        readingEntries: [
          BackupReadingEntry(
            id: 1,
            bookId: 1,
            date: '2026-06-01',
            endPage: 112, // …but the page reached == total
            pagesRead: 0,
            updatedAt: clock,
          ),
        ],
      );

      await service.importReplace(model.toPrettyJson());

      final book = await bookDao.getById(1);
      expect(book!.currentPage, 112);
      expect(
        book.finishedAt,
        isNotNull,
        reason: 'recomputed finished; fallback = exportedAt',
      );
      expect(book.finishedAt, clock, reason: 'fallback finish instant');
    });
  });

  group('TC-BAK-SVC-002 transactional replace (rollback on failure)', () {
    test('failure mid-import rolls back — original data fully intact',
        () async {
      await seedRealistic();
      final before = await snapshot();

      // Service whose entry DAO throws on the 2nd insert (deep inside the
      // replace transaction, AFTER the wipe + some inserts).
      final throwingEntryDao = _ThrowingOnSecondEntryDao(db);
      final failing = BackupService(
        db,
        bookDao,
        throwingEntryDao,
        habitDao,
        const NoopReminderScheduler(),
        clock: () => clock,
      );

      // Export a valid file from the (still-intact) DB, then attempt to import
      // it through the failing service.
      final json = await service.exportToJson();

      await expectLater(
        () => failing.importReplace(json),
        throwsA(isA<Exception>()),
      );

      // The whole transaction (wipe + partial reinsert) must have rolled back:
      // the DB is byte-for-byte the pre-import state.
      final after = await snapshot();
      expect(
        after,
        equals(before),
        reason: 'rollback restored the wipe — no partial state',
      );
    });

    test('failure during the wipe-then-insert leaves row counts unchanged',
        () async {
      final ids = await seedRealistic();
      final bookCountBefore = (await bookDao.getAllBooks()).length;
      final entryCountBefore = (await entryDao.getAllEntries()).length;

      final failing = BackupService(
        db,
        bookDao,
        _ThrowingOnSecondEntryDao(db),
        habitDao,
        const NoopReminderScheduler(),
        clock: () => clock,
      );

      final json = await service.exportToJson();
      await expectLater(
        () => failing.importReplace(json),
        throwsA(isA<Exception>()),
      );

      expect((await bookDao.getAllBooks()).length, bookCountBefore);
      expect((await entryDao.getAllEntries()).length, entryCountBefore);
      // Spot-check a specific row still exists with its value.
      expect((await bookDao.getById(ids.farm))!.finishedAt, isNotNull);
    });
  });

  group('version mismatch → no DB mutation (TC-BAK-003 at service layer)', () {
    test('unknown schemaVersion throws BackupVersionException, DB untouched',
        () async {
      await seedRealistic();
      final before = await snapshot();

      const futureFile = '{"schemaVersion":999,"exportedAt":'
          '"2026-06-01T09:00:00.000","books":[],"readingEntries":[]}';

      await expectLater(
        () => service.importReplace(futureFile),
        throwsA(isA<BackupVersionException>()),
      );

      // Rejected BEFORE the transaction even opened ⇒ data identical.
      expect(await snapshot(), equals(before));
    });

    test('malformed JSON throws FormatException, DB untouched', () async {
      await seedRealistic();
      final before = await snapshot();

      await expectLater(
        () => service.importReplace('not a backup {'),
        throwsFormatException,
      );

      expect(await snapshot(), equals(before));
    });
  });

  group('exportToJson envelope', () {
    test('serializes all rows with schemaVersion 2', () async {
      await seedRealistic();
      final model = BackupModel.fromJsonString(await service.exportToJson());
      // Bumped to v2 by SP-H5 (habits + reminders); this assertion moved here
      // from v1 as part of H5 (test-specs §14 conflict analysis).
      expect(model.schemaVersion, 2);
      expect(model.books.length, 3);
      // Dune(2) + Pragmatic(1) + Farm(2) = 5 entries.
      expect(model.readingEntries.length, 5);
      expect(model.exportedAt, clock);
      // No habits seeded in this suite ⇒ empty habits list (lossless export).
      expect(model.habits, isEmpty);
    });
  });
}
