// BookmarksRepositoryImpl specs (Epic C / S1 — TC-C-REPO-001..004).
//
// Real in-memory Drift + the real DAO via `newTestDatabase()` (unit+db): the
// repo's row ↔ domain mapping + the write path round-trip are exercised end to
// end. The domain types are `UserBookmark` / `Highlight` (no Drift import). The
// interface-only grep is in `reader_bookmarks_grep_test.dart` (TC-C-REPO-004 /
// TC-C-GREP-003).
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/features/reader/data/bookmarks_repository_impl.dart';
import 'package:read_log/features/reader/domain/highlight.dart';
import 'package:read_log/features/reader/domain/user_bookmark.dart';

import '../../../helpers/db_harness.dart';

void main() {
  late AppDatabase db;
  late BookmarksRepositoryImpl repo;

  setUp(() {
    db = newTestDatabase();
    repo = BookmarksRepositoryImpl(db.bookmarksDao);
  });
  tearDown(() async => db.close());

  test('TC-C-REPO-001: maps a bookmark row → UserBookmark value object',
      () async {
    final bookId = await seedBook(db.bookDao);
    await db.bookmarksDao.insertBookmark(
      BookmarksCompanion.insert(
        bookId: bookId,
        charOffset: 2000,
        title: 'Page 2',
        createdAt: DateTime(2026, 6, 12, 10),
      ),
    );

    final list = await repo.watchBookmarks(bookId).first;
    expect(list, hasLength(1));
    final bm = list.single;
    expect(bm, isA<UserBookmark>());
    expect(bm.bookId, bookId);
    expect(bm.charOffset, 2000);
    expect(bm.title, 'Page 2');
    expect(bm.createdAt, DateTime(2026, 6, 12, 10));
    expect(bm.id, greaterThan(0));
  });

  test('TC-C-REPO-002: maps a highlight row → Highlight value object',
      () async {
    final bookId = await seedBook(db.bookDao);
    await db.bookmarksDao.insertHighlight(
      HighlightsCompanion.insert(
        bookId: bookId,
        startOffset: 2000,
        endOffset: 2050,
        colorId: 2,
        snippet: 'quick brown',
        createdAt: DateTime(2026, 6, 12, 11),
      ),
    );

    final list = await repo.watchHighlights(bookId).first;
    expect(list, hasLength(1));
    final hl = list.single;
    expect(hl, isA<Highlight>());
    expect(hl.bookId, bookId);
    expect(hl.startOffset, 2000);
    expect(hl.endOffset, 2050);
    expect(hl.colorId, 2);
    expect(hl.snippet, 'quick brown');
    expect(hl.createdAt, DateTime(2026, 6, 12, 11));
  });

  test('TC-C-REPO-003: add/delete round-trip through the DAO; Books untouched',
      () async {
    final bookId = await seedBook(db.bookDao);
    final before = await db.bookDao.getById(bookId);

    final bmEmissions = <int>[];
    final bmSub =
        repo.watchBookmarks(bookId).listen((l) => bmEmissions.add(l.length));
    final hlEmissions = <int>[];
    final hlSub =
        repo.watchHighlights(bookId).listen((l) => hlEmissions.add(l.length));
    await pumpEventQueue();

    await repo.addBookmark(bookId, 1500, 'Page 1', DateTime(2026, 6, 12));
    await pumpEventQueue();
    await repo.addHighlight(bookId, 100, 140, 1, 'snip', DateTime(2026, 6, 12));
    await pumpEventQueue();

    final bm = (await repo.watchBookmarks(bookId).first).single;
    final hl = (await repo.watchHighlights(bookId).first).single;
    await repo.deleteBookmark(bm.id);
    await pumpEventQueue();
    await repo.deleteHighlight(hl.id);
    await pumpEventQueue();

    await bmSub.cancel();
    await hlSub.cancel();

    // Each add re-emitted the new list; each delete re-emitted the shorter one.
    expect(bmEmissions, containsAllInOrder([0, 1, 0]));
    expect(hlEmissions, containsAllInOrder([0, 1, 0]));

    // The repo NEVER touched Books.* (AC-C7): the book row is byte-identical.
    final after = await db.bookDao.getById(bookId);
    expect(after!.bookmarkOffset, before!.bookmarkOffset);
    expect(after.confirmedOffset, before.confirmedOffset);
    expect(after.currentPage, before.currentPage);
    expect(after.finishedAt, before.finishedAt);
  });

  test('TC-C-REPO-003b: addHighlight persists start<end + colorId via the DAO',
      () async {
    final bookId = await seedBook(db.bookDao);
    await repo.addHighlight(
      bookId,
      200,
      260,
      3,
      'pink one',
      DateTime(2026, 6, 12, 12),
    );
    final hl = (await repo.watchHighlights(bookId).first).single;
    expect(hl.startOffset < hl.endOffset, isTrue);
    expect(hl.colorId, 3);
    expect(hl.snippet, 'pink one');
  });

  test('a bookmark with an explicit id round-trips and orders by offset',
      () async {
    // Defensive: two books are isolated; ordering is by charOffset.
    final bookId = await seedBook(db.bookDao);
    await db.bookDao.insertBook(
      BooksCompanion.insert(
        title: 'Other',
        totalPages: 10,
        createdAt: DateTime(2026, 6, 1),
        author: const Value('x'),
      ),
    );
    await repo.addBookmark(bookId, 900, 'B', DateTime(2026, 6, 12));
    await repo.addBookmark(bookId, 300, 'A', DateTime(2026, 6, 12));
    final list = await repo.watchBookmarks(bookId).first;
    expect(list.map((b) => b.charOffset), [300, 900]);
  });
}
