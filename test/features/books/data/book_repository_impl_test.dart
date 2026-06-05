// BookRepositoryImpl write-path specs — the heart of SP-03 (test-specs §4.6).
// Real in-memory Drift; a throwing BookDao DECORATOR is injected ONLY for the
// atomic-rollback test (§1.1) — everything else uses the real DAOs.
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/book_dao.dart';
import 'package:read_log/core/database/daos/reading_entry_dao.dart';
import 'package:read_log/core/notifications/reminder_scheduler.dart';
import 'package:read_log/core/utils/failures.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/features/books/data/book_repository_impl.dart';

import '../../../helpers/db_harness.dart';

/// A [BookDao] decorator (same DB ⇒ same transaction) whose [updateById] —
/// the SECOND write of `updateCurrentPage` — throws, to prove the whole
/// transaction rolls back (TC-REPO-041 / F1).
class _ThrowingOnBookUpdateDao extends BookDao {
  _ThrowingOnBookUpdateDao(super.db);

  @override
  Future<int> updateById(int id, BooksCompanion changes) =>
      Future<int>.error(Exception('injected 2nd-write failure'));
}

void main() {
  late AppDatabase db;
  late BookDao bookDao;
  late ReadingEntryDao entryDao;
  late BookRepositoryImpl repo;
  final today = DateTime(2026, 6, 1, 9);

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

  // bookMidStarted: start 20, total 352.
  Future<int> midStarted() =>
      seedBook(bookDao, title: 'Pragmatic', totalPages: 352, startPage: 20);

  int unwrap(Result<int> r) {
    expect(r.isSuccess, isTrue, reason: r.failureOrNull?.message);
    return r.dataOrNull!;
  }

  group('updateCurrentPage — deltas & baseline', () {
    test('TC-REPO-010 first read: pagesRead = endPage - startPage', () async {
      final id = await midStarted();
      final delta = unwrap(await repo.updateCurrentPage(id, 60, now: today));
      expect(delta, 40); // 60 - 20

      final entry = await entryDao.entryForDay(id, '2026-06-01');
      expect(entry!.endPage, 60);
      expect(entry.pagesRead, 40);
      final book = await bookDao.getById(id);
      expect(book!.currentPage, 60);
      expect(book.finishedAt, isNull);
    });

    test('TC-REPO-011 same-day correction down -> recomputed, ONE row',
        () async {
      final id = await midStarted();
      await repo.updateCurrentPage(id, 60, now: today);
      final delta = unwrap(await repo.updateCurrentPage(id, 55, now: today));
      expect(delta, 35); // max(0, 55-20)

      final inRange =
          await entryDao.watchEntriesInRange('2026-06-01', '2026-06-01').first;
      expect(inRange.length, 1, reason: 'still one (book,date) row');
      expect(inRange.single.pagesRead, 35);
      expect((await bookDao.getById(id))!.currentPage, 55);
    });

    test('TC-REPO-012 first read AT start page -> 0 (baseline not counted)',
        () async {
      final id = await midStarted();
      final delta = unwrap(await repo.updateCurrentPage(id, 20, now: today));
      expect(delta, 0);
      expect((await bookDao.getById(id))!.currentPage, 20);
    });

    test('TC-REPO-013 baseline = latest entry before today', () async {
      final id = await midStarted();
      // Prior day entry sets baseline to 100.
      await entryDao.upsertForDay(
        bookId: id,
        isoDate: '2026-05-31',
        endPage: 100,
        pagesRead: 80,
        updatedAt: today,
      );
      final delta = unwrap(await repo.updateCurrentPage(id, 130, now: today));
      expect(delta, 30); // 130 - 100
    });

    test('TC-REPO-020 two books independent; today sum derivable', () async {
      final a =
          await seedBook(bookDao, title: 'A', totalPages: 300, startPage: 20);
      final b = await seedBook(bookDao, title: 'B', totalPages: 300);
      unwrapEq(await repo.updateCurrentPage(a, 55, now: today), 35);
      unwrapEq(await repo.updateCurrentPage(b, 10, now: today), 10);
      expect(await entryDao.sumPagesInRange('2026-06-01', '2026-06-01'), 45);
    });
  });

  group('finishedAt set AND clear (F2)', () {
    test('TC-REPO-030 reaching total sets finishedAt == now', () async {
      final id = await seedBook(bookDao, title: 'Animal Farm', totalPages: 112);
      await repo.updateCurrentPage(id, 100, now: today);
      unwrap(await repo.updateCurrentPage(id, 112, now: today));

      final book = await bookDao.getById(id);
      expect(book!.finishedAt, today); // set to injected now
      expect(book.currentPage, 112);
      expect(book.isFinishedRow(112), isTrue);
      // appears in finished stream, not active
      final finished = await bookDao.watchFinishedBooks().first;
      expect(finished.map((b) => b.id), contains(id));
    });

    test('TC-REPO-031 correct a finished book below total -> UN-finish',
        () async {
      final id = await seedBook(bookDao, title: 'Animal Farm', totalPages: 112);
      // Finish it.
      unwrap(await repo.updateCurrentPage(id, 112, now: today));
      expect((await bookDao.getById(id))!.finishedAt, isNotNull);

      // Correct below total.
      unwrap(await repo.updateCurrentPage(id, 100, now: today));
      final book = await bookDao.getById(id);

      expect(book!.finishedAt, isNull, reason: 'finishedAt CLEARED');
      // Invariant: currentPage = max(startPage 0, latest endPage 100) = 100.
      expect(book.currentPage, 100);
      // Back in active, gone from finished.
      final activeIds =
          (await bookDao.watchActiveBooks().first).map((b) => b.id);
      final finishedIds =
          (await bookDao.watchFinishedBooks().first).map((b) => b.id);
      expect(activeIds, contains(id));
      expect(finishedIds, isNot(contains(id)));
    });

    test('TC-REPO-032 re-finishing keeps the original finishedAt', () async {
      final id = await seedBook(bookDao, title: 'Animal Farm', totalPages: 112);
      final t0 = DateTime(2026, 6, 1, 9);
      final t1 = DateTime(2026, 6, 2, 9);
      unwrap(await repo.updateCurrentPage(id, 112, now: t0));
      expect((await bookDao.getById(id))!.finishedAt, t0);

      unwrap(await repo.updateCurrentPage(id, 112, now: t1));
      final refinished = (await bookDao.getById(id))!.finishedAt;
      expect(
        refinished,
        t0,
        reason: 'existing ?? now keeps the first finish instant',
      );
    });
  });

  group('atomicity (F1)', () {
    test('TC-REPO-040 happy path writes entry AND book consistently', () async {
      final id = await midStarted();
      unwrap(await repo.updateCurrentPage(id, 60, now: today));
      final entry = await entryDao.entryForDay(id, '2026-06-01');
      final book = await bookDao.getById(id);
      expect(entry!.endPage, 60);
      expect(book!.currentPage, 60); // both reflect the same write
    });

    test('TC-REPO-041 failure on 2nd write -> FULL rollback, typed failure',
        () async {
      final id = await midStarted();
      // Repo wired with a BookDao whose updateById throws (2nd write).
      final throwingRepo = BookRepositoryImpl(
        db,
        _ThrowingOnBookUpdateDao(db),
        entryDao,
        const NoopReminderScheduler(),
        tempBookFileStore(),
      );

      final result = await throwingRepo.updateCurrentPage(id, 60, now: today);

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull, isA<DatabaseFailure>());

      // No entry row was written (1st write rolled back with the txn).
      expect(await entryDao.entryForDay(id, '2026-06-01'), isNull);
      // Book currentPage unchanged from its seeded baseline (20).
      expect((await bookDao.getById(id))!.currentPage, 20);
    });
  });

  group('invariant', () {
    test('TC-REPO-INV-001 currentPage == max(startPage, latest endPage)',
        () async {
      final id = await midStarted(); // start 20
      for (final page in [40, 200, 150, 352, 100]) {
        unwrap(await repo.updateCurrentPage(id, page, now: today));
        final book = await bookDao.getById(id);
        final latest = await entryDao.entryForDay(id, '2026-06-01');
        expect(
          book!.currentPage,
          math.max(20, latest!.endPage),
          reason: 'after setPage($page)',
        );
      }
    });
  });

  group('CRUD passthroughs', () {
    test('addBook seeds currentPage = startPage', () async {
      final result = await repo.addBook(
        title: 'Pragmatic',
        author: 'Hunt & Thomas',
        totalPages: 352,
        startPage: 20,
        now: today,
      );
      final id = unwrap(result);
      final book = await repo.getBook(id);
      expect(book!.currentPage, 20);
      expect(book.startPage, 20);
    });

    test('updateBook persists editable fields', () async {
      final id = await seedBook(bookDao);
      final book = (await repo.getBook(id))!;
      final res = await repo.updateBook(book.copyWith(title: 'Dune II'));
      expect(res.isSuccess, isTrue);
      expect((await repo.getBook(id))!.title, 'Dune II');
    });

    test('deleteBook removes the book', () async {
      final id = await seedBook(bookDao);
      expect((await repo.deleteBook(id)).isSuccess, isTrue);
      expect(await repo.getBook(id), isNull);
    });
  });

  group('watchRecentEntries (SP-05 detail history)', () {
    test('most recent day first, capped at the limit, mapped to domain',
        () async {
      final id = await seedBook(bookDao, title: 'Dune', totalPages: 412);
      // Three days of reading (oldest → newest).
      await entryDao.upsertForDay(
        bookId: id,
        isoDate: '2026-05-30',
        endPage: 30,
        pagesRead: 30,
        updatedAt: today,
      );
      await entryDao.upsertForDay(
        bookId: id,
        isoDate: '2026-05-31',
        endPage: 60,
        pagesRead: 30,
        updatedAt: today,
      );
      await entryDao.upsertForDay(
        bookId: id,
        isoDate: '2026-06-01',
        endPage: 100,
        pagesRead: 40,
        updatedAt: today,
      );

      final recent = await repo.watchRecentEntries(id, limit: 2).first;

      // Capped to 2, most recent day first; pagesRead/endPage mapped through.
      expect(recent.length, 2);
      expect(recent.first.date, DateTime(2026, 6, 1));
      expect(recent.first.endPage, 100);
      expect(recent.first.pagesRead, 40);
      expect(recent[1].date, DateTime(2026, 5, 31));
    });

    test('only the requested book\'s entries are returned', () async {
      final a = await seedBook(bookDao, title: 'A', totalPages: 300);
      final b = await seedBook(bookDao, title: 'B', totalPages: 300);
      await repo.updateCurrentPage(a, 50, now: today);
      await repo.updateCurrentPage(b, 80, now: today);

      final recentA = await repo.watchRecentEntries(a).first;
      expect(recentA.length, 1);
      expect(recentA.single.endPage, 50);
    });
  });
}

/// Local helper: assert a [Result] is success and equals [expected].
void unwrapEq(Result<int> r, int expected) {
  expect(r.isSuccess, isTrue, reason: r.failureOrNull?.message);
  expect(r.dataOrNull, expected);
}

extension on BookRow {
  /// Convenience for the finished assertion in tests.
  bool isFinishedRow(int total) => currentPage >= total;
}
