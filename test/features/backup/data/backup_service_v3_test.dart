// BackupService v3 specs (test-specs §2.8.3 — TC-R8-SVC-001..010).
//
// Real in-memory Drift + real temp `books/` dirs (no mocks): the snapshot dump,
// the zip round-trip, the recompute-on-import, the newer-version reject, and the
// file+DB atomic restore with its named failure paths + the crash-window
// reconcile. Step-specific failures are forced INSIDE the flow (a constraint
// violation mid-txn; a zip-slip entry mid-extract; a hand-built crash state for
// reconcile) rather than by mocking Drift/file internals.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' show Value, Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:read_log/core/backup/backup_archive.dart';
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/utils/failures.dart';
import 'package:read_log/features/backup/data/backup_service.dart';
import 'package:read_log/features/books/data/book_file_store.dart';

import '../../../helpers/db_harness.dart';

void main() {
  late AppDatabase db;
  late Directory booksRoot; // parent of the `books/` dir
  late Directory booksDir;
  late BookFileStore fileStore;
  late BackupService service;

  // Fixed clock so exportedAt + the finish-instant fallback are deterministic.
  final clock = DateTime(2026, 6, 5, 9);

  setUp(() {
    db = newTestDatabase();
    booksRoot = Directory.systemTemp.createTempSync('readlog_svc_');
    booksDir = Directory(p.join(booksRoot.path, 'books'));
    fileStore = BookFileStore(booksDir: booksDir, newId: () => 'unused');
    service = BackupService(db, fileStore, clock: () => clock);
  });

  tearDown(() async {
    await db.close();
    if (booksRoot.existsSync()) booksRoot.deleteSync(recursive: true);
  });

  // ---- Seed: one FB2 book (with a real file) + multi-day reading ------------
  final fb2Bytes = utf8.encode('<FictionBook>seed</FictionBook>');

  Future<int> seedBookWithFile({
    String title = 'War and Peace',
    int totalPages = 100,
    int startPage = 0,
  }) async {
    await booksDir.create(recursive: true);
    const relPath = 'book-1.fb2';
    await File(p.join(booksDir.path, relPath)).writeAsBytes(fb2Bytes);
    return db.bookDao.insertBook(
      BooksCompanion.insert(
        title: title,
        author: const Value('Leo Tolstoy'),
        totalPages: totalPages,
        startPage: Value(startPage),
        currentPage: Value(startPage),
        createdAt: DateTime(2026, 6, 1),
        uuid: const Value('uuid-1'),
        format: const Value('fb2'),
        filePath: const Value(relPath),
        fileHash: const Value('hash-1'),
        totalChars: const Value(90000),
        bookmarkOffset: const Value(4200),
        confirmedOffset: const Value(3000),
      ),
    );
  }

  /// Writes two date-ordered entries (forward progress) for [bookId].
  Future<void> seedEntries(int bookId) async {
    await db.readingEntryDao.upsertForDay(
      bookId: bookId,
      isoDate: '2026-06-03',
      endPage: 40,
      pagesRead: 40,
      updatedAt: DateTime(2026, 6, 3, 20),
    );
    await db.readingEntryDao.upsertForDay(
      bookId: bookId,
      isoDate: '2026-06-04',
      endPage: 100, // reaches totalPages → finished
      pagesRead: 60,
      updatedAt: DateTime(2026, 6, 4, 20),
    );
    // Set the derived book fields as the write-path would (so we can prove the
    // import RECOMPUTES rather than trusts them).
    await db.bookDao.updateById(
      bookId,
      BooksCompanion(
        currentPage: const Value(100),
        finishedAt: Value(DateTime(2026, 6, 4, 20)),
      ),
    );
  }

  Future<Map<String, Object?>> bookRow(int id) async {
    final r = await db.customSelect(
      'SELECT * FROM books WHERE id = ?',
      variables: [Variable<int>(id)],
    ).getSingle();
    return r.data;
  }

  // Short existence helpers so the expect() calls fit on one line.
  bool tmpExists() =>
      Directory(p.join(booksRoot.path, 'books_import_tmp')).existsSync();
  bool oldExists() =>
      Directory(p.join(booksRoot.path, 'books_old')).existsSync();
  bool markerExists() =>
      File(p.join(booksRoot.path, '.swap_pending')).existsSync();
  bool bookFileExists() =>
      File(p.join(booksDir.path, 'book-1.fb2')).existsSync();
  List<int> bookFileBytes() =>
      File(p.join(booksDir.path, 'book-1.fb2')).readAsBytesSync();
  List<int> bookFileBytesNamed(String name) =>
      File(p.join(booksDir.path, name)).readAsBytesSync();

  Future<int> count(String table) async {
    final r =
        await db.customSelect('SELECT COUNT(*) AS c FROM "$table"').getSingle();
    return r.read<int>('c');
  }

  // -------------------------------------------------------------------------
  // TC-R8-SVC-001: round-trip lossless (export → wipe → import → identical).
  // -------------------------------------------------------------------------
  test('TC-R8-SVC-001: round-trip lossless; reminders absent', () async {
    final id = await seedBookWithFile();
    await seedEntries(id);
    // Turn a reminder ON to prove it is NOT restored (denylist).
    await db.bookDao.updateById(
      id,
      const BooksCompanion(
        reminderEnabled: Value(true),
        reminderTime: Value('08:00'),
      ),
    );

    final zip = await service.exportToBytes();

    // Wipe DB + files entirely.
    await db.customStatement('DELETE FROM reading_entries');
    await db.customStatement('DELETE FROM books');
    if (booksDir.existsSync()) booksDir.deleteSync(recursive: true);

    await service.importFromBytes(zip);

    // Books + entries restored.
    expect(await count('books'), 1);
    expect(await count('reading_entries'), 2);
    final book = await bookRow(id);
    // Raw row keys are SQL column names (snake_case).
    expect(book['title'], 'War and Peace');
    expect(book['uuid'], 'uuid-1');
    expect(book['bookmark_offset'], 4200);
    expect(book['confirmed_offset'], 3000);
    expect(book['total_chars'], 90000);
    // Derived recomputed: currentPage == 100, finished.
    expect(book['current_page'], 100);
    expect(book['finished_at'], isNotNull);
    // Reminders are restored OFF (denylist excluded them).
    expect(book['reminder_enabled'], 0); // SQLite bool 0
    expect(book['reminder_time'], isNull);

    // The FB2 file is restored under books/.
    expect(bookFileExists(), isTrue);
    // No temp/marker litter remains.
    expect(tmpExists(), isFalse);
    expect(oldExists(), isFalse);
    expect(markerExists(), isFalse);
  });

  // -------------------------------------------------------------------------
  // TC-R8-SVC-002: import recomputes; the file's wrong derived values ignored.
  // -------------------------------------------------------------------------
  test('TC-R8-SVC-002: derived progress recomputed from raw endPage', () async {
    final id = await seedBookWithFile(totalPages: 100);
    await seedEntries(id);
    final zip = await service.exportToBytes();

    // Tamper the zip's manifest: set the book's derived fields WRONG (currentPage
    // 7, finishedAt null) + each entry's pagesRead WRONG (999). The import must
    // recompute and ignore these.
    final archive = BackupArchive.decode(zip);
    final manifest =
        jsonDecode(BackupArchive.readManifest(archive)) as Map<String, dynamic>;
    final tables = manifest['tables'] as Map<String, dynamic>;
    for (final b in (tables['books'] as List).cast<Map<String, dynamic>>()) {
      b['current_page'] = 7;
      b['finished_at'] = null;
    }
    for (final e
        in (tables['reading_entries'] as List).cast<Map<String, dynamic>>()) {
      e['pages_read'] = 999;
    }
    final tampered = BackupArchive.write(
      manifestJson: jsonEncode(manifest),
      bookFiles: {'book-1.fb2': fb2Bytes},
    );

    await service.importFromBytes(tampered);

    final book = await bookRow(id);
    // Recomputed, NOT the tampered 7/null.
    expect(book['current_page'], 100);
    expect(book['finished_at'], isNotNull);
    // Recomputed per-day deltas: 40 then 60 (NOT 999).
    final entries = await db
        .customSelect('SELECT pages_read FROM reading_entries ORDER BY date')
        .get();
    expect(entries.map((r) => r.read<int>('pages_read')).toList(), [40, 60]);
  });

  // -------------------------------------------------------------------------
  // TC-R8-SVC-003: newer schemaVersion rejected BEFORE any mutation.
  // -------------------------------------------------------------------------
  test('TC-R8-SVC-003: newer version rejected before mutation', () async {
    final id = await seedBookWithFile();
    await seedEntries(id);
    final before = await bookRow(id);
    final fileBefore =
        File(p.join(booksDir.path, 'book-1.fb2')).readAsBytesSync();

    // Build a zip tagged schemaVersion 99.
    final zip = BackupArchive.write(
      manifestJson: jsonEncode({
        'formatVersion': 3,
        'schemaVersion': 99,
        'exportedAt': clock.toIso8601String(),
        'tables': <String, dynamic>{'books': <dynamic>[]},
      }),
      bookFiles: const {},
    );

    await expectLater(
      () => service.importFromBytes(zip),
      throwsA(isA<BackupVersionException>()),
    );

    // Prior data fully intact — NO mutation happened.
    expect(await count('books'), 1);
    expect(await bookRow(id), before);
    expect(bookFileBytes(), fileBefore);
    // No staging dir created.
    expect(tmpExists(), isFalse);
  });

  // -------------------------------------------------------------------------
  // TC-R8-SVC-009: malformed manifest → typed failure before mutation.
  // -------------------------------------------------------------------------
  test('TC-R8-SVC-009: malformed manifest rejected before mutation', () async {
    final id = await seedBookWithFile();
    await seedEntries(id);
    final before = await bookRow(id);

    final zip = BackupArchive.write(
      manifestJson: 'this is not json',
      bookFiles: const {},
    );

    await expectLater(
      () => service.importFromBytes(zip),
      throwsA(isA<FormatException>()),
    );
    expect(await count('books'), 1);
    expect(await bookRow(id), before);
  });

  test('a non-zip blob is rejected with a typed BackupFailure, no mutation',
      () async {
    final id = await seedBookWithFile();
    await seedEntries(id);
    await expectLater(
      () => service.importFromBytes(utf8.encode('garbage, not a zip')),
      throwsA(isA<BackupFailure>()),
    );
    expect(await count('books'), 1);
  });

  // -------------------------------------------------------------------------
  // TC-R8-SVC-004: files restored under books/.
  // -------------------------------------------------------------------------
  test('TC-R8-SVC-004: .fb2 files restored under app-private books/', () async {
    final id = await seedBookWithFile();
    await seedEntries(id);
    final zip = await service.exportToBytes();

    // Wipe files only.
    booksDir.deleteSync(recursive: true);
    await service.importFromBytes(zip);

    final restored = File(p.join(booksDir.path, 'book-1.fb2'));
    expect(restored.existsSync(), isTrue);
    expect(restored.readAsBytesSync(), fb2Bytes);
  });

  // -------------------------------------------------------------------------
  // TC-R8-SVC-005: CRASHSAFE — fail during extract (zip-slip) → all intact.
  // -------------------------------------------------------------------------
  test('TC-R8-SVC-005: extract failure (zip-slip) leaves DB + files intact',
      () async {
    final id = await seedBookWithFile();
    await seedEntries(id);
    final before = await bookRow(id);
    final fileBefore =
        File(p.join(booksDir.path, 'book-1.fb2')).readAsBytesSync();

    // A valid manifest (version OK) but a malicious book entry → extract throws.
    final manifestJson = jsonEncode({
      'formatVersion': 3,
      'schemaVersion': 3,
      'exportedAt': clock.toIso8601String(),
      'tables': <String, dynamic>{'books': <dynamic>[]},
    });
    final archive = Archive()
      ..addFile(ArchiveFile.string('backup.json', manifestJson))
      ..addFile(ArchiveFile.bytes('books/../../evil.fb2', utf8.encode('pwn')));
    final zip = Uint8List.fromList(ZipEncoder().encode(archive));

    await expectLater(
      () => service.importFromBytes(zip),
      throwsA(isA<BackupFailure>()),
    );

    // DB + original file untouched; staging discarded.
    expect(await count('books'), 1);
    expect(await bookRow(id), before);
    expect(bookFileBytes(), fileBefore);
    expect(tmpExists(), isFalse);
  });

  // -------------------------------------------------------------------------
  // TC-R8-SVC-006: CRASHSAFE — fail mid DB-txn → DB rolls back, tmp discarded.
  // -------------------------------------------------------------------------
  test('TC-R8-SVC-006: mid-txn failure rolls back; prior data intact',
      () async {
    final id = await seedBookWithFile();
    await seedEntries(id);
    final before = await bookRow(id);
    final entriesBefore = await count('reading_entries');
    final fileBefore =
        File(p.join(booksDir.path, 'book-1.fb2')).readAsBytesSync();

    // Build a zip whose manifest inserts a reading_entry referencing a
    // NON-EXISTENT book → an FK violation mid-transaction → the whole restore
    // rolls back (PRAGMA foreign_keys is ON).
    final zip = BackupArchive.write(
      manifestJson: jsonEncode({
        'formatVersion': 3,
        'schemaVersion': 3,
        'exportedAt': clock.toIso8601String(),
        'tables': {
          'books': <dynamic>[],
          'reading_entries': [
            {
              'id': 1,
              'book_id': 4242, // no such book → FK fails mid-txn
              'date': '2026-06-04',
              'end_page': 10,
              'pages_read': 10,
              'updated_at': DateTime(2026, 6, 4).toIso8601String(),
              'uuid': 'uuid-e1',
            },
          ],
        },
      }),
      bookFiles: const {},
    );

    await expectLater(
      () => service.importFromBytes(zip),
      throwsA(isA<Object>()),
    );

    // DB rolled back to the original library; staged tmp discarded; files intact.
    expect(await count('books'), 1);
    expect(await count('reading_entries'), entriesBefore);
    expect(await bookRow(id), before);
    expect(bookFileBytes(), fileBefore);
    expect(tmpExists(), isFalse);
  });

  // -------------------------------------------------------------------------
  // TC-R8-SVC-007: CRASHSAFE — crash BETWEEN DB-commit and dir-swap → reconcile
  // completes the swap so DB + files are consistent.
  // -------------------------------------------------------------------------
  test('TC-R8-SVC-007: reconcile completes a crash-window swap', () async {
    // Arrange the exact on-disk state a post-commit-pre-swap crash leaves:
    //   * DB already holds the NEW library (the txn committed) — we simulate by
    //     just leaving whatever the DB has; the reconcile only touches files.
    //   * `books/` still holds the OLD file.
    //   * `books_import_tmp/` holds the NEW staged files.
    //   * the `.swap_pending` marker is present (written right after commit).
    await booksDir.create(recursive: true);
    await File(p.join(booksDir.path, 'old.fb2'))
        .writeAsBytes(utf8.encode('OLD'));

    final tmpDir = Directory(p.join(booksRoot.path, 'books_import_tmp'));
    await tmpDir.create(recursive: true);
    await File(p.join(tmpDir.path, 'new.fb2')).writeAsBytes(utf8.encode('NEW'));

    final marker = File(p.join(booksRoot.path, '.swap_pending'));
    await marker.writeAsString('books_import_tmp');

    await service.reconcile();

    // The swap is completed: books/ now holds the NEW staged files; the old file,
    // the tmp dir, and the marker are gone (consistent end state).
    expect(File(p.join(booksDir.path, 'new.fb2')).existsSync(), isTrue);
    expect(File(p.join(booksDir.path, 'old.fb2')).existsSync(), isFalse);
    expect(tmpDir.existsSync(), isFalse);
    expect(oldExists(), isFalse);
    expect(marker.existsSync(), isFalse);
  });

  // -------------------------------------------------------------------------
  // C-1 (CRITICAL — data loss): a crash AFTER the tmp->books rename but BEFORE
  // the marker is deleted leaves "marker present + tmp absent + books holding
  // the NEW files". A re-run of reconcile() must treat this as swap-already-
  // done and NOT rename the new books/ aside (which would then be deleted as
  // books_old/, destroying every book file). Idempotent swap.
  // -------------------------------------------------------------------------
  test('C-1: reconcile is idempotent — marker + tmp-absent + new books survive',
      () async {
    // Arrange the exact on-disk state of a crash AFTER tmp->books rename but
    // BEFORE the marker delete:
    //   * `books/` already holds the NEW files (the swap's rename succeeded).
    //   * `books_import_tmp/` is ABSENT (it became books/).
    //   * the `.swap_pending` marker is STILL present (the crash beat its delete).
    await booksDir.create(recursive: true);
    await File(p.join(booksDir.path, 'new.fb2'))
        .writeAsBytes(utf8.encode('NEW'));
    final marker = File(p.join(booksRoot.path, '.swap_pending'));
    await marker.writeAsString('books_import_tmp');

    // A second reconcile (the re-run after the crash) must be a safe no-op for
    // the files: the NEW library survives, the marker is cleared.
    await service.reconcile();

    expect(
      File(p.join(booksDir.path, 'new.fb2')).existsSync(),
      isTrue,
      reason: 'the already-swapped-in NEW book file must survive reconcile',
    );
    expect(utf8.decode(bookFileBytesNamed('new.fb2')), 'NEW');
    expect(tmpExists(), isFalse);
    expect(oldExists(), isFalse);
    expect(marker.existsSync(), isFalse);
  });

  test('reconcile with NO pending swap discards a stale pre-commit tmp dir',
      () async {
    await booksDir.create(recursive: true);
    await File(p.join(booksDir.path, 'live.fb2'))
        .writeAsBytes(utf8.encode('LIVE'));
    // A stale tmp from an aborted PRE-commit import (no marker).
    final tmpDir = Directory(p.join(booksRoot.path, 'books_import_tmp'));
    await tmpDir.create(recursive: true);
    await File(p.join(tmpDir.path, 'stale.fb2'))
        .writeAsBytes(utf8.encode('STALE'));

    await service.reconcile();

    // The live library is authoritative; the stale staging is discarded.
    expect(File(p.join(booksDir.path, 'live.fb2')).existsSync(), isTrue);
    expect(tmpDir.existsSync(), isFalse);
  });

  // -------------------------------------------------------------------------
  // M-2: a no-marker `books_old/` while `books/` is missing/empty must NOT be
  // deleted (it is the only surviving copy) — reconcile recovers books/ from it.
  // -------------------------------------------------------------------------
  test('M-2: no-marker books_old is recovered (not deleted) when books/ empty',
      () async {
    // books/ exists but is EMPTY; books_old/ holds the only surviving file; no
    // marker (the rename-aside happened but the swap never completed).
    await booksDir.create(recursive: true);
    final oldDir = Directory(p.join(booksRoot.path, 'books_old'));
    await oldDir.create(recursive: true);
    await File(p.join(oldDir.path, 'survivor.fb2'))
        .writeAsBytes(utf8.encode('SURVIVOR'));

    await service.reconcile();

    // books/ recovered from books_old/; the file survives; books_old/ gone.
    expect(File(p.join(booksDir.path, 'survivor.fb2')).existsSync(), isTrue);
    expect(utf8.decode(bookFileBytesNamed('survivor.fb2')), 'SURVIVOR');
    expect(oldExists(), isFalse);
  });

  test('reconcile is a no-op when nothing is pending', () async {
    await booksDir.create(recursive: true);
    await File(p.join(booksDir.path, 'a.fb2')).writeAsBytes(utf8.encode('A'));
    await service.reconcile();
    expect(File(p.join(booksDir.path, 'a.fb2')).existsSync(), isTrue);
  });

  // -------------------------------------------------------------------------
  // TC-R8-SVC-008: the dir-swap is the LAST step (no window where the DB points
  // at not-yet-present files) — proven by the marker ordering: after a SUCCESS
  // import there is no marker and books/ holds the imported files.
  // -------------------------------------------------------------------------
  test('TC-R8-SVC-008: successful import ends with books/ swapped + no marker',
      () async {
    final id = await seedBookWithFile();
    await seedEntries(id);
    final zip = await service.exportToBytes();

    booksDir.deleteSync(recursive: true);
    await service.importFromBytes(zip);

    expect(bookFileExists(), isTrue);
    expect(markerExists(), isFalse);
  });

  // -------------------------------------------------------------------------
  // TC-MARKFIN-BACKUP-001 (AC-6D): a finished-with-NO-entries book (the
  // markFinished state — decision 4) survives export→import still finished. The
  // zero-entry preserve fix skips the recompute UPDATE (recompute over an empty
  // sequence would un-finish it, returning currentPage=startPage/finished=false)
  // and keeps the snapshot-restored current_page / finished_at.
  // -------------------------------------------------------------------------
  test(
      'TC-MARKFIN-BACKUP-001: finished-no-entries book stays finished on import',
      () async {
    final id = await seedBookWithFile(totalPages: 100);
    // Apply the EXACT markFinished output directly on the row (no entries):
    //   currentPage = totalPages, finishedAt set, offsets = totalChars.
    await db.bookDao.updateById(
      id,
      BooksCompanion(
        currentPage: const Value(100),
        finishedAt: Value(DateTime(2026, 6, 5, 9)),
        confirmedOffset: const Value(90000),
        bookmarkOffset: const Value(90000),
      ),
    );
    // Precondition: zero reading entries (the markFinished invariant).
    expect(await count('reading_entries'), 0);

    final zip = await service.exportToBytes();

    // Wipe DB + files, then import.
    await db.customStatement('DELETE FROM reading_entries');
    await db.customStatement('DELETE FROM books');
    if (booksDir.existsSync()) booksDir.deleteSync(recursive: true);

    await service.importFromBytes(zip);

    // Still finished — recompute did NOT fabricate entries or un-finish it.
    final book = await bookRow(id);
    expect(book['current_page'], 100); // == totalPages (preserved)
    expect(book['finished_at'], isNotNull); // finished instant preserved
    expect(book['confirmed_offset'], 90000); // == totalChars (round-tripped)
    expect(book['bookmark_offset'], 90000);
    // Still zero reading entries — none were fabricated by the recompute.
    expect(await count('reading_entries'), 0);
  });

  // -------------------------------------------------------------------------
  // AC-6D control: a RESET book (zero-entry too, but currentPage=startPage /
  // finishedAt=null in the snapshot) is unaffected by the preserve — it stays
  // not-finished after import (preserving yields the identical values).
  // -------------------------------------------------------------------------
  test('AC-6D control: a reset (zero-entry) book stays not-finished on import',
      () async {
    final id = await seedBookWithFile(totalPages: 100, startPage: 0);
    // The reset state: currentPage=startPage, finishedAt=null, offsets=0, no
    // entries (exactly what resetReadingProgress leaves).
    await db.bookDao.updateById(
      id,
      const BooksCompanion(
        currentPage: Value(0),
        finishedAt: Value(null),
        confirmedOffset: Value(0),
        bookmarkOffset: Value(0),
      ),
    );
    expect(await count('reading_entries'), 0);

    final zip = await service.exportToBytes();
    await db.customStatement('DELETE FROM reading_entries');
    await db.customStatement('DELETE FROM books');
    if (booksDir.existsSync()) booksDir.deleteSync(recursive: true);
    await service.importFromBytes(zip);

    final book = await bookRow(id);
    expect(book['current_page'], 0); // startPage (preserved, == recompute)
    expect(book['finished_at'], isNull); // still not finished
    expect(await count('reading_entries'), 0);
  });

  // -------------------------------------------------------------------------
  // TC-R8-SVC-010: single math home — the service does the recompute via
  // ProgressEngine.recomputeBook (no second walk). Asserted at the source level
  // by the grep guard (TC-R9-GREP-002); here we assert the BEHAVIOUR matches the
  // engine exactly for a tricky downward-correction sequence.
  // -------------------------------------------------------------------------
  test('TC-R8-SVC-010: recompute matches ProgressEngine for a corrected seq',
      () async {
    final id = await seedBookWithFile(totalPages: 100, startPage: 5);
    // end 90 then 55 (downward correction) → deltas [85, 0]; currentPage 55.
    await db.readingEntryDao.upsertForDay(
      bookId: id,
      isoDate: '2026-06-03',
      endPage: 90,
      pagesRead: 0, // deliberately wrong; recompute fixes it
      updatedAt: DateTime(2026, 6, 3),
    );
    await db.readingEntryDao.upsertForDay(
      bookId: id,
      isoDate: '2026-06-04',
      endPage: 55,
      pagesRead: 0,
      updatedAt: DateTime(2026, 6, 4),
    );
    final zip = await service.exportToBytes();
    booksDir.deleteSync(recursive: true);
    await service.importFromBytes(zip);

    final entries = await db
        .customSelect('SELECT pages_read FROM reading_entries ORDER BY date')
        .get();
    expect(entries.map((r) => r.read<int>('pages_read')).toList(), [85, 0]);
    final book = await bookRow(id);
    expect(book['current_page'], 55);
    expect(book['finished_at'], isNull); // 55 < 100
  });
}
