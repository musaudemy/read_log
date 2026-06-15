// BookRepositoryImpl.markFinished specs — test-specs §Task 6 (TC-MARKFIN-001..
// 003, TC-MARKFIN-NOENTRY-001) / R-G. Real in-memory Drift; a throwing BookDao
// decorator (same DB ⇒ same transaction) proves markFinished rolls back
// atomically. The contract (R-G): ONE db.transaction, book-existence guard,
// set currentPage=totalPages / finishedAt=existing??now / confirmed=bookmark=
// totalChars, and NO ReadingEntries write (so stats/streak/habits are untouched
// — AC-6B/6D), no clamp/recompute (AC-NF5).
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/book_dao.dart';
import 'package:read_log/core/database/daos/reading_entry_dao.dart';
import 'package:read_log/core/notifications/reminder_scheduler.dart';
import 'package:read_log/core/utils/failures.dart';
import 'package:read_log/features/books/data/book_repository_impl.dart';

import '../../../helpers/db_harness.dart';

/// A [BookDao] decorator (same DB ⇒ same transaction) whose [updateById] — the
/// ONLY write of `markFinished` — throws, to prove the transaction rolls back
/// (TC-MARKFIN-003 / F1). Copied from `book_repository_reset_test.dart`.
class _ThrowingOnBookUpdateDao extends BookDao {
  _ThrowingOnBookUpdateDao(super.db);

  @override
  Future<int> updateById(int id, BooksCompanion changes) =>
      Future<int>.error(Exception('injected markFinished write failure'));
}

void main() {
  late AppDatabase db;
  late BookDao bookDao;
  late ReadingEntryDao entryDao;

  // A mutable clock so idempotency (T0 vs T1) is exercised.
  late DateTime nowValue;
  DateTime clock() => nowValue;

  late BookRepositoryImpl repo;

  setUp(() {
    db = newTestDatabase();
    bookDao = db.bookDao;
    entryDao = db.readingEntryDao;
    nowValue = DateTime(2026, 6, 5, 9);
    repo = BookRepositoryImpl(
      db,
      bookDao,
      entryDao,
      const NoopReminderScheduler(),
      tempBookFileStore(),
      clock: clock,
    );
  });

  tearDown(() async => db.close());

  /// Seeds a NOT-STARTED FB2 book (currentPage 0, finishedAt null, offsets 0,
  /// totalChars 90000 → totalPages 60) with ZERO reading entries.
  Future<int> seedNotStarted({
    String title = 'War and Peace',
    int totalPages = 60,
    int totalChars = 90000,
  }) =>
      bookDao.insertBook(
        BooksCompanion.insert(
          title: title,
          author: const Value('Leo Tolstoy'),
          totalPages: totalPages,
          startPage: const Value(0),
          currentPage: const Value(0),
          createdAt: DateTime(2026, 6, 1),
          uuid: const Value('uuid-1'),
          format: const Value('fb2'),
          filePath: const Value('uuid-1.fb2'),
          fileHash: const Value('hash-1'),
          totalChars: Value(totalChars),
          confirmedOffset: const Value(0),
          bookmarkOffset: const Value(0),
        ),
      );

  group('markFinished (TC-MARKFIN-001..003 / R-G)', () {
    test(
        'TC-MARKFIN-001: sets finished state + offsets at tail; writes NO entry',
        () async {
      final id = await seedNotStarted();

      final result = await repo.markFinished(id, now: clock());
      expect(result.isSuccess, isTrue, reason: result.failureOrNull?.message);

      final book = await bookDao.getById(id);
      expect(book!.currentPage, 60); // == totalPages
      expect(book.finishedAt, DateTime(2026, 6, 5, 9)); // == injected now
      expect(book.confirmedOffset, 90000); // == totalChars
      expect(book.bookmarkOffset, 90000); // == totalChars

      // NO reading-entry row was written (the stats-bump guard — AC-6B/6D).
      final entries = await entryDao.getAllEntries();
      expect(entries.where((e) => e.bookId == id), isEmpty);

      // Identity fields untouched.
      expect(book.title, 'War and Peace');
      expect(book.totalChars, 90000);
    });

    test(
        'TC-MARKFIN-002: idempotent — a 2nd call keeps the ORIGINAL finishedAt',
        () async {
      final id = await seedNotStarted();

      nowValue = DateTime(2026, 6, 5, 9); // T0
      await repo.markFinished(id, now: clock());
      final afterFirst = await bookDao.getById(id);
      expect(afterFirst!.finishedAt, DateTime(2026, 6, 5, 9));

      nowValue = DateTime(2026, 6, 6, 9); // T1 = T0 + 1d
      final result = await repo.markFinished(id, now: clock());
      expect(result.isSuccess, isTrue);

      final afterSecond = await bookDao.getById(id);
      // finishedAt still T0 (the `?? now` idempotency — TC-REPO-032 lineage).
      expect(afterSecond!.finishedAt, DateTime(2026, 6, 5, 9));
      expect(afterSecond.currentPage, 60);
      expect(afterSecond.confirmedOffset, 90000);
      expect(afterSecond.bookmarkOffset, 90000);
      // Still no entries.
      final entries = await entryDao.getAllEntries();
      expect(entries.where((e) => e.bookId == id), isEmpty);
    });

    test('TC-MARKFIN-003a: a missing book → typed DatabaseFailure, no crash',
        () async {
      final result = await repo.markFinished(99999, now: clock());
      expect(result.isFailure, isTrue);
      expect(result.failureOrNull, isA<DatabaseFailure>());
    });

    test(
        'TC-MARKFIN-003b: a write failure rolls the transaction back; row '
        'unchanged; typed failure', () async {
      final id = await seedNotStarted();
      final throwingRepo = BookRepositoryImpl(
        db, // same DB ⇒ same transaction scope
        _ThrowingOnBookUpdateDao(db),
        entryDao,
        const NoopReminderScheduler(),
        tempBookFileStore(),
        clock: clock,
      );

      final result = await throwingRepo.markFinished(id, now: clock());
      expect(result.isFailure, isTrue);
      expect(result.failureOrNull, isA<DatabaseFailure>());

      // Nothing changed: the seed values are intact (rolled back).
      final book = await bookDao.getById(id);
      expect(book!.currentPage, 0);
      expect(book.finishedAt, isNull);
      expect(book.confirmedOffset, 0);
      expect(book.bookmarkOffset, 0);
      final entries = await entryDao.getAllEntries();
      expect(entries.where((e) => e.bookId == id), isEmpty);
    });
  });

  group('markFinished contributes 0 to stats (TC-MARKFIN-NOENTRY-001)', () {
    test(
        'TC-MARKFIN-NOENTRY-001: finishing a book adds 0 pages-read / no date '
        'to the aggregations', () async {
      // Book A: a real reading entry today (endPage 10, pagesRead 10).
      final a = await seedNotStarted(title: 'Book A');
      await entryDao.upsertForDay(
        bookId: a,
        isoDate: '2026-06-05',
        endPage: 10,
        pagesRead: 10,
        updatedAt: DateTime(2026, 6, 5, 8),
      );
      // Book B: not-started.
      final b = await seedNotStarted(title: 'Book B');

      // Before finishing B: today's total is 10 (book A only).
      final before = await entryDao.sumPagesInRange('2026-06-05', '2026-06-05');
      expect(before, 10);

      await repo.markFinished(b, now: clock());

      // After: still 10 — finishing B credited 0 pages-read (AC-6D / decision 4).
      final after = await entryDao.sumPagesInRange('2026-06-05', '2026-06-05');
      expect(after, 10);
      // B added no entry date → streak input unchanged (only A's 06-05).
      final dates = await entryDao.distinctEntryDates();
      expect(dates, ['2026-06-05']);
    });
  });
}
