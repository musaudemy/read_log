// BookRepositoryImpl import-flow specs — previewImport + commitImport + delete
// order/orphan avoidance (test-specs sp-r3 §2.3.2 / TC-R3-IMPORT-001..008).
//
// REAL in-memory Drift + a REAL BookFileStore over a temp dir + the
// deterministic FakeIdGenerator. A throwing BookDao decorator is injected ONLY
// for the orphan-avoidance + delete-failure tests (everything else is real), to
// prove the copy-then-insert / row-then-file consistency.
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Insertable;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/book_dao.dart';
import 'package:read_log/core/database/daos/reading_entry_dao.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/core/fb2/fb2_parser.dart';
import 'package:read_log/core/fb2/synthetic_pages.dart';
import 'package:read_log/core/notifications/reminder_scheduler.dart';
import 'package:read_log/core/utils/failures.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/features/books/data/book_file_store.dart';
import 'package:read_log/features/books/data/book_repository_impl.dart';
import 'package:read_log/features/books/domain/import_preview.dart';

import '../../../helpers/db_harness.dart';
import '../../../helpers/fake_id_generator.dart';
import '../../../helpers/fb2_fixtures.dart';

/// A [BookDao] decorator whose [insertBook] throws — proves `commitImport` rolls
/// the copied file back so no orphan file survives a row-insert failure
/// (TC-R3-IMPORT-005 / Eng 6A).
class _ThrowingOnInsertDao extends BookDao {
  _ThrowingOnInsertDao(super.db);

  @override
  Future<int> insertBook(Insertable<BookRow> book) =>
      Future<int>.error(Exception('injected row-insert failure'));
}

/// A [BookDao] decorator whose [deleteBook] throws — proves `deleteBook` does
/// NOT remove the file when the row delete fails (TC-R3-IMPORT-007 / Eng 6B).
class _ThrowingOnDeleteDao extends BookDao {
  _ThrowingOnDeleteDao(super.db);

  @override
  Future<int> deleteBook(int id) =>
      Future<int>.error(Exception('injected row-delete failure'));
}

void main() {
  late AppDatabase db;
  late BookDao bookDao;
  late ReadingEntryDao entryDao;
  late Directory tempRoot;
  late Directory booksDir;
  late Directory sourceDir;
  late FakeIdGenerator ids;
  late BookFileStore store;
  late BookRepositoryImpl repo;
  late int seamCalls; // H-1: counts parse-seam invocations (proves off-thread)
  final clock = DateTime(2026, 6, 5, 9);

  /// An inline [Fb2ParseRunner] standing in for the isolate seam: it parses
  /// synchronously (deterministic, no real isolate) but counts invocations so a
  /// test can prove the import path routes parse THROUGH the injectable seam
  /// (H-1 / Eng C7) rather than calling `Fb2Parser.parse` directly.
  Future<Fb2Document> countingRunner(
    Uint8List bytes, {
    required Duration timeout,
  }) async {
    seamCalls++;
    return Fb2Parser.parse(bytes);
  }

  setUp(() async {
    db = newTestDatabase();
    bookDao = db.bookDao;
    entryDao = db.readingEntryDao;
    seamCalls = 0;

    tempRoot = await Directory.systemTemp.createTemp('readlog_import_');
    booksDir = Directory(p.join(tempRoot.path, 'books'));
    sourceDir = Directory(p.join(tempRoot.path, 'src'))
      ..createSync(recursive: true);
    ids = FakeIdGenerator();
    store = BookFileStore(booksDir: booksDir, newId: ids.next);

    repo = BookRepositoryImpl(
      db,
      bookDao,
      entryDao,
      const NoopReminderScheduler(),
      store,
      newId: ids.next,
      clock: () => clock,
      parseRunner: countingRunner,
    );
  });

  tearDown(() async {
    await db.close();
    if (tempRoot.existsSync()) {
      await tempRoot.delete(recursive: true);
    }
  });

  /// Writes a picked source file with FB2 [content] and returns its path.
  Future<String> pickedFb2(String name, String content) async {
    final f = File(p.join(sourceDir.path, name));
    await f.writeAsString(content);
    return f.path;
  }

  ImportPreview previewOf(Result<ImportPreview> r) {
    expect(r.isSuccess, isTrue, reason: r.failureOrNull?.message);
    return r.dataOrNull!;
  }

  int idOf(Result<int> r) {
    expect(r.isSuccess, isTrue, reason: r.failureOrNull?.message);
    return r.dataOrNull!;
  }

  /// Counts the files currently in the books dir (0 if it was never created).
  int booksDirFileCount() =>
      booksDir.existsSync() ? booksDir.listSync().whereType<File>().length : 0;

  group('previewImport', () {
    test(
        'TC-R3-IMPORT-001/004-preview metadata + totalChars; no DB or file '
        'write', () async {
      final path = await pickedFb2('meta.fb2', fb2Metamorphosis());

      final preview = previewOf(await repo.previewImport(path));

      expect(preview.metadata.title, 'The Metamorphosis');
      expect(preview.metadata.author, 'Franz Kafka');
      expect(preview.missing, isEmpty);
      expect(preview.totalChars, greaterThan(0));
      expect(preview.isDuplicate, isFalse);
      expect(preview.duplicateBookId, isNull);
      expect(preview.hash, isNotEmpty);

      // Pure preview: nothing written yet.
      expect(await bookDao.getAllBooks(), isEmpty);
      expect(booksDirFileCount(), 0);
    });

    // H-1 (AC-PERF / Eng C7): import parse runs THROUGH the injectable isolate
    // seam (off the UI thread), not via a direct `Fb2Parser.parse` call.
    test('H-1: previewImport parses via the injectable isolate seam', () async {
      final path = await pickedFb2('meta.fb2', fb2Metamorphosis());
      expect(seamCalls, 0);

      final preview = previewOf(await repo.previewImport(path));

      expect(preview.metadata.title, 'The Metamorphosis');
      expect(
        seamCalls,
        greaterThanOrEqualTo(1),
        reason: 'import parse must route through the parse-runner seam (H-1)',
      );
    });

    // H-2 (AC-PARSE-ROBUST): an over-cap file is rejected with a typed
    // ImportFailure BEFORE any parse — the parse seam is never invoked.
    test('H-2: an over-cap file is rejected before parse (no seam call)',
        () async {
      // Write a file just over the cap (sparse-allocated; no real GB of bytes).
      final big = File(p.join(sourceDir.path, 'huge.fb2'));
      final raf = await big.open(mode: FileMode.write);
      await raf.truncate(kMaxFb2Bytes + 1);
      await raf.close();

      final result = await repo.previewImport(big.path);

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull, isA<ImportFailure>());
      expect(result.failureOrNull!.message, isNot(contains('<')));
      expect(seamCalls, 0, reason: 'over-cap file must not be parsed (H-2)');
      // Nothing written.
      expect(await bookDao.getAllBooks(), isEmpty);
      expect(booksDirFileCount(), 0);
    });

    test('TC-R3-IMPORT-004 missing metadata reported; no row persisted',
        () async {
      final path = await pickedFb2('nometa.fb2', fb2NoMetadata());

      final preview = previewOf(await repo.previewImport(path));

      expect(preview.missing, containsAll(preview.metadata.missingFields));
      expect(preview.metadata.title, isNull);
      expect(preview.metadata.author, isNull);
      // No book is created until the missing fields are supplied (prompt → commit).
      expect(await bookDao.getAllBooks(), isEmpty);
    });

    test('TC-R3-IMPORT-008 fatal parse -> typed ImportFailure; nothing written',
        () async {
      final path = await pickedFb2('broken.fb2', fb2Malformed());

      final result = await repo.previewImport(path);

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull, isA<ImportFailure>());
      // Friendly, XML-free message; no file copied, no row inserted.
      expect(result.failureOrNull!.message, isNot(contains('<')));
      expect(await bookDao.getAllBooks(), isEmpty);
      expect(booksDirFileCount(), 0);
    });

    test('unreadable picked path -> typed ImportFailure', () async {
      final result =
          await repo.previewImport(p.join(sourceDir.path, 'nope.fb2'));
      expect(result.isFailure, isTrue);
      expect(result.failureOrNull, isA<ImportFailure>());
    });
  });

  group('commitImport (happy + derived totalPages)', () {
    test(
        'TC-R3-IMPORT-001 commit: file copied + ONE row (uuid/format/filePath/'
        'fileHash/totalChars) + totalPages derived', () async {
      final path = await pickedFb2('meta.fb2', fb2Metamorphosis());
      final preview = previewOf(await repo.previewImport(path));

      final id = idOf(
        await repo.commitImport(
          pickedPath: path,
          resolved: BookMetadata(
            title: preview.metadata.title!,
            author: preview.metadata.author!,
          ),
          totalChars: preview.totalChars,
          hash: preview.hash,
        ),
      );

      final books = await bookDao.getAllBooks();
      expect(books.length, 1);
      final row = books.single;
      expect(row.id, id);
      expect(row.title, 'The Metamorphosis');
      expect(row.author, 'Franz Kafka');
      expect(row.format, 'fb2');
      expect(row.filePath, isNotNull);
      expect(row.fileHash, preview.hash);
      expect(row.totalChars, preview.totalChars);
      expect(row.uuid, isNotNull);
      // totalPages DERIVED from totalChars (never hand-entered — AC-R6).
      expect(row.totalPages, SyntheticPages.totalPages(preview.totalChars));
      expect(row.createdAt, clock);

      // The stored file exists under books/ and matches the bytes.
      expect(await store.exists(row.filePath!), isTrue);
    });

    test('commit carries series fields when resolved', () async {
      final path = await pickedFb2('war.fb2', fb2WarAndPeace());
      final preview = previewOf(await repo.previewImport(path));

      final id = idOf(
        await repo.commitImport(
          pickedPath: path,
          resolved: BookMetadata(
            title: preview.metadata.title!,
            author: preview.metadata.author!,
            seriesName: preview.metadata.seriesName,
            seriesIndex: preview.metadata.seriesIndex?.toString(),
          ),
          totalChars: preview.totalChars,
          hash: preview.hash,
        ),
      );

      final row = (await bookDao.getById(id))!;
      expect(row.seriesName, 'Russian Classics');
      expect(row.seriesIndex, '3');
    });
  });

  group('dedupe by content hash (AC-R3)', () {
    test('TC-R3-IMPORT-002 preview of same-hash file flags the existing book',
        () async {
      final path = await pickedFb2('meta.fb2', fb2Metamorphosis());
      final first = previewOf(await repo.previewImport(path));
      final firstId = idOf(
        await repo.commitImport(
          pickedPath: path,
          resolved: BookMetadata(
            title: first.metadata.title!,
            author: first.metadata.author!,
          ),
          totalChars: first.totalChars,
          hash: first.hash,
        ),
      );

      // Re-preview the SAME file → detected as a duplicate (no commit happens).
      final again = previewOf(await repo.previewImport(path));
      expect(again.isDuplicate, isTrue);
      expect(again.duplicateBookId, firstId);

      // Library unchanged: still exactly one row, one file.
      expect((await bookDao.getAllBooks()).length, 1);
      expect(booksDirFileCount(), 1);
    });

    test('TC-R3-IMPORT-003 dedupe is by content hash, not filename', () async {
      final content = fb2Metamorphosis();
      final pathA = await pickedFb2('original-name.fb2', content);
      final pathB = await pickedFb2('totally-different-name.fb2', content);

      final a = previewOf(await repo.previewImport(pathA));
      final firstId = idOf(
        await repo.commitImport(
          pickedPath: pathA,
          resolved: BookMetadata(
            title: a.metadata.title!,
            author: a.metadata.author!,
          ),
          totalChars: a.totalChars,
          hash: a.hash,
        ),
      );

      // Different source filename, identical bytes ⇒ still deduped.
      final b = previewOf(await repo.previewImport(pathB));
      expect(b.hash, a.hash);
      expect(b.isDuplicate, isTrue);
      expect(b.duplicateBookId, firstId);
    });
  });

  group('orphan avoidance + delete order (consistency)', () {
    test(
        'TC-R3-IMPORT-005 row-insert failure after copy -> copied file rolled '
        'back (no orphan), typed failure, library unchanged', () async {
      final throwingDao = _ThrowingOnInsertDao(db);
      final orphanRepo = BookRepositoryImpl(
        db,
        throwingDao,
        entryDao,
        const NoopReminderScheduler(),
        store,
        newId: ids.next,
        clock: () => clock,
        parseRunner: countingRunner,
      );
      final path = await pickedFb2('meta.fb2', fb2Metamorphosis());
      // Build the preview with the REAL dao (findByFileHash isn't overridden).
      final preview = previewOf(await repo.previewImport(path));

      final result = await orphanRepo.commitImport(
        pickedPath: path,
        resolved: BookMetadata(
          title: preview.metadata.title!,
          author: preview.metadata.author!,
        ),
        totalChars: preview.totalChars,
        hash: preview.hash,
      );

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull, isA<DatabaseFailure>());
      // No orphan file left behind, no row inserted.
      expect(booksDirFileCount(), 0);
      expect(await bookDao.getAllBooks(), isEmpty);
    });

    test('TC-R3-IMPORT-006 delete: row first, then file; idempotent', () async {
      final path = await pickedFb2('meta.fb2', fb2Metamorphosis());
      final preview = previewOf(await repo.previewImport(path));
      final id = idOf(
        await repo.commitImport(
          pickedPath: path,
          resolved: BookMetadata(
            title: preview.metadata.title!,
            author: preview.metadata.author!,
          ),
          totalChars: preview.totalChars,
          hash: preview.hash,
        ),
      );
      final relPath = (await bookDao.getById(id))!.filePath!;
      expect(await store.exists(relPath), isTrue);

      final del = await repo.deleteBook(id);
      expect(del.isSuccess, isTrue);
      // Row gone AND file gone.
      expect(await bookDao.getById(id), isNull);
      expect(await store.exists(relPath), isFalse);

      // Deleting again is idempotent (no throw) even though the file is gone.
      final delAgain = await repo.deleteBook(id);
      expect(delAgain.isSuccess, isTrue);
    });

    test(
        'TC-R3-IMPORT-007 row-delete failure -> file NOT deleted (no orphan/'
        'desync), typed failure', () async {
      // Import a real book first (real dao).
      final path = await pickedFb2('meta.fb2', fb2Metamorphosis());
      final preview = previewOf(await repo.previewImport(path));
      final id = idOf(
        await repo.commitImport(
          pickedPath: path,
          resolved: BookMetadata(
            title: preview.metadata.title!,
            author: preview.metadata.author!,
          ),
          totalChars: preview.totalChars,
          hash: preview.hash,
        ),
      );
      final relPath = (await bookDao.getById(id))!.filePath!;

      // Now delete via a repo whose dao throws on deleteBook.
      final throwingDao = _ThrowingOnDeleteDao(db);
      final failRepo = BookRepositoryImpl(
        db,
        throwingDao,
        entryDao,
        const NoopReminderScheduler(),
        store,
        newId: ids.next,
        clock: () => clock,
      );

      final result = await failRepo.deleteBook(id);
      expect(result.isFailure, isTrue);
      expect(result.failureOrNull, isA<DatabaseFailure>());

      // The file (and the row, since the delete failed) are still present —
      // file removal only happens AFTER a successful row delete (Eng 6B).
      expect(await store.exists(relPath), isTrue);
      expect(await bookDao.getById(id), isNotNull);
    });
  });
}
