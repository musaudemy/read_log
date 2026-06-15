// BookmarksDao specs (Epic C / S1 — TC-C-DAO-001..005).
//
// Real in-memory Drift via `newTestDatabase()` (no mocks): SQL, ordering, the
// reactive watch streams, the delete granularity and the FK cascade are all
// exercised against the live v6 schema.
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/database/app_database.dart';

import '../../helpers/db_harness.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = newTestDatabase());
  tearDown(() async => db.close());

  DateTime at(int second) => DateTime(2026, 6, 12, 9, 0, second);

  Future<int> insertBookmark(
    int bookId, {
    required int charOffset,
    String title = 'mark',
    DateTime? createdAt,
  }) =>
      db.bookmarksDao.insertBookmark(
        BookmarksCompanion.insert(
          bookId: bookId,
          charOffset: charOffset,
          title: title,
          createdAt: createdAt ?? at(0),
        ),
      );

  Future<int> insertHighlight(
    int bookId, {
    required int start,
    required int end,
    int colorId = 0,
    String snippet = 'snip',
    DateTime? createdAt,
  }) =>
      db.bookmarksDao.insertHighlight(
        HighlightsCompanion.insert(
          bookId: bookId,
          startOffset: start,
          endOffset: end,
          colorId: colorId,
          snippet: snippet,
          createdAt: createdAt ?? at(0),
        ),
      );

  test(
      'TC-C-DAO-001: insert + watchBookmarksForBook reads back ordered by '
      'charOffset; other book excluded', () async {
    final bookId = await seedBook(db.bookDao);
    final otherId = await seedBook(db.bookDao, title: 'Other');

    await insertBookmark(
      bookId,
      charOffset: 5000,
      title: 'C',
      createdAt: at(3),
    );
    await insertBookmark(bookId, charOffset: 100, title: 'A', createdAt: at(1));
    await insertBookmark(
      bookId,
      charOffset: 2000,
      title: 'B',
      createdAt: at(2),
    );
    await insertBookmark(otherId, charOffset: 50, title: 'other');

    final list = await db.bookmarksDao.watchBookmarksForBook(bookId).first;
    expect(list.map((b) => b.charOffset), [100, 2000, 5000]);
    expect(list.map((b) => b.title), ['A', 'B', 'C']);
    expect(list.map((b) => b.createdAt), [at(1), at(2), at(3)]);
    // A bookmark for a different book is NOT returned.
    expect(list.every((b) => b.bookId == bookId), isTrue);
  });

  test(
      'TC-C-DAO-002: highlights insert + watch ordered by startOffset; fields '
      'round-trip; colorId in 0..3', () async {
    final bookId = await seedBook(db.bookDao);

    await insertHighlight(
      bookId,
      start: 2000,
      end: 2050,
      colorId: 1,
      snippet: 'second',
    );
    await insertHighlight(
      bookId,
      start: 100,
      end: 140,
      colorId: 0,
      snippet: 'first',
    );

    final list = await db.bookmarksDao.watchHighlightsForBook(bookId).first;
    expect(list.map((h) => h.startOffset), [100, 2000]);
    expect(list.map((h) => h.endOffset), [140, 2050]);
    expect(list.map((h) => h.colorId), [0, 1]);
    expect(list.map((h) => h.snippet), ['first', 'second']);
    expect(list.every((h) => h.colorId >= 0 && h.colorId <= 3), isTrue);
    expect(list.every((h) => h.startOffset < h.endOffset), isTrue);
  });

  test('TC-C-DAO-003: watchBookmarksForBook re-emits on insert + delete',
      () async {
    final bookId = await seedBook(db.bookDao);
    final emissions = <List<int>>[];
    final sub = db.bookmarksDao.watchBookmarksForBook(bookId).listen(
          (rows) => emissions.add(rows.map((r) => r.charOffset).toList()),
        );

    // Let the initial (empty) emission land.
    await pumpEventQueue();
    final id = await insertBookmark(bookId, charOffset: 1234);
    await pumpEventQueue();
    await db.bookmarksDao.deleteBookmark(id);
    await pumpEventQueue();
    await sub.cancel();

    expect(
      emissions,
      containsAllInOrder([
        <int>[],
        [1234],
        <int>[],
      ]),
    );
  });

  test('TC-C-DAO-004: deleteById removes exactly one row, leaves siblings',
      () async {
    final bookId = await seedBook(db.bookDao);
    final a = await insertBookmark(bookId, charOffset: 100, title: 'A');
    final b = await insertBookmark(bookId, charOffset: 200, title: 'B');
    final c = await insertBookmark(bookId, charOffset: 300, title: 'C');

    await db.bookmarksDao.deleteBookmark(b);
    final list = await db.bookmarksDao.watchBookmarksForBook(bookId).first;
    expect(list.map((r) => r.id), [a, c]);
    expect(list, hasLength(2));

    // Same granularity for highlights.
    final h1 = await insertHighlight(bookId, start: 10, end: 20);
    final h2 = await insertHighlight(bookId, start: 30, end: 40);
    await db.bookmarksDao.deleteHighlight(h1);
    final hs = await db.bookmarksDao.watchHighlightsForBook(bookId).first;
    expect(hs.map((r) => r.id), [h2]);
  });

  test(
      'TC-C-DAO-005: deleting a Book CASCADE-deletes its bookmarks + highlights; '
      'a second book is untouched', () async {
    expect(await foreignKeysEnabled(db), isTrue);
    final bookId = await seedBook(db.bookDao);
    final otherId = await seedBook(db.bookDao, title: 'Other');

    await insertBookmark(bookId, charOffset: 100);
    await insertBookmark(bookId, charOffset: 200);
    await insertHighlight(bookId, start: 10, end: 20);
    await insertHighlight(bookId, start: 30, end: 40);
    await insertBookmark(otherId, charOffset: 999);
    await insertHighlight(otherId, start: 1, end: 2);

    // Delete the first book.
    await (db.delete(db.books)..where((b) => b.id.equals(bookId))).go();

    expect(await db.bookmarksDao.watchBookmarksForBook(bookId).first, isEmpty);
    expect(await db.bookmarksDao.watchHighlightsForBook(bookId).first, isEmpty);
    // The second book's rows survive.
    expect(
      await db.bookmarksDao.watchBookmarksForBook(otherId).first,
      hasLength(1),
    );
    expect(
      await db.bookmarksDao.watchHighlightsForBook(otherId).first,
      hasLength(1),
    );
  });
}
