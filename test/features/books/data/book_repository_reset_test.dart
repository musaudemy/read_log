// BookRepositoryImpl.resetReadingProgress specs — test-specs §2.7.3
// (TC-R7-RESET-001..003). Real in-memory Drift; a throwing BookDao decorator
// (same DB ⇒ same transaction) proves the reset rolls back atomically.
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
/// SECOND write of `resetReadingProgress` — throws, to prove the entry-wipe is
/// rolled back with it (TC-R7-RESET-002 / F1).
class _ThrowingOnBookUpdateDao extends BookDao {
  _ThrowingOnBookUpdateDao(super.db);

  @override
  Future<int> updateById(int id, BooksCompanion changes) =>
      Future<int>.error(Exception('injected reset 2nd-write failure'));
}

void main() {
  late AppDatabase db;
  late BookDao bookDao;
  late ReadingEntryDao entryDao;
  late BookRepositoryImpl repo;

  setUp(() {
    db = newTestDatabase();
    bookDao = db.bookDao;
    entryDao = db.readingEntryDao;
    repo = BookRepositoryImpl(
      db,
      bookDao,
      entryDao,
      const NoopReminderScheduler(),
      tempBookFileStore(),
    );
  });

  tearDown(() async => db.close());

  /// Seeds a started-and-finished FB2 book with two reading entries + non-zero
  /// reading positions (the typical pre-reset state).
  Future<int> seedReadBook() async {
    final id = await bookDao.insertBook(
      BooksCompanion.insert(
        title: 'Crime and Punishment',
        totalPages: 60,
        startPage: const Value(0),
        currentPage: const Value(60),
        createdAt: DateTime(2026, 6, 1),
        finishedAt: Value(DateTime(2026, 6, 4, 21)),
        confirmedOffset: const Value(4200),
        bookmarkOffset: const Value(4200),
        totalChars: const Value(90000),
      ),
    );
    await entryDao.upsertForDay(
      bookId: id,
      isoDate: '2026-06-03',
      endPage: 30,
      pagesRead: 30,
      updatedAt: DateTime(2026, 6, 3, 21),
    );
    await entryDao.upsertForDay(
      bookId: id,
      isoDate: '2026-06-04',
      endPage: 60,
      pagesRead: 30,
      updatedAt: DateTime(2026, 6, 4, 21),
    );
    return id;
  }

  group('resetReadingProgress (TC-R7-RESET-001/002)', () {
    test(
        'TC-R7-RESET-001: clears entries + resets currentPage/offsets/finishedAt '
        'to baseline in one transaction', () async {
      final id = await seedReadBook();

      final result = await repo.resetReadingProgress(id);
      expect(result.isSuccess, isTrue, reason: result.failureOrNull?.message);

      // Entries gone.
      final entries = await entryDao.getAllEntries();
      expect(entries.where((e) => e.bookId == id), isEmpty);

      // Book row reset to baseline.
      final book = await bookDao.getById(id);
      expect(book!.currentPage, book.startPage); // 0
      expect(book.finishedAt, isNull);
      expect(book.confirmedOffset, 0);
      expect(book.bookmarkOffset, 0);
      // Identity / file fields are untouched (it's a re-read, not a delete).
      expect(book.title, 'Crime and Punishment');
      expect(book.totalChars, 90000);
    });

    test(
        'TC-R7-RESET-002: a failure mid-reset rolls EVERYTHING back (entries + '
        'row intact); typed failure', () async {
      final id = await seedReadBook();
      final throwingRepo = BookRepositoryImpl(
        db, // same DB ⇒ same transaction scope
        _ThrowingOnBookUpdateDao(db),
        entryDao,
        const NoopReminderScheduler(),
        tempBookFileStore(),
      );

      final result = await throwingRepo.resetReadingProgress(id);
      expect(result.isFailure, isTrue);
      expect(result.failureOrNull, isA<DatabaseFailure>());

      // Nothing changed: the entry delete rolled back with the failed row update.
      final entries = await entryDao.getAllEntries();
      expect(entries.where((e) => e.bookId == id).length, 2);
      final book = await bookDao.getById(id);
      expect(book!.currentPage, 60);
      expect(book.finishedAt, isNotNull);
      expect(book.confirmedOffset, 4200);
      expect(book.bookmarkOffset, 4200);
    });

    test('reset of a missing book → typed failure, no crash', () async {
      final result = await repo.resetReadingProgress(99999);
      expect(result.isFailure, isTrue);
      expect(result.failureOrNull, isA<DatabaseFailure>());
    });
  });

  group('stats reflect reset (TC-R7-RESET-003)', () {
    test(
        'TC-R7-RESET-003: a reset book stops contributing to the day total / '
        'streak (its entries are gone)', () async {
      final id = await seedReadBook();

      // Before: the book has entries on 06-03/06-04 → they sum into the range.
      final before = await entryDao.sumPagesInRange('2026-06-01', '2026-06-30');
      expect(before, 60);

      await repo.resetReadingProgress(id);

      // After: no entries → it no longer drives any aggregation (AC-R16).
      final after = await entryDao.sumPagesInRange('2026-06-01', '2026-06-30');
      expect(after, 0);
      final streakDates = await entryDao.distinctEntryDates();
      expect(streakDates, isEmpty);
    });
  });
}
