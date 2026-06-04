// ReadingEntryDao specs — entries, upsert idempotency, aggregation
// (test-specs §4.2, §4.3, §4.7-open partial). In-memory Drift, real DB.
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/book_dao.dart';
import 'package:read_log/core/database/daos/reading_entry_dao.dart';

import '../../helpers/db_harness.dart';

void main() {
  late AppDatabase db;
  late BookDao bookDao;
  late ReadingEntryDao dao;
  final now = DateTime(2026, 6, 1, 9);

  setUp(() {
    db = newTestDatabase();
    bookDao = db.bookDao;
    dao = db.readingEntryDao;
  });

  tearDown(() async => db.close());

  Future<void> upsert(int bookId, String date, int endPage, int pages) =>
      dao.upsertForDay(
        bookId: bookId,
        isoDate: date,
        endPage: endPage,
        pagesRead: pages,
        updatedAt: now,
      );

  group('entries + upsert idempotency', () {
    test('TC-DAO-E-001 upsert inserts one row', () async {
      final book = await seedBook(bookDao);
      await upsert(book, '2026-06-01', 60, 40);
      final entry = await dao.entryForDay(book, '2026-06-01');
      expect(entry, isNotNull);
      expect(entry!.endPage, 60);
      expect(entry.pagesRead, 40);
    });

    test('TC-DAO-E-002 multi-edit same day -> exactly ONE row, values updated',
        () async {
      final book = await seedBook(bookDao);
      await upsert(book, '2026-06-01', 60, 40);
      await upsert(book, '2026-06-01', 90, 70);
      await upsert(book, '2026-06-01', 80, 60); // third edit

      final inRange =
          await dao.watchEntriesInRange('2026-06-01', '2026-06-01').first;
      expect(inRange.length, 1, reason: 'UNIQUE(bookId,date) collapses to one');
      expect(inRange.single.endPage, 80);
      expect(inRange.single.pagesRead, 60);
    });

    test('TC-DAO-E-003 latestEntryBefore returns most recent prior date',
        () async {
      final book = await seedBook(bookDao);
      await upsert(book, '2026-05-30', 30, 30);
      await upsert(book, '2026-06-01', 60, 30);
      final prior = await dao.latestEntryBefore(book, '2026-06-01');
      expect(prior, isNotNull);
      expect(prior!.date, '2026-05-30');
      expect(prior.endPage, 30);
    });

    test('TC-DAO-E-004 latestEntryBefore null when no prior entry', () async {
      final book = await seedBook(bookDao);
      await upsert(book, '2026-06-01', 60, 60);
      expect(await dao.latestEntryBefore(book, '2026-06-01'), isNull);
    });

    test('TC-DAO-E-005 raw duplicate (book,date) violates UNIQUE', () async {
      final book = await seedBook(bookDao);
      await dao.into(dao.readingEntries).insert(
            ReadingEntriesCompanion.insert(
              bookId: book,
              date: '2026-06-01',
              endPage: 60,
              pagesRead: 40,
              updatedAt: now,
            ),
          );
      expect(
        () => dao.into(dao.readingEntries).insert(
              ReadingEntriesCompanion.insert(
                bookId: book,
                date: '2026-06-01',
                endPage: 90,
                pagesRead: 70,
                updatedAt: now,
              ),
            ),
        throwsA(anything),
      );
    });
  });

  group('aggregation (SUM / GROUP BY)', () {
    // Seed: bookA 05-31=20, 06-01=35 ; bookB 06-01=10.
    late int bookA;
    late int bookB;

    setUp(() async {
      bookA = await seedBook(bookDao, title: 'A');
      bookB = await seedBook(bookDao, title: 'B');
      await upsert(bookA, '2026-05-31', 20, 20);
      await upsert(bookA, '2026-06-01', 55, 35);
      await upsert(bookB, '2026-06-01', 10, 10);
    });

    test('TC-DAO-AGG-001 sumPagesInRange today = 45', () async {
      expect(await dao.sumPagesInRange('2026-06-01', '2026-06-01'), 45);
    });

    test('TC-DAO-AGG-002 sumByBookInRange today = {A:35, B:10}', () async {
      final rows = await dao.sumByBookInRange('2026-06-01', '2026-06-01');
      final map = {for (final r in rows) r.bookId: r.pages};
      expect(map, {bookA: 35, bookB: 10});
    });

    test('TC-DAO-AGG-003 sumByDateInRange week sparse map', () async {
      final rows = await dao.sumByDateInRange('2026-05-26', '2026-06-01');
      final map = {for (final r in rows) r.date: r.pages};
      expect(map, {'2026-05-31': 20, '2026-06-01': 45});
    });

    test('TC-DAO-AGG-004 sumPagesInRange week = 65', () async {
      expect(await dao.sumPagesInRange('2026-05-26', '2026-06-01'), 65);
    });

    test('TC-DAO-AGG-005 sumByBookInRange week = {A:55, B:10}', () async {
      final rows = await dao.sumByBookInRange('2026-05-26', '2026-06-01');
      final map = {for (final r in rows) r.bookId: r.pages};
      expect(map, {bookA: 55, bookB: 10});
      // descending by pages
      expect(rows.first.bookId, bookA);
    });

    test('TC-DAO-AGG-006 empty range -> 0, no nulls leak', () async {
      expect(await dao.sumPagesInRange('2026-04-01', '2026-04-30'), 0);
      expect(await dao.sumByDateInRange('2026-04-01', '2026-04-30'), isEmpty);
      expect(await dao.sumByBookInRange('2026-04-01', '2026-04-30'), isEmpty);
    });

    test('TC-DAO-AGG-007 multi-edit counts the day ONCE', () async {
      // Re-edit bookA today 35 -> 50; period SUM must reflect 50, not 35+50.
      await upsert(bookA, '2026-06-01', 70, 50);
      final today = await dao.sumPagesInRange('2026-06-01', '2026-06-01');
      final week = await dao.sumPagesInRange('2026-05-26', '2026-06-01');
      expect(today, 60); // 50 + 10
      expect(week, 80); // 20 + 50 + 10
    });

    test('distinctEntryDates ascending, deduped across books', () async {
      expect(
        await dao.distinctEntryDates(),
        ['2026-05-31', '2026-06-01'],
      );
    });
  });

  group('reactivity', () {
    test('TC-DAO-REACT-002 watchSumPagesInRange emits updated sum on upsert',
        () async {
      final book = await seedBook(bookDao);
      final stream = dao.watchSumPagesInRange('2026-06-01', '2026-06-01');
      // Drain emissions into a list so we observe reactivity deterministically
      // regardless of stream coalescing under fast back-to-back writes.
      final seen = <int>[];
      final sub = stream.listen(seen.add);
      addTearDown(sub.cancel);
      // Let the initial (empty) snapshot land.
      await pumpEventQueue();
      expect(seen.last, 0);

      await upsert(book, '2026-06-01', 40, 40);
      await pumpEventQueue();
      expect(seen.last, 40, reason: 'sum stream re-emits after the write');
    });
  });
}
