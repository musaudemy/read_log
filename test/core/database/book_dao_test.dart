// BookDao specs — in-memory Drift (test-specs §4.1, §4.4, §4.5).
// Hide drift's `isNull`/`isNotNull` so matcher's win in `expect(...)`.
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/book_dao.dart';
import 'package:read_log/core/database/daos/reading_entry_dao.dart';

import '../../helpers/db_harness.dart';

void main() {
  late AppDatabase db;
  late BookDao dao;
  late ReadingEntryDao entryDao;

  setUp(() {
    db = newTestDatabase();
    dao = db.bookDao;
    entryDao = db.readingEntryDao;
  });

  tearDown(() async => db.close());

  group('BookDao CRUD', () {
    test('TC-DAO-B-001 insert assigns id + applies defaults', () async {
      final id = await dao.insertBook(
        BooksCompanion.insert(
          title: 'Dune',
          totalPages: 412,
          createdAt: DateTime(2026, 6, 1),
        ),
      );
      final book = await dao.getById(id);
      expect(book, isNotNull);
      expect(book!.author, ''); // default
      expect(book.startPage, 0); // default
      expect(book.currentPage, 0); // default
      expect(book.finishedAt, isNull); // default
      expect(book.totalPages, 412);
    });

    test('TC-DAO-B-002 getById returns book; unknown id -> null', () async {
      final id = await seedBook(dao);
      expect((await dao.getById(id))!.title, 'Dune');
      expect(await dao.getById(999), isNull);
    });

    test('TC-DAO-B-003 update persists; other fields unchanged', () async {
      final id = await seedBook(dao);
      await dao.updateById(
        id,
        const BooksCompanion(title: Value('Dune (Deluxe)')),
      );
      final book = await dao.getById(id);
      expect(book!.title, 'Dune (Deluxe)');
      expect(book.author, 'Frank Herbert'); // unchanged
      expect(book.totalPages, 412); // unchanged
    });

    test('TC-DAO-B-004 delete removes row + drops from active stream',
        () async {
      final id = await seedBook(dao);
      await dao.deleteBook(id);
      expect(await dao.getById(id), isNull);
      expect(await dao.watchActiveBooks().first, isEmpty);
    });

    test('TC-DAO-B-005 active vs all streams', () async {
      final activeId = await seedBook(dao, title: 'Dune');
      final finishedId =
          await seedBook(dao, title: 'Animal Farm', totalPages: 112);
      await dao.updateById(
        finishedId,
        BooksCompanion(finishedAt: Value(DateTime(2026, 6, 1))),
      );

      final active = await dao.watchActiveBooks().first;
      final all = await dao.watchAllBooks().first;
      final finished = await dao.watchFinishedBooks().first;

      expect(active.map((b) => b.id), [activeId]);
      expect(finished.map((b) => b.id), [finishedId]);
      expect(all.map((b) => b.id).toSet(), {activeId, finishedId});
    });

    test('TC-DAO-B-006 updateById sets currentPage', () async {
      final id = await seedBook(dao);
      await dao.updateById(id, const BooksCompanion(currentPage: Value(60)));
      expect((await dao.getById(id))!.currentPage, 60);
    });
  });

  group('FK cascade (PRAGMA foreign_keys ON)', () {
    test('foreign_keys pragma is ON', () async {
      expect(await foreignKeysEnabled(db), isTrue);
    });

    test('TC-DAO-CASCADE-001 delete book cascades its entries', () async {
      final bookId = await seedBook(dao);
      for (final d in ['2026-05-30', '2026-05-31', '2026-06-01']) {
        await entryDao.upsertForDay(
          bookId: bookId,
          isoDate: d,
          endPage: 10,
          pagesRead: 10,
          updatedAt: DateTime(2026, 6, 1),
        );
      }
      expect((await entryDao.distinctEntryDates()).length, 3);

      await dao.deleteBook(bookId);

      // No orphan entries remain.
      expect(await entryDao.distinctEntryDates(), isEmpty);
      expect(
        await entryDao.watchEntriesInRange('2000-01-01', '2999-12-31').first,
        isEmpty,
      );
    });

    test('TC-DAO-CASCADE-002 deleting one book leaves the others entries',
        () async {
      final a = await seedBook(dao, title: 'A');
      final b = await seedBook(dao, title: 'B');
      for (final d in ['2026-05-30', '2026-05-31', '2026-06-01']) {
        await entryDao.upsertForDay(
          bookId: a,
          isoDate: d,
          endPage: 5,
          pagesRead: 5,
          updatedAt: DateTime(2026, 6, 1),
        );
      }
      for (final d in ['2026-05-31', '2026-06-01']) {
        await entryDao.upsertForDay(
          bookId: b,
          isoDate: d,
          endPage: 7,
          pagesRead: 7,
          updatedAt: DateTime(2026, 6, 1),
        );
      }

      await dao.deleteBook(a);

      final remaining =
          await entryDao.watchEntriesInRange('2000-01-01', '2999-12-31').first;
      expect(remaining.every((e) => e.bookId == b), isTrue);
      expect(remaining.length, 2); // book B untouched
    });
  });

  group('Reactivity (streams emit on writes)', () {
    test('TC-DAO-REACT-001 watchActiveBooks emits new list after insert',
        () async {
      final seen = <List<BookRow>>[];
      final sub = dao.watchActiveBooks().listen(seen.add);
      addTearDown(sub.cancel);
      await pumpEventQueue();
      expect(seen.last, isEmpty); // initial snapshot

      await seedBook(dao);
      await pumpEventQueue();
      expect(seen.last.map((b) => b.title), ['Dune']); // re-emitted with insert
    });

    test('TC-DAO-REACT-003 finishing moves book active -> finished', () async {
      final id = await seedBook(dao, title: 'Animal Farm', totalPages: 112);
      await seedBook(dao, title: 'Dune'); // keep active list non-empty

      final activeSeen = <List<BookRow>>[];
      final finishedSeen = <List<BookRow>>[];
      final subA = dao.watchActiveBooks().listen(activeSeen.add);
      final subF = dao.watchFinishedBooks().listen(finishedSeen.add);
      addTearDown(subA.cancel);
      addTearDown(subF.cancel);
      await pumpEventQueue();
      expect(activeSeen.last.any((b) => b.id == id), isTrue);

      await dao.updateById(
        id,
        BooksCompanion(
          currentPage: const Value(112),
          finishedAt: Value(DateTime(2026, 6, 1)),
        ),
      );
      await pumpEventQueue();

      expect(activeSeen.last.every((b) => b.id != id), isTrue); // gone active
      expect(finishedSeen.last.any((b) => b.id == id), isTrue); // now finished
    });
  });
}
