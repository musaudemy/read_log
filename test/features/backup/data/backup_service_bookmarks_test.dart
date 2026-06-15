// Backup round-trip for the new bookmarks + highlights tables (Epic C / AC-NF —
// TC-C-BACKUP-001/002).
//
// The generic schema-driven snapshot auto-covers the v6 tables (no backup-code
// change). Real in-memory Drift + a real temp `books/` dir (no mocks), mirroring
// `backup_service_v3_test.dart`: export → wipe → import must restore every
// bookmark/highlight column, and the cascade FK must survive the restore.
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/features/backup/data/backup_service.dart';
import 'package:read_log/features/books/data/book_file_store.dart';

import '../../../helpers/db_harness.dart';

void main() {
  late AppDatabase db;
  late Directory booksRoot;
  late Directory booksDir;
  late BookFileStore fileStore;
  late BackupService service;

  final clock = DateTime(2026, 6, 12, 9);
  final fb2Bytes = utf8.encode('<FictionBook>seed</FictionBook>');

  setUp(() {
    db = newTestDatabase();
    booksRoot = Directory.systemTemp.createTempSync('readlog_bm_bk_');
    booksDir = Directory(p.join(booksRoot.path, 'books'));
    fileStore = BookFileStore(booksDir: booksDir, newId: () => 'unused');
    service = BackupService(db, fileStore, clock: () => clock);
  });

  tearDown(() async {
    await db.close();
    if (booksRoot.existsSync()) booksRoot.deleteSync(recursive: true);
  });

  Future<int> seedBookWithFile({String relPath = 'book-1.fb2'}) async {
    await booksDir.create(recursive: true);
    await File(p.join(booksDir.path, relPath)).writeAsBytes(fb2Bytes);
    return db.bookDao.insertBook(
      BooksCompanion.insert(
        title: 'War and Peace',
        author: const Value('Leo Tolstoy'),
        totalPages: 100,
        createdAt: DateTime(2026, 6, 1),
        uuid: Value('uuid-$relPath'),
        format: const Value('fb2'),
        filePath: Value(relPath),
        fileHash: Value('hash-$relPath'),
        totalChars: const Value(90000),
      ),
    );
  }

  Future<int> count(String table) async {
    final row =
        await db.customSelect('SELECT COUNT(*) AS c FROM $table').getSingle();
    return row.read<int>('c');
  }

  test('TC-C-BACKUP-001: export → import round-trips bookmarks + highlights',
      () async {
    final bookId = await seedBookWithFile();
    await db.bookmarksDao.insertBookmark(
      BookmarksCompanion.insert(
        bookId: bookId,
        charOffset: 1500,
        title: 'Page 2',
        createdAt: DateTime(2026, 6, 10, 8),
      ),
    );
    await db.bookmarksDao.insertBookmark(
      BookmarksCompanion.insert(
        bookId: bookId,
        charOffset: 6000,
        title: 'the quick brown',
        createdAt: DateTime(2026, 6, 11, 8),
      ),
    );
    await db.bookmarksDao.insertHighlight(
      HighlightsCompanion.insert(
        bookId: bookId,
        startOffset: 2000,
        endOffset: 2050,
        colorId: 2,
        snippet: 'quick brown',
        createdAt: DateTime(2026, 6, 11, 9),
      ),
    );
    await db.bookmarksDao.insertHighlight(
      HighlightsCompanion.insert(
        bookId: bookId,
        startOffset: 4000,
        endOffset: 4100,
        colorId: 3,
        snippet: 'fox jumps',
        createdAt: DateTime(2026, 6, 11, 10),
      ),
    );

    final zip = await service.exportToBytes();

    // Wipe DB + files entirely.
    await db.customStatement('DELETE FROM highlights');
    await db.customStatement('DELETE FROM bookmarks');
    await db.customStatement('DELETE FROM reading_entries');
    await db.customStatement('DELETE FROM books');
    if (booksDir.existsSync()) booksDir.deleteSync(recursive: true);

    await service.importFromBytes(zip);

    // Both tables fully restored.
    expect(await count('bookmarks'), 2);
    expect(await count('highlights'), 2);

    final marks = await db.bookmarksDao.watchBookmarksForBook(bookId).first;
    expect(marks.map((m) => m.charOffset), [1500, 6000]);
    expect(marks.map((m) => m.title), ['Page 2', 'the quick brown']);
    expect(
      marks.map((m) => m.createdAt),
      [DateTime(2026, 6, 10, 8), DateTime(2026, 6, 11, 8)],
    );

    final hls = await db.bookmarksDao.watchHighlightsForBook(bookId).first;
    expect(hls.map((h) => h.startOffset), [2000, 4000]);
    expect(hls.map((h) => h.endOffset), [2050, 4100]);
    expect(hls.map((h) => h.colorId), [2, 3]);
    expect(hls.map((h) => h.snippet), ['quick brown', 'fox jumps']);
  });

  test('TC-C-BACKUP-002: a CASCADE on a restored book still holds post-import',
      () async {
    final bookId = await seedBookWithFile();
    final otherId = await seedBookWithFile(relPath: 'book-2.fb2');
    await db.bookmarksDao.insertBookmark(
      BookmarksCompanion.insert(
        bookId: bookId,
        charOffset: 100,
        title: 'A',
        createdAt: DateTime(2026, 6, 10),
      ),
    );
    await db.bookmarksDao.insertHighlight(
      HighlightsCompanion.insert(
        bookId: bookId,
        startOffset: 10,
        endOffset: 20,
        colorId: 0,
        snippet: 'x',
        createdAt: DateTime(2026, 6, 10),
      ),
    );
    await db.bookmarksDao.insertBookmark(
      BookmarksCompanion.insert(
        bookId: otherId,
        charOffset: 999,
        title: 'keep',
        createdAt: DateTime(2026, 6, 10),
      ),
    );

    final zip = await service.exportToBytes();
    await db.customStatement('DELETE FROM highlights');
    await db.customStatement('DELETE FROM bookmarks');
    await db.customStatement('DELETE FROM books');
    if (booksDir.existsSync()) booksDir.deleteSync(recursive: true);
    await service.importFromBytes(zip);

    // The cascade FK was RECREATED by the schema (not just the rows): deleting
    // the restored book empties its bookmarks/highlights; the other book's
    // survive.
    expect(await foreignKeysEnabled(db), isTrue);
    await (db.delete(db.books)..where((b) => b.id.equals(bookId))).go();
    expect(await db.bookmarksDao.watchBookmarksForBook(bookId).first, isEmpty);
    expect(await db.bookmarksDao.watchHighlightsForBook(bookId).first, isEmpty);
    expect(
      await db.bookmarksDao.watchBookmarksForBook(otherId).first,
      hasLength(1),
    );
  });
}
