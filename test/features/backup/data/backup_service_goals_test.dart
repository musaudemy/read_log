// BackupService goals specs (AC-G9 · TC-G-BACKUP-001..002b). Mirrors
// `backup_service_v3_test.dart`: real in-memory Drift + a real temp `books/`
// dir, the zip round-trip, and a hand-built OLD backup whose `backup.json`
// still carries a populated `habits` array (which the live v8 schema no longer
// has — those rows are silently dropped; books/entries restore + recompute).
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value, Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:read_log/core/backup/backup_archive.dart';
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/goal_dao.dart';
import 'package:read_log/features/backup/data/backup_service.dart';
import 'package:read_log/features/books/data/book_file_store.dart';

import '../../../helpers/db_harness.dart';

void main() {
  late AppDatabase db;
  late Directory booksRoot;
  late Directory booksDir;
  late BookFileStore fileStore;
  late BackupService service;

  final clock = DateTime(2026, 6, 15, 9);
  final fb2Bytes = utf8.encode('<FictionBook>seed</FictionBook>');

  setUp(() {
    db = newTestDatabase();
    booksRoot = Directory.systemTemp.createTempSync('readlog_goals_svc_');
    booksDir = Directory(p.join(booksRoot.path, 'books'));
    fileStore = BookFileStore(booksDir: booksDir, newId: () => 'unused');
    service = BackupService(db, fileStore, clock: () => clock);
  });

  tearDown(() async {
    await db.close();
    if (booksRoot.existsSync()) booksRoot.deleteSync(recursive: true);
  });

  Future<int> count(String table) async {
    final r =
        await db.customSelect('SELECT COUNT(*) AS c FROM "$table"').getSingle();
    return r.read<int>('c');
  }

  Future<Map<String, Object?>> bookRow(int id) async {
    final r = await db.customSelect(
      'SELECT * FROM books WHERE id = ?',
      variables: [Variable<int>(id)],
    ).getSingle();
    return r.data;
  }

  Future<int> seedBookWithFile() async {
    await booksDir.create(recursive: true);
    const relPath = 'book-1.fb2';
    await File(p.join(booksDir.path, relPath)).writeAsBytes(fb2Bytes);
    return db.bookDao.insertBook(
      BooksCompanion.insert(
        title: 'War and Peace',
        author: const Value('Leo Tolstoy'),
        totalPages: 100,
        startPage: const Value(0),
        currentPage: const Value(0),
        createdAt: DateTime(2026, 6, 1),
        uuid: const Value('uuid-1'),
        format: const Value('fb2'),
        filePath: const Value(relPath),
        fileHash: const Value('hash-1'),
        totalChars: const Value(90000),
      ),
    );
  }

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
  }

  // -------------------------------------------------------------------------
  // TC-G-BACKUP-001: a Goals row round-trips through export → import (the
  // generic snapshot covers it with no backup-code change).
  // -------------------------------------------------------------------------
  test('TC-G-BACKUP-001: export→import round-trips a goals row', () async {
    final id = await seedBookWithFile();
    await seedEntries(id);
    await db.goalDao.setGoalForPeriod(
      period: GoalDao.dailyPeriod,
      targetPages: 50,
      now: clock,
    );

    final zip = await service.exportToBytes();

    // Wipe DB + files entirely.
    await db.customStatement('DELETE FROM reading_entries');
    await db.customStatement('DELETE FROM books');
    await db.customStatement('DELETE FROM goals');
    if (booksDir.existsSync()) booksDir.deleteSync(recursive: true);

    await service.importFromBytes(zip);

    // The goals row is restored exactly.
    expect(await count('goals'), 1);
    final goal = await db.goalDao.getGoalForPeriod(GoalDao.dailyPeriod);
    expect(goal, isNotNull);
    expect(goal!.targetPages, 50);
    expect(goal.period, 'daily');

    // The existing v3 round-trip assertions still hold: books/entries restored
    // + recomputed.
    expect(await count('books'), 1);
    expect(await count('reading_entries'), 2);
    final book = await bookRow(id);
    expect(book['current_page'], 100);
    expect(book['finished_at'], isNotNull);
    expect(File(p.join(booksDir.path, 'book-1.fb2')).existsSync(), isTrue);
  });

  // -------------------------------------------------------------------------
  // TC-G-BACKUP-002: importing an OLD backup whose manifest still carries a
  // populated `habits` array succeeds — the habits rows are SILENTLY DROPPED
  // (no `habits` table exists to receive them; backup_service iterates LIVE
  // tables only), while books/reading_entries restore + recompute. Regression
  // test — NO code change (the import already ignores legacy `habits`).
  // -------------------------------------------------------------------------
  test(
      'TC-G-BACKUP-002: old backup with a populated habits table imports '
      'cleanly (rows dropped)', () async {
    // Seed a live book + file so the import has a real .fb2 to restore.
    final id = await seedBookWithFile();
    await seedEntries(id);
    // Wipe the live DB (the import will replace it from the manifest).
    await db.customStatement('DELETE FROM reading_entries');
    await db.customStatement('DELETE FROM books');

    // Hand-build a backup whose backup.json is schemaVersion 8 (<= live) and
    // whose `tables` map contains a populated `habits` array (2 rows) PLUS valid
    // books / reading_entries rows + their .fb2 file.
    final manifestJson = jsonEncode({
      'formatVersion': 3,
      'schemaVersion': 8,
      'exportedAt': clock.toIso8601String(),
      'tables': {
        'books': [
          {
            'id': id,
            'title': 'War and Peace',
            'author': 'Leo Tolstoy',
            'total_pages': 100,
            'start_page': 0,
            'current_page': 0, // wrong-on-purpose; recompute fixes it
            'created_at': DateTime(2026, 6, 1).toIso8601String(),
            'finished_at': null,
            'uuid': 'uuid-1',
            'format': 'fb2',
            'file_path': 'book-1.fb2',
            'file_hash': 'hash-1',
            'total_chars': 90000,
            'bookmark_offset': 0,
            'confirmed_offset': 0,
          },
        ],
        'reading_entries': [
          {
            'id': 1,
            'book_id': id,
            'date': '2026-06-03',
            'end_page': 40,
            'pages_read': 0, // wrong-on-purpose; recompute fixes it
            'updated_at': DateTime(2026, 6, 3, 20).toIso8601String(),
            'uuid': 'uuid-e1',
          },
          {
            'id': 2,
            'book_id': id,
            'date': '2026-06-04',
            'end_page': 100,
            'pages_read': 0,
            'updated_at': DateTime(2026, 6, 4, 20).toIso8601String(),
            'uuid': 'uuid-e2',
          },
        ],
        // The legacy table — present in the OLD backup but NOT in the live v8
        // schema. These rows must be silently dropped (no throw).
        'habits': [
          {
            'id': 1,
            'name': 'Read 50 pages a day',
            'type': 'count',
            'target_pages': 50,
            'created_at': DateTime(2026, 6, 1).toIso8601String(),
            'archived_at': null,
            'sort_order': 0,
            'category_id': null,
          },
          {
            'id': 2,
            'name': 'Read every day',
            'type': 'yesno',
            'target_pages': null,
            'created_at': DateTime(2026, 6, 1).toIso8601String(),
            'archived_at': null,
            'sort_order': 1,
            'category_id': null,
          },
        ],
      },
    });
    final zip = BackupArchive.write(
      manifestJson: manifestJson,
      bookFiles: {'book-1.fb2': fb2Bytes},
    );

    // No throw despite the populated `habits` array.
    await service.importFromBytes(zip);

    // books / reading_entries restored + recomputed; habits silently ignored.
    expect(await count('books'), 1);
    expect(await count('reading_entries'), 2);
    final book = await bookRow(id);
    expect(book['current_page'], 100); // recomputed
    expect(book['finished_at'], isNotNull);
    final entries = await db
        .customSelect('SELECT pages_read FROM reading_entries ORDER BY date')
        .get();
    expect(entries.map((r) => r.read<int>('pages_read')).toList(), [40, 60]);

    // The old backup carried no goals → goals is left empty.
    expect(await count('goals'), 0);
    // The (live) goals table still exists and is queryable post-import.
    expect(await db.goalDao.getGoalForPeriod(GoalDao.dailyPeriod), isNull);
  });

  // -------------------------------------------------------------------------
  // TC-G-BACKUP-002b: a backup tagged with a NEWER schemaVersion (99) is still
  // rejected before any mutation (regression guard — mirrors TC-R8-SVC-003).
  // -------------------------------------------------------------------------
  test('TC-G-BACKUP-002b: newer schemaVersion (99) rejected before mutation',
      () async {
    final id = await seedBookWithFile();
    await seedEntries(id);
    final before = await bookRow(id);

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

    // DB untouched.
    expect(await count('books'), 1);
    expect(await bookRow(id), before);
  });
}
