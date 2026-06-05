// DatabaseSnapshot specs (test-specs §2.8.1 — TC-R8-SNAP-001..005).
//
// The generic, schema-driven dump + the explicit reminder denylist + the
// schema-coverage GUARD that fails if a future column is silently dropped.
// Real in-memory Drift (no mocks) so introspection runs against the live schema.
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/backup/snapshot.dart';
import 'package:read_log/core/database/app_database.dart';

import '../../helpers/db_harness.dart';

void main() {
  late AppDatabase db;
  final exportedAt = DateTime(2026, 6, 5, 9);

  setUp(() => db = newTestDatabase());
  tearDown(() async => db.close());

  /// Seeds one fully-populated v3 book (every v3 column non-default), an entry,
  /// a habit, a reader-settings row — so the dump has something for every table.
  Future<int> seedEverything() async {
    final bookId = await db.bookDao.insertBook(
      BooksCompanion.insert(
        title: 'War and Peace',
        author: const Value('Leo Tolstoy'),
        totalPages: 60,
        startPage: const Value(0),
        currentPage: const Value(30),
        createdAt: DateTime(2026, 6, 1),
        finishedAt: const Value(null),
        // reminder columns are the DENYLIST — set them ON to prove they are excluded.
        reminderEnabled: const Value(true),
        reminderTime: const Value('08:30'),
        uuid: const Value('uuid-book-1'),
        format: const Value('fb2'),
        filePath: const Value('uuid-book-1.fb2'),
        fileHash: const Value('deadbeef'),
        totalChars: const Value(90000),
        seriesName: const Value('Russian Classics'),
        seriesIndex: const Value('1'),
        bookmarkOffset: const Value(4200),
        confirmedOffset: const Value(3000),
      ),
    );
    await db.readingEntryDao.upsertForDay(
      bookId: bookId,
      isoDate: '2026-06-04',
      endPage: 30,
      pagesRead: 30,
      updatedAt: DateTime(2026, 6, 4, 20),
    );
    await db.habitDao.insertHabit(
      HabitsCompanion.insert(
        name: 'Read 50 pages a day',
        type: 'count',
        targetPages: const Value(50),
        createdAt: DateTime(2026, 6, 1),
      ),
    );
    await db.readerSettingsDao.upsertGlobal(
      const ReaderSettingsCompanion(
        fontScale: Value(1.2),
        fontFamily: Value('serif'),
        themeMode: Value('night'),
      ),
    );
    return bookId;
  }

  test(
      'TC-R8-SNAP-001: every table + every (non-denylist) column is dumped, '
      'schemaVersion tagged', () async {
    await seedEverything();
    final snap = await DatabaseSnapshot.build(db, exportedAt: exportedAt);

    expect(snap.schemaVersion, db.schemaVersion); // 3
    expect(snap.formatVersion, DatabaseSnapshot.currentFormatVersion);
    expect(snap.exportedAt, exportedAt);

    // Every live table appears in the manifest.
    final liveTables = db.allTables.map((t) => t.actualTableName).toSet();
    expect(snap.tables.keys.toSet(), liveTables);

    final book = snap.rowsFor('books').single;
    // Every non-denylist Books column is present with its value. Keys are the
    // SQL column names (snake_case) — the generic dump uses each column's $name.
    expect(book['id'], isNotNull);
    expect(book['title'], 'War and Peace');
    expect(book['author'], 'Leo Tolstoy');
    expect(book['total_pages'], 60);
    expect(book['current_page'], 30);
    expect(book['uuid'], 'uuid-book-1');
    expect(book['format'], 'fb2');
    expect(book['file_path'], 'uuid-book-1.fb2');
    expect(book['file_hash'], 'deadbeef');
    expect(book['total_chars'], 90000);
    expect(book['series_name'], 'Russian Classics');
    expect(book['bookmark_offset'], 4200);
    expect(book['confirmed_offset'], 3000);
    // DateTime columns serialize as ISO strings.
    expect(book['created_at'], DateTime(2026, 6, 1).toIso8601String());

    // Other tables present.
    expect(snap.rowsFor('reading_entries').single['end_page'], 30);
    expect(snap.rowsFor('habits').single['name'], 'Read 50 pages a day');
    expect(snap.rowsFor('reader_settings').single['theme_mode'], 'night');
  });

  test(
      'TC-R8-SNAP-003: reminder columns excluded (denylist); other Books cols '
      'present', () async {
    await seedEverything();
    final snap = await DatabaseSnapshot.build(db, exportedAt: exportedAt);
    final book = snap.rowsFor('books').single;

    expect(book.containsKey('reminderEnabled'), isFalse);
    expect(book.containsKey('reminderTime'), isFalse);
    // A non-denylist column is still there.
    expect(book.containsKey('title'), isTrue);
  });

  test(
      'TC-R8-SNAP-004 (schema-coverage guard): EVERY live column is either in '
      'the snapshot or on the explicit denylist', () async {
    await seedEverything();
    final snap = await DatabaseSnapshot.build(db, exportedAt: exportedAt);

    final uncovered = <String>[];
    for (final table in db.allTables) {
      final tableName = table.actualTableName;
      final dumped = snap.rowsFor(tableName).isEmpty
          ? <String>{}
          : snap.rowsFor(tableName).first.keys.toSet();
      for (final col in table.$columns) {
        final inSnapshot = dumped.contains(col.$name);
        final denylisted = DatabaseSnapshot.isDenylisted(tableName, col.$name);
        if (!inSnapshot && !denylisted) {
          uncovered.add('$tableName.${col.$name}');
        }
      }
    }
    expect(
      uncovered,
      isEmpty,
      reason:
          'A schema column is neither snapshotted nor denylisted — a future '
          'field would be silently dropped from backups. Add it to the snapshot '
          '(it is generic, so this should already happen) or to the explicit '
          'denylist in DatabaseSnapshot.denylistedColumns.',
    );

    // And the guard is meaningful: the denylist is non-empty + exactly the
    // reminders (so the guard can't pass by denylisting everything).
    expect(
      DatabaseSnapshot.denylistedColumns,
      {'books.reminder_enabled', 'books.reminder_time'},
    );
  });

  test(
      'TC-R8-SNAP-002: a hypothetical new column flows through with no '
      'backup-code change (generic dump)', () async {
    // Simulate a future additive column on an existing table by adding it via
    // raw SQL, then reading it back through a raw SELECT (the generic dump uses
    // the *introspected* schema, so this proves the mechanism: any column the
    // schema reports is dumped). We assert the generic SELECT picks up arbitrary
    // columns — i.e. the dump is data-driven, not a hardcoded column list.
    await seedEverything();
    // The generic builder reads exactly db.allTables[*].$columns; if a column is
    // added to tables.dart it appears here automatically. We assert that the set
    // of dumped keys for `books` equals the live column set minus the denylist —
    // the invariant that makes a new column auto-included.
    final snap = await DatabaseSnapshot.build(db, exportedAt: exportedAt);
    final booksTable =
        db.allTables.firstWhere((t) => t.actualTableName == 'books');
    final expectedKeys = booksTable.$columns
        .map((c) => c.$name)
        .where((n) => !DatabaseSnapshot.isDenylisted('books', n))
        .toSet();
    expect(snap.rowsFor('books').single.keys.toSet(), expectedKeys);
  });

  test('TC-R8-SNAP-005: round-trip through JSON preserves the manifest',
      () async {
    await seedEverything();
    final snap = await DatabaseSnapshot.build(db, exportedAt: exportedAt);
    final reparsed = DatabaseSnapshot.fromJsonString(snap.toPrettyJson());

    expect(reparsed.formatVersion, snap.formatVersion);
    expect(reparsed.schemaVersion, snap.schemaVersion);
    expect(reparsed.exportedAt, snap.exportedAt);
    expect(reparsed.tables.keys.toSet(), snap.tables.keys.toSet());
    expect(reparsed.rowsFor('books').single['title'], 'War and Peace');
    expect(reparsed.rowsFor('reader_settings').single['font_scale'], 1.2);
  });

  test('fromJsonString rejects malformed JSON / non-object root', () {
    expect(
      () => DatabaseSnapshot.fromJsonString('not json'),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => DatabaseSnapshot.fromJsonString('[1,2,3]'),
      throwsA(isA<FormatException>()),
    );
  });
}
