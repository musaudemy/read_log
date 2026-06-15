// Migration v1 → v2 specs (test-specs §6 / TC-HMIG-*). The repo has no
// prior-version schema fixture, so we hand-roll a v1 database from the frozen
// v1 DDL (`test/helpers/v1_schema.dart`), seed it, then construct the real
// `AppDatabase` (schemaVersion 2) on the SAME backing file and assert
// `onUpgrade(from: 1, to: 2)` preserved all existing data and added the new
// surface (ACH-11 / ACH-18). A temp file is used so the v1 seed connection and
// the v2 upgrade connection observe the same persisted database.
import 'dart:io';

import 'package:drift/drift.dart' show Value, Variable;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/book_dao.dart';
import 'package:read_log/core/database/daos/goal_dao.dart';
import 'package:read_log/core/database/daos/reader_settings_dao.dart';
import 'package:read_log/core/notifications/reminder_scheduler.dart';
import 'package:read_log/core/utils/id_generator.dart';
import 'package:read_log/features/books/data/book_repository_impl.dart';
import 'package:read_log/features/books/domain/book_repository.dart';

import '../../helpers/db_harness.dart';
import '../../helpers/fake_id_generator.dart';
// v1 fixture is only used by the v1->v2 group below; hide its duplicate
// `driftEpochSeconds` so the v2 fixture's copy is the unambiguous one.
import '../../helpers/v1_schema.dart' hide driftEpochSeconds;
import '../../helpers/v2_schema.dart';
// v3 fixture (v3->v4 group). Hide its duplicate `driftEpochSeconds` so the v2
// copy stays the unambiguous one (the v3->v4 group doesn't need raw epochs).
import '../../helpers/v3_schema.dart' hide driftEpochSeconds;
// v4 fixture (v4->v5 group). Hide its duplicate `driftEpochSeconds` so the v2
// copy stays the unambiguous one.
import '../../helpers/v4_schema.dart' hide driftEpochSeconds;
// v5 fixture (v5->v6 group — Epic C). Hide its duplicate `driftEpochSeconds`.
import '../../helpers/v5_schema.dart' hide driftEpochSeconds;
// v6 fixture (v6->v7 group — reader-display-2). Hide its duplicate
// `driftEpochSeconds` so the v2 copy stays the unambiguous one.
import '../../helpers/v6_schema.dart' hide driftEpochSeconds;
// v7 fixture (v7->v8 group — goals-and-analytics). Hide its duplicate
// `driftEpochSeconds` so the v2 copy stays the unambiguous one.
import '../../helpers/v7_schema.dart' hide driftEpochSeconds;

/// A [BookRepository] over [db] with a no-op reminder scheduler — used to prove a
/// migrated **legacy** book is fully trackable via the unchanged write path
/// (TC-R1-MIG-008).
BookRepository _repoFor(AppDatabase db) => BookRepositoryImpl(
      db,
      db.bookDao,
      db.readingEntryDao,
      const NoopReminderScheduler(),
      tempBookFileStore(),
    );

/// Whether a table named [name] currently exists in the schema (via
/// `sqlite_master`). Used to assert the v7→v8 drop of `habits` and the
/// presence of `goals` after upgrades reach v8.
Future<bool> _tableExists(AppDatabase db, String name) async {
  final rows = await db.customSelect(
    "SELECT name FROM sqlite_master WHERE type='table' AND name = ?",
    variables: [Variable<String>(name)],
  ).get();
  return rows.isNotEmpty;
}

/// Row count of [table] (must exist) — small helper for the v8 group.
Future<int> _rowCount(AppDatabase db, String table) async {
  final row =
      await db.customSelect('SELECT COUNT(*) AS c FROM "$table"').getSingle();
  return row.read<int>('c');
}

void main() {
  group('migration v1 -> v2 (ACH-11 / ACH-18)', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('read_log_mig_test');
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    /// Builds a v1 database file seeded with [bookCount] books (each with one
    /// reading entry) and returns its [File]. The v1 connection is fully closed
    /// before returning so the v2 `AppDatabase` can re-open the same file. Book
    /// ids are AUTOINCREMENT, so the i-th seeded book has id `i + 1`.
    File seedV1File({int bookCount = 1}) {
      final file = File(p.join(tempDir.path, 'v1.sqlite'));
      final books = <V1BookSeed>[];
      final entries = <V1EntrySeed>[];
      for (var i = 0; i < bookCount; i++) {
        books.add(
          V1BookSeed(
            title: i == 0 ? 'Dune' : 'Sapiens $i',
            totalPages: 412 + i,
          ),
        );
        entries.add(
          V1EntrySeed(
            bookId: i + 1,
            isoDate: '2026-06-14',
            endPage: 40,
            pagesRead: 40,
          ),
        );
      }
      buildV1DatabaseFile(file.path, books: books, entries: entries);
      return file;
    }

    test(
        'TC-HMIG-001 v1 fixture upgrades to v2: data intact + new surface present',
        () async {
      final file = seedV1File();

      // Construct the real (current = v5) database on the seeded v1 file and
      // force-open, which runs beforeOpen (FK pragma) + onUpgrade(1 -> 5). The
      // v1 → v2 surface this test asserts is applied by the from<2 block on the
      // way to v5; the v2 → v3, v3 → v4 and v4 → v5 additions are covered by the
      // dedicated groups below. (The schema is now v5 — there is no v2/v3/v4-only
      // build.)
      final db = AppDatabase(NativeDatabase(file));
      addTearDown(db.close);
      await db.customSelect('SELECT 1').get();

      // (g) schemaVersion is the current 8 (v1 fully upgraded through v2..v8).
      expect(db.schemaVersion, 8);

      // (a) the pre-existing book is intact.
      final book = await db.bookDao.getById(1);
      expect(book, isNotNull);
      expect(book!.title, 'Dune');
      expect(book.totalPages, 412);
      expect(book.startPage, 0);
      expect(book.currentPage, 0);

      // (c) the migrated book has reminderEnabled == false (backfilled by the
      //     column default) and reminderTime == null.
      expect(book.reminderEnabled, isFalse);
      expect(book.reminderTime, isNull);

      // (e) Books.categoryId column exists and is null on the migrated row.
      expect(book.categoryId, isNull);

      // (b) the pre-existing reading entry is intact.
      final entries = await db.readingEntryDao
          .watchEntriesInRange('2000-01-01', '2999-12-31')
          .first;
      expect(entries, hasLength(1));
      final entry = entries.single;
      expect(entry.bookId, 1);
      expect(entry.date, '2026-06-14');
      expect(entry.endPage, 40);
      expect(entry.pagesRead, 40);

      // (d) the legacy `habits` table is DROPPED on the way to v8 (the v7→v8
      //     destructive migration), and the new `goals` table is present+empty.
      expect(await _tableExists(db, 'habits'), isFalse);
      expect(await _tableExists(db, 'goals'), isTrue);
      expect(await _rowCount(db, 'goals'), 0);

      // (f) PRAGMA foreign_keys is ON after the upgrade.
      expect(await foreignKeysEnabled(db), isTrue);
    });

    test('TC-HMIG-002 additive / non-destructive: no rows lost or duplicated',
        () async {
      final file = seedV1File();
      final db = AppDatabase(NativeDatabase(file));
      addTearDown(db.close);
      await db.customSelect('SELECT 1').get();

      final books = await db.bookDao.watchActiveBooks().first;
      expect(books, hasLength(1));
      expect(books.single.title, 'Dune');

      final entries = await db.readingEntryDao
          .watchEntriesInRange('2000-01-01', '2999-12-31')
          .first;
      expect(entries, hasLength(1));
      expect(entries.single.endPage, 40);
    });

    test('TC-HMIG-003 fresh onCreate builds full schema (no upgrade)',
        () async {
      // A brand-new empty DB takes the onCreate path (createAll), not onUpgrade.
      final db = newTestDatabase();
      addTearDown(db.close);

      expect(db.schemaVersion, 8);
      expect(await foreignKeysEnabled(db), isTrue);
      // All tables exist and are empty.
      expect(await db.bookDao.watchActiveBooks().first, isEmpty);
      expect(
        await db.readingEntryDao
            .watchEntriesInRange('2000-01-01', '2999-12-31')
            .first,
        isEmpty,
      );
      // The new `goals` table is present + empty; `habits` does not exist.
      expect(await _tableExists(db, 'goals'), isTrue);
      expect(await _rowCount(db, 'goals'), 0);
      expect(await _tableExists(db, 'habits'), isFalse);

      // The new Books columns are queryable on a freshly inserted row.
      final id = await db.bookDao.insertBook(
        BooksCompanion.insert(
          title: 'Dune',
          totalPages: 412,
          createdAt: DateTime.utc(2026, 6, 1),
        ),
      );
      final book = await db.bookDao.getById(id);
      expect(book!.reminderEnabled, isFalse);
      expect(book.reminderTime, isNull);
      expect(book.categoryId, isNull);
    });

    test(
        'TC-HMIG-004 reminderEnabled default backfills every pre-existing book',
        () async {
      // Two pre-existing books: the ADD COLUMN ... DEFAULT 0 must backfill both
      // (a NOT NULL add without a default would have thrown on a non-empty
      // table — Eng A-4.2).
      final file = seedV1File(bookCount: 2);
      final db = AppDatabase(NativeDatabase(file));
      addTearDown(db.close);
      await db.customSelect('SELECT 1').get();

      final books = await db.bookDao.getAllBooks();
      expect(books, hasLength(2));
      for (final book in books) {
        expect(book.reminderEnabled, isFalse);
        expect(book.reminderTime, isNull);
        expect(book.categoryId, isNull);
      }
    });
  });

  group('migration v2 -> v3 (AC-R17 / AC-MIGRATE-COMPAT / C2)', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('read_log_mig_v3_test');
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    /// Builds a v2 database file seeded with [bookCount] books (each with one
    /// reading entry), plus [habitCount] habits, and returns its [File]. The v2
    /// connection is fully closed before returning so the v3 `AppDatabase` can
    /// re-open the same file. Book ids are AUTOINCREMENT, so the i-th seeded book
    /// has id `i + 1`.
    File seedV2File({int bookCount = 1, int habitCount = 0}) {
      final file = File(p.join(tempDir.path, 'v2.sqlite'));
      final books = <V2BookSeed>[];
      final entries = <V2EntrySeed>[];
      final habits = <V2HabitSeed>[];
      for (var i = 0; i < bookCount; i++) {
        books.add(
          V2BookSeed(
            title: i == 0 ? 'Dune' : 'Sapiens $i',
            totalPages: 412 + i,
            currentPage: 40,
            reminderEnabled: i == 0,
            reminderTime: i == 0 ? '08:30' : null,
          ),
        );
        entries.add(
          V2EntrySeed(
            bookId: i + 1,
            isoDate: '2026-06-14',
            endPage: 40,
            pagesRead: 40,
          ),
        );
      }
      for (var i = 0; i < habitCount; i++) {
        habits.add(V2HabitSeed(name: 'Habit $i', sortOrder: i));
      }
      buildV2DatabaseFile(
        file.path,
        books: books,
        entries: entries,
        habits: habits,
      );
      return file;
    }

    /// Opens [file] as the current ([AppDatabase], now v4) with the
    /// deterministic [fake] id generator wired into the constructor (so the
    /// UUID backfill is assertable), force-opens to run `onUpgrade(2 -> 4)` (the
    /// v2→v3 surface this group asserts is applied by the from<3 block on the
    /// way to v4; the v3→v4 column is covered by the dedicated group below), and
    /// registers teardown.
    Future<AppDatabase> openV3(File file, FakeIdGenerator fake) async {
      final db = AppDatabase(NativeDatabase(file), newId: fake.next);
      addTearDown(db.close);
      await db.customSelect('SELECT 1').get();
      return db;
    }

    test(
        'TC-R1-MIG-001 legacy book row fully preserved (title/author/pages/'
        'reminder cols)', () async {
      final file = seedV2File();
      final db = await openV3(file, FakeIdGenerator());

      expect(db.schemaVersion, 8);

      final book = await db.bookDao.getById(1);
      expect(book, isNotNull);
      expect(book!.title, 'Dune');
      expect(book.author, 'Frank Herbert');
      expect(book.totalPages, 412);
      expect(book.startPage, 0);
      expect(book.currentPage, 40);
      expect(book.finishedAt, isNull);
      // v2 reminder/category columns survive untouched.
      expect(book.reminderEnabled, isTrue);
      expect(book.reminderTime, '08:30');
      expect(book.categoryId, isNull);
    });

    test('TC-R1-MIG-002 uuid backfilled non-null on books AND reading_entries',
        () async {
      final file = seedV2File();
      final fake = FakeIdGenerator();
      final db = await openV3(file, fake);

      // Books are backfilled first, then reading_entries (migration order).
      final book = await db.bookDao.getById(1);
      expect(book!.uuid, isNotNull);
      expect(book.uuid, fake.idAt(1)); // uuid-0001 (first id minted).

      final entries = await db.readingEntryDao
          .watchEntriesInRange('2000-01-01', '2999-12-31')
          .first;
      expect(entries.single.uuid, isNotNull);
      expect(entries.single.uuid, fake.idAt(2)); // uuid-0002.
    });

    test(
        'TC-R1-MIG-003 distinct uuids + UNIQUE index active (dup INSERT throws)',
        () async {
      final file = seedV2File(bookCount: 3);
      final fake = FakeIdGenerator();
      final db = await openV3(file, fake);

      final books = await db.bookDao.getAllBooks();
      expect(books, hasLength(3));
      final uuids = books.map((b) => b.uuid).toList();
      expect(uuids, [fake.idAt(1), fake.idAt(2), fake.idAt(3)]);
      expect(uuids.toSet(), hasLength(3)); // all distinct.

      // A raw INSERT of a duplicate uuid must violate the UNIQUE index.
      await expectLater(
        db.customInsert(
          'INSERT INTO books (title, author, total_pages, created_at, format, '
          'uuid) VALUES (?, ?, ?, ?, ?, ?)',
          variables: [
            const Variable<String>('Dupe'),
            const Variable<String>(''),
            const Variable<int>(100),
            Variable<int>(driftEpochSeconds(DateTime.utc(2026, 6, 1))),
            const Variable<String>('fb2'),
            Variable<String>(fake.idAt(1)), // already used by book #1.
          ],
        ),
        throwsA(anything),
      );
    });

    test('TC-R1-MIG-004 new Books v3 columns exist and default sanely',
        () async {
      final file = seedV2File();
      final db = await openV3(file, FakeIdGenerator());

      final book = await db.bookDao.getById(1);
      // Pre-existing manual rows are marked legacy (see TC-R1-MIG-LEGACY too).
      expect(book!.format, 'legacy');
      expect(book.filePath, isNull);
      expect(book.fileHash, isNull);
      expect(book.totalChars, 0);
      expect(book.seriesName, isNull);
      expect(book.seriesIndex, isNull);
      expect(book.bookmarkOffset, 0);
      expect(book.confirmedOffset, 0);
    });

    test('TC-R1-MIG-005 reader_settings table created, queryable, upsertable',
        () async {
      final file = seedV2File();
      final db = await openV3(file, FakeIdGenerator());

      // Empty to start.
      expect(await db.readerSettingsDao.globalRow(), isNull);

      // A global-default row can be inserted and read back.
      await db.readerSettingsDao.upsertGlobal(
        const ReaderSettingsCompanion(
          fontScale: Value(1.0),
          fontFamily: Value('serif'),
          themeMode: Value('day'),
        ),
      );
      final global = await db.readerSettingsDao.globalRow();
      expect(global, isNotNull);
      expect(global!.bookId, isNull);
      expect(global.fontFamily, 'serif');
    });

    test('TC-R1-MIG-006 PRAGMA foreign_keys ON after the v3 upgrade', () async {
      final file = seedV2File();
      final db = await openV3(file, FakeIdGenerator());
      expect(await foreignKeysEnabled(db), isTrue);
    });

    test(
        'TC-R1-MIG-007 additive / non-destructive: book + entry rows intact, '
        'pagesRead unchanged; habits dropped at v8', () async {
      // The v2 fixture still seeds a habit row (v2 legitimately had `habits`),
      // but the upgrade to v8 DROPs that table — the book/entry additive
      // assertions hold; the habit row is legitimately discarded.
      final file = seedV2File(bookCount: 2, habitCount: 1);
      final db = await openV3(file, FakeIdGenerator());

      final books = await db.bookDao.getAllBooks();
      expect(books, hasLength(2));

      final entries = await db.readingEntryDao
          .watchEntriesInRange('2000-01-01', '2999-12-31')
          .first;
      expect(entries, hasLength(2));
      // pagesRead is preserved as-is — migration never recomputes.
      for (final e in entries) {
        expect(e.pagesRead, 40);
      }

      // The legacy habits table is gone at v8; goals is present + empty.
      expect(await _tableExists(db, 'habits'), isFalse);
      expect(await _tableExists(db, 'goals'), isTrue);
      expect(await _rowCount(db, 'goals'), 0);
    });

    test('TC-R1-MIG-008 legacy book stays fully trackable (updateCurrentPage)',
        () async {
      // A legacy book with entries on 06-03/06-04, then a v3-era page update on
      // 06-05 drives stats exactly like an FB2 book.
      final file = File(p.join(tempDir.path, 'v2.sqlite'));
      buildV2DatabaseFile(
        file.path,
        books: const [V2BookSeed(title: 'Dune', totalPages: 412)],
        entries: const [
          V2EntrySeed(
            bookId: 1,
            isoDate: '2026-06-03',
            endPage: 30,
            pagesRead: 30,
          ),
          V2EntrySeed(
            bookId: 1,
            isoDate: '2026-06-04',
            endPage: 60,
            pagesRead: 30,
          ),
        ],
      );
      final db = await openV3(file, FakeIdGenerator());

      final repo = _repoFor(db);
      final result = await repo.updateCurrentPage(
        1,
        90,
        now: DateTime(2026, 6, 5, 9),
      );
      expect(result.isSuccess, isTrue);
      // Delta from the 06-04 baseline (60) to 90 = 30 pages on 06-05.
      expect(result.dataOrNull, 30);

      final today = await db.readingEntryDao.sumPagesInRange(
        '2026-06-05',
        '2026-06-05',
      );
      expect(today, 30);
    });

    test('TC-R1-MIG-009 fresh v3 onCreate: all tables incl. reader_settings',
        () async {
      final db = newTestDatabase();
      addTearDown(db.close);

      expect(db.schemaVersion, 8);
      expect(await foreignKeysEnabled(db), isTrue);
      expect(await db.bookDao.watchActiveBooks().first, isEmpty);
      // Fresh onCreate has no `habits` table; `goals` is present + empty.
      expect(await _tableExists(db, 'habits'), isFalse);
      expect(await _tableExists(db, 'goals'), isTrue);
      // reader_settings exists and is empty; a global row round-trips.
      expect(await db.readerSettingsDao.globalRow(), isNull);
      await db.readerSettingsDao.upsertGlobal(
        const ReaderSettingsCompanion(fontFamily: Value('sans')),
      );
      expect((await db.readerSettingsDao.globalRow())!.fontFamily, 'sans');
    });

    test(
        'TC-R1-MIG-010 populated table upgrades (nullable -> backfill -> unique '
        'index) without throwing', () async {
      // The regression guard for C2: a naive addColumn(uuid NOT NULL UNIQUE) on a
      // populated table would throw; the 3-step path must open cleanly.
      final file = seedV2File(bookCount: 2);
      final fake = FakeIdGenerator();
      // If the order were wrong this open() would throw and fail the test.
      final db = await openV3(file, fake);
      final books = await db.bookDao.getAllBooks();
      expect(books.every((b) => b.uuid != null), isTrue);
      expect(books.map((b) => b.uuid).toSet(), hasLength(2));
    });
  });

  // ---------------------------------------------------------------------------
  // v3 → v4 (reader side margins — reader-polish-2 Task B / AC-P6). A frozen v3
  // fixture (`test/helpers/v3_schema.dart`, mirroring the v2 pattern) is opened
  // at the current v4 schema; the single additive `reader_settings.reading_
  // margin TEXT DEFAULT 'none'` column must backfill existing rows and the rest
  // of the v3 data must survive untouched.
  // ---------------------------------------------------------------------------
  group('migration v3 -> v4 (reader margins / AC-P6)', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('read_log_mig_v4_test');
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    /// Builds a v3 database file with one FB2 book + a global-default
    /// reader-settings row and a per-book override row (NO `reading_margin`
    /// column at v3), returning its [File]. The v3 connection is fully closed so
    /// the v4 `AppDatabase` can re-open the same file.
    File seedV3File() {
      final file = File(p.join(tempDir.path, 'v3.sqlite'));
      buildV3DatabaseFile(
        file.path,
        books: const [
          V3BookSeed(
            title: 'Dune',
            uuid: 'uuid-book-1',
            confirmedOffset: 3000,
            bookmarkOffset: 4200,
          ),
        ],
        readerSettings: const [
          // The global-default row (bookId null).
          V3ReaderSettingsSeed(
            fontScale: 1.2,
            fontFamily: 'serif',
            themeMode: 'night',
            orientationLock: 'landscape',
          ),
          // A per-book override row for book #1.
          V3ReaderSettingsSeed(
            bookId: 1,
            fontFamily: 'sans',
          ),
        ],
      );
      return file;
    }

    /// Opens [file] as the current (v4) [AppDatabase] and force-opens to run
    /// `onUpgrade(3 -> 4)`, registering teardown.
    Future<AppDatabase> openV4(File file) async {
      final db = AppDatabase(NativeDatabase(file));
      addTearDown(db.close);
      await db.customSelect('SELECT 1').get();
      return db;
    }

    test('TC-MIG-V3V4-001 v3 fixture upgrades to v4 (schemaVersion bumped)',
        () async {
      final db = await openV4(seedV3File());
      expect(db.schemaVersion, 8);
      expect(await foreignKeysEnabled(db), isTrue);
    });

    test(
        'TC-MIG-V3V4-002 reading_margin column added, defaults "none" on every '
        'pre-existing reader_settings row (global + per-book)', () async {
      final db = await openV4(seedV3File());

      // Both pre-existing rows survive and read back `reading_margin == 'none'`
      // (the column default backfilled them — AC-P4/P6).
      final global = await db.readerSettingsDao.globalRow();
      expect(global, isNotNull);
      expect(global!.readingMargin, 'none');
      // The other (non-margin) fields are untouched.
      expect(global.fontScale, 1.2);
      expect(global.themeMode, 'night');
      expect(global.orientationLock, 'landscape');

      final perBook = await db.readerSettingsDao.rowForBook(1);
      expect(perBook, isNotNull);
      expect(perBook!.readingMargin, 'none');
      expect(perBook.fontFamily, 'sans');
    });

    test(
        'TC-MIG-V3V4-003 existing book row + offsets survive the v3->v4 upgrade',
        () async {
      final db = await openV4(seedV3File());

      final book = await db.bookDao.getById(1);
      expect(book, isNotNull);
      expect(book!.title, 'Dune');
      expect(book.uuid, 'uuid-book-1');
      expect(book.format, 'fb2');
      expect(book.confirmedOffset, 3000);
      expect(book.bookmarkOffset, 4200);
    });

    test(
        'TC-MIG-V3V4-004 a new reader-settings write round-trips the margin '
        'after the upgrade', () async {
      final db = await openV4(seedV3File());

      // Upsert a per-book row carrying an explicit non-default margin.
      await db.readerSettingsDao.upsertForBook(
        1,
        const ReaderSettingsCompanion(
          fontFamily: Value('serif'),
          readingMargin: Value('large'),
        ),
      );
      final resolved = await db.readerSettingsDao.effectiveFor(1);
      expect(resolved.readingMargin, 'large');
    });

    test(
        'TC-MIG-V3V4-005 fresh v4 onCreate: reading_margin present + defaults '
        'none on a new row', () async {
      final db = newTestDatabase();
      addTearDown(db.close);

      await db.readerSettingsDao.upsertGlobal(
        const ReaderSettingsCompanion(fontFamily: Value('sans')),
      );
      final global = await db.readerSettingsDao.globalRow();
      expect(global!.readingMargin, 'none'); // SQL column default.
      // And effectiveFor falls back to the AC-P4 'none' default with no rows.
      final db2 = newTestDatabase();
      addTearDown(db2.close);
      final bookId = await seedBook(BookDao(db2));
      final resolved = await db2.readerSettingsDao.effectiveFor(bookId);
      expect(resolved.readingMargin, 'none');
    });
  });

  // ---------------------------------------------------------------------------
  // v4 → v5 (configurable reading controls — Epic A / A0b / TC-A-MIG-001/002). A
  // frozen v4 fixture (`test/helpers/v4_schema.dart`, mirroring the v3 pattern)
  // is opened at the current v5 schema; the single additive `reader_controls`
  // table must be created EMPTY (the store materialises the default row lazily,
  // NOT the migration — no double-insert) and the rest of the v4 data must
  // survive untouched.
  // ---------------------------------------------------------------------------
  group('migration v4 -> v5 (reading controls / AC-NF)', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('read_log_mig_v5_test');
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    /// Builds a v4 database file with one FB2 book + a reading entry + a habit +
    /// a global-default and a per-book reader-settings row (NO `reader_controls`
    /// table at v4), returning its [File]. The v4 connection is fully closed so
    /// the v5 `AppDatabase` can re-open the same file.
    File seedV4File() {
      final file = File(p.join(tempDir.path, 'v4.sqlite'));
      buildV4DatabaseFile(
        file.path,
        books: const [
          V4BookSeed(
            title: 'Dune',
            uuid: 'uuid-book-1',
            confirmedOffset: 3000,
            bookmarkOffset: 4200,
          ),
        ],
        entries: const [
          V4EntrySeed(
            bookId: 1,
            isoDate: '2026-06-14',
            endPage: 40,
            pagesRead: 40,
          ),
        ],
        habits: const [V4HabitSeed(name: 'Read 50 pages a day')],
        readerSettings: const [
          V4ReaderSettingsSeed(
            fontScale: 1.2,
            fontFamily: 'serif',
            themeMode: 'night',
            orientationLock: 'landscape',
            readingMargin: 'small',
          ),
          V4ReaderSettingsSeed(bookId: 1, fontFamily: 'sans'),
        ],
      );
      return file;
    }

    /// Opens [file] as the current (v5) [AppDatabase] and force-opens to run
    /// `onUpgrade(4 -> 5)`, registering teardown.
    Future<AppDatabase> openV5(File file) async {
      final db = AppDatabase(NativeDatabase(file));
      addTearDown(db.close);
      await db.customSelect('SELECT 1').get();
      return db;
    }

    Future<int> controlsRowCount(AppDatabase db) async {
      final row = await db
          .customSelect('SELECT COUNT(*) AS c FROM reader_controls')
          .getSingle();
      return row.read<int>('c');
    }

    test(
        'TC-A-MIG-001 v4->v5 creates the reader_controls table; prior data '
        'preserved', () async {
      final db = await openV5(seedV4File());

      expect(db.schemaVersion, 8);
      expect(await foreignKeysEnabled(db), isTrue);

      // The reader_controls table now exists and is queryable (no throw).
      expect(await controlsRowCount(db), 0);

      // The seeded book / entry / reader_settings rows are all intact; the v4
      // habit row is legitimately DROPPED on the way to v8.
      final book = await db.bookDao.getById(1);
      expect(book, isNotNull);
      expect(book!.title, 'Dune');
      expect(book.uuid, 'uuid-book-1');
      expect(book.confirmedOffset, 3000);
      expect(book.bookmarkOffset, 4200);

      final entries = await db.readingEntryDao
          .watchEntriesInRange('2000-01-01', '2999-12-31')
          .first;
      expect(entries, hasLength(1));
      expect(entries.single.endPage, 40);
      expect(entries.single.pagesRead, 40);

      // Habits dropped at v8; goals present + empty.
      expect(await _tableExists(db, 'habits'), isFalse);
      expect(await _tableExists(db, 'goals'), isTrue);

      final global = await db.readerSettingsDao.globalRow();
      expect(global, isNotNull);
      expect(global!.themeMode, 'night');
      expect(global.readingMargin, 'small');
      final perBook = await db.readerSettingsDao.rowForBook(1);
      expect(perBook, isNotNull);
      expect(perBook!.fontFamily, 'sans');
    });

    test('TC-A-MIG-002 the migration does NOT insert a controls row (lazy)',
        () async {
      // Immediately post-migration (before any store access) the table is EMPTY:
      // the default row is materialised only on first store read — guards
      // against the migration + store both inserting (a duplicate-row bug).
      final db = await openV5(seedV4File());
      expect(await controlsRowCount(db), 0);
    });

    test('fresh v5 onCreate: reader_controls present + empty', () async {
      final db = newTestDatabase();
      addTearDown(db.close);
      expect(db.schemaVersion, 8);
      expect(await foreignKeysEnabled(db), isTrue);
      expect(await controlsRowCount(db), 0);
      // The DAO reads back null on the empty table.
      expect(await db.readerControlsDao.getRow(), isNull);
    });
  });

  // ---------------------------------------------------------------------------
  // v5 → v6 (user bookmarks + highlights — Epic C / S1 / TC-C-MIG-001/002/003).
  // A frozen v5 fixture (`test/helpers/v5_schema.dart`, mirroring the v4 pattern)
  // is opened at the current v6 schema; the two additive `bookmarks`/`highlights`
  // tables must be created EMPTY (no fabricated rows) and the rest of the v5
  // data — including the resume/progress offsets on Books — must survive
  // untouched (AC-C7).
  // ---------------------------------------------------------------------------
  group('migration v5 -> v6 (bookmarks + highlights / AC-NF / AC-C7)', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('read_log_mig_v6_test');
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    /// Builds a v5 database file with one FB2 book (NON-ZERO bookmark/confirmed
    /// offsets so AC-C7 is exercised) + a reading entry + a habit + a global and
    /// a per-book reader-settings row + the single reader_controls row (NO
    /// bookmarks/highlights tables at v5), returning its [File]. The v5
    /// connection is fully closed so the v6 `AppDatabase` can re-open the file.
    File seedV5File() {
      final file = File(p.join(tempDir.path, 'v5.sqlite'));
      buildV5DatabaseFile(
        file.path,
        books: const [
          V5BookSeed(
            title: 'Dune',
            uuid: 'uuid-book-1',
            confirmedOffset: 3000,
            bookmarkOffset: 4200,
          ),
        ],
        entries: const [
          V5EntrySeed(
            bookId: 1,
            isoDate: '2026-06-14',
            endPage: 40,
            pagesRead: 40,
          ),
        ],
        habits: const [V5HabitSeed(name: 'Read 50 pages a day')],
        readerSettings: const [
          V5ReaderSettingsSeed(
            fontScale: 1.2,
            fontFamily: 'serif',
            themeMode: 'night',
            orientationLock: 'landscape',
            readingMargin: 'small',
          ),
          V5ReaderSettingsSeed(bookId: 1, fontFamily: 'sans'),
        ],
        controls: const [V5ControlsSeed(brightness: 0.7)],
      );
      return file;
    }

    /// Opens [file] as the current (v6) [AppDatabase] and force-opens to run
    /// `onUpgrade(5 -> 6)`, registering teardown.
    Future<AppDatabase> openV6(File file) async {
      final db = AppDatabase(NativeDatabase(file));
      addTearDown(db.close);
      await db.customSelect('SELECT 1').get();
      return db;
    }

    Future<int> tableRowCount(AppDatabase db, String table) async {
      final row =
          await db.customSelect('SELECT COUNT(*) AS c FROM $table').getSingle();
      return row.read<int>('c');
    }

    test(
        'TC-C-MIG-001 v5->v6 creates bookmarks + highlights; prior data '
        'preserved', () async {
      final db = await openV6(seedV5File());

      expect(db.schemaVersion, 8);
      expect(await foreignKeysEnabled(db), isTrue);

      // The new tables exist and are queryable (no throw) and empty.
      expect(await tableRowCount(db, 'bookmarks'), 0);
      expect(await tableRowCount(db, 'highlights'), 0);
      // They are usable via the DAO immediately post-migration.
      expect(await db.bookmarksDao.watchBookmarksForBook(1).first, isEmpty);
      expect(await db.bookmarksDao.watchHighlightsForBook(1).first, isEmpty);

      // The seeded book / entry / reader_settings / reader_controls rows are ALL
      // intact; the v5 habit row is legitimately DROPPED on the way to v8.
      final book = await db.bookDao.getById(1);
      expect(book, isNotNull);
      expect(book!.title, 'Dune');
      expect(book.uuid, 'uuid-book-1');

      final entries = await db.readingEntryDao
          .watchEntriesInRange('2000-01-01', '2999-12-31')
          .first;
      expect(entries, hasLength(1));
      expect(entries.single.endPage, 40);
      expect(entries.single.pagesRead, 40);

      // Habits dropped at v8; goals present + empty.
      expect(await _tableExists(db, 'habits'), isFalse);
      expect(await _tableExists(db, 'goals'), isTrue);

      final global = await db.readerSettingsDao.globalRow();
      expect(global, isNotNull);
      expect(global!.themeMode, 'night');
      expect(global.readingMargin, 'small');
      final perBook = await db.readerSettingsDao.rowForBook(1);
      expect(perBook, isNotNull);
      expect(perBook!.fontFamily, 'sans');

      // The reader_controls row survives (brightness preserved).
      final controls = await db.readerControlsDao.getRow();
      expect(controls, isNotNull);
      expect(controls!.brightness, closeTo(0.7, 1e-9));
    });

    test(
        'TC-C-MIG-002 the migration inserts NO bookmark/highlight rows (empty)',
        () async {
      // Immediately post-migration both new tables are EMPTY — the migration
      // only CREATEs them; rows appear only when the user creates them.
      final db = await openV6(seedV5File());
      expect(await tableRowCount(db, 'bookmarks'), 0);
      expect(await tableRowCount(db, 'highlights'), 0);
    });

    test(
        'TC-C-MIG-003 Books.bookmarkOffset/confirmedOffset survive the v6 step '
        'unchanged (AC-C7)', () async {
      final db = await openV6(seedV5File());
      final book = await db.bookDao.getById(1);
      // The single resume/progress offsets are byte-for-byte unchanged — the
      // multi-bookmark feature is a SEPARATE table and the v6 migration never
      // writes them.
      expect(book!.bookmarkOffset, 4200);
      expect(book.confirmedOffset, 3000);
    });

    test(
        'TC-C-MIG-003b cascade-FK active: deleting the book empties its new '
        'tables', () async {
      final db = await openV6(seedV5File());
      // Seed a bookmark + highlight on the migrated book, then delete the book.
      await db.bookmarksDao.insertBookmark(
        BookmarksCompanion.insert(
          bookId: 1,
          charOffset: 1000,
          title: 'Page 1',
          createdAt: DateTime(2026, 6, 12),
        ),
      );
      await db.bookmarksDao.insertHighlight(
        HighlightsCompanion.insert(
          bookId: 1,
          startOffset: 10,
          endOffset: 20,
          colorId: 0,
          snippet: 'x',
          createdAt: DateTime(2026, 6, 12),
        ),
      );
      await (db.delete(db.books)..where((b) => b.id.equals(1))).go();
      expect(await tableRowCount(db, 'bookmarks'), 0);
      expect(await tableRowCount(db, 'highlights'), 0);
    });

    test('fresh v6 onCreate: bookmarks + highlights present + empty', () async {
      final db = newTestDatabase();
      addTearDown(db.close);
      expect(db.schemaVersion, 8);
      expect(await foreignKeysEnabled(db), isTrue);
      expect(await tableRowCount(db, 'bookmarks'), 0);
      expect(await tableRowCount(db, 'highlights'), 0);
    });
  });

  // ---------------------------------------------------------------------------
  // v6 → v7 (reader body font weight + line spacing — reader-display-2). A frozen
  // v6 fixture (`test/helpers/v6_schema.dart`, mirroring the v5 pattern) is opened
  // at the current v7 schema; the two additive nullable `reader_settings.
  // font_weight` / `line_spacing` TEXT columns must be added (backfilled NULL on
  // every pre-existing row) and the rest of the v6 data must survive untouched.
  // ---------------------------------------------------------------------------
  group('migration v6 -> v7 (reader font weight + line spacing)', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('read_log_mig_v7_test');
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    /// Builds a v6 database file with one FB2 book + a reading entry + a habit +
    /// a global-default and a per-book reader-settings row (NO `font_weight`/
    /// `line_spacing` columns at v6), returning its [File]. The v6 connection is
    /// fully closed so the v7 `AppDatabase` can re-open the same file.
    File seedV6File() {
      final file = File(p.join(tempDir.path, 'v6.sqlite'));
      buildV6DatabaseFile(
        file.path,
        books: const [
          V6BookSeed(
            title: 'Dune',
            uuid: 'uuid-book-1',
            confirmedOffset: 3000,
            bookmarkOffset: 4200,
          ),
        ],
        entries: const [
          V6EntrySeed(
            bookId: 1,
            isoDate: '2026-06-14',
            endPage: 40,
            pagesRead: 40,
          ),
        ],
        habits: const [V6HabitSeed(name: 'Read 50 pages a day')],
        readerSettings: const [
          V6ReaderSettingsSeed(
            fontScale: 1.2,
            fontFamily: 'serif',
            themeMode: 'night',
            orientationLock: 'landscape',
            readingMargin: 'small',
          ),
          V6ReaderSettingsSeed(bookId: 1, fontFamily: 'sans'),
        ],
      );
      return file;
    }

    /// Opens [file] as the current (v7) [AppDatabase] and force-opens to run
    /// `onUpgrade(6 -> 7)`, registering teardown.
    Future<AppDatabase> openV7(File file) async {
      final db = AppDatabase(NativeDatabase(file));
      addTearDown(db.close);
      await db.customSelect('SELECT 1').get();
      return db;
    }

    Future<bool> columnExists(AppDatabase db, String column) async {
      final rows =
          await db.customSelect('PRAGMA table_info("reader_settings")').get();
      return rows.any((r) => r.read<String>('name') == column);
    }

    test(
        'TC-MIG-V6V7-001 v6 fixture upgrades to v7 (schemaVersion bumped); '
        'font_weight + line_spacing columns added', () async {
      final db = await openV7(seedV6File());
      expect(db.schemaVersion, 8);
      expect(await foreignKeysEnabled(db), isTrue);
      // The two new columns now exist on the reader_settings table.
      expect(await columnExists(db, 'font_weight'), isTrue);
      expect(await columnExists(db, 'line_spacing'), isTrue);
    });

    test(
        'TC-MIG-V6V7-002 pre-existing reader_settings rows survive; the new '
        'columns backfill NULL → resolve to the defaults', () async {
      final db = await openV7(seedV6File());

      // Both pre-existing rows survive; the non-new fields are untouched.
      final global = await db.readerSettingsDao.globalRow();
      expect(global, isNotNull);
      expect(global!.fontScale, 1.2);
      expect(global.themeMode, 'night');
      expect(global.readingMargin, 'small');
      // The new columns backfilled NULL (inherit) on every pre-existing row.
      expect(global.fontWeight, isNull);
      expect(global.lineSpacing, isNull);

      final perBook = await db.readerSettingsDao.rowForBook(1);
      expect(perBook, isNotNull);
      expect(perBook!.fontFamily, 'sans');
      expect(perBook.fontWeight, isNull);
      expect(perBook.lineSpacing, isNull);

      // The field-level merge resolves NULL → the hardcoded defaults.
      final resolved = await db.readerSettingsDao.effectiveFor(1);
      // Resolves to the hardcoded defaults: regular weight, normal spacing.
      expect(resolved.fontWeight, ReaderSettingsDefaults.fontWeight);
      expect(resolved.lineSpacing, ReaderSettingsDefaults.lineSpacing);
    });

    test(
        'TC-MIG-V6V7-003 existing book / entry survive the upgrade; habits '
        'dropped at v8', () async {
      final db = await openV7(seedV6File());

      final book = await db.bookDao.getById(1);
      expect(book, isNotNull);
      expect(book!.title, 'Dune');
      expect(book.uuid, 'uuid-book-1');
      expect(book.confirmedOffset, 3000);
      expect(book.bookmarkOffset, 4200);

      final entries = await db.readingEntryDao
          .watchEntriesInRange('2000-01-01', '2999-12-31')
          .first;
      expect(entries, hasLength(1));
      expect(entries.single.pagesRead, 40);

      // The v6 habit row is legitimately DROPPED on the way to v8.
      expect(await _tableExists(db, 'habits'), isFalse);
      expect(await _tableExists(db, 'goals'), isTrue);
    });

    test(
        'TC-MIG-V6V7-004 a new reader-settings write round-trips the weight + '
        'spacing after the upgrade', () async {
      final db = await openV7(seedV6File());

      // Upsert a per-book row carrying explicit non-default weight + spacing.
      await db.readerSettingsDao.upsertForBook(
        1,
        const ReaderSettingsCompanion(
          fontFamily: Value('serif'),
          fontWeight: Value('semibold'),
          lineSpacing: Value('loose'),
        ),
      );
      final resolved = await db.readerSettingsDao.effectiveFor(1);
      expect(resolved.fontWeight, 'semibold');
      expect(resolved.lineSpacing, 'loose');
    });

    test(
        'TC-MIG-V6V7-005 fresh v7 onCreate: font_weight + line_spacing present + '
        'default-resolve on a new DB', () async {
      final db = newTestDatabase();
      addTearDown(db.close);

      expect(db.schemaVersion, 8);
      expect(await columnExists(db, 'font_weight'), isTrue);
      expect(await columnExists(db, 'line_spacing'), isTrue);

      // With no rows, effectiveFor falls back to the hardcoded defaults.
      final bookId = await seedBook(BookDao(db));
      final resolved = await db.readerSettingsDao.effectiveFor(bookId);
      expect(resolved.fontWeight, ReaderSettingsDefaults.fontWeight);
      expect(resolved.lineSpacing, ReaderSettingsDefaults.lineSpacing);
    });
  });

  // ---------------------------------------------------------------------------
  // v7 → v8 (reading Goals replace auto-derived Habits — goals-and-analytics /
  // AC-G1 / TC-G-MIG-001). A frozen v7 fixture (`test/helpers/v7_schema.dart`,
  // mirroring the v6 pattern) seeded WITH habit rows is opened at the current v8
  // schema. This is the ONLY DESTRUCTIVE migration: the `habits` table is
  // DROPPED (assert via `sqlite_master` absence) and the new `goals` table is
  // created EMPTY — while Books / ReadingEntries / ReaderSettings /
  // ReaderControls / Bookmarks / Highlights survive byte-intact.
  // ---------------------------------------------------------------------------
  group('migration v7 -> v8 (habits dropped + goals created / AC-G1)', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('read_log_mig_v8_test');
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    /// Builds a v7 database file (seeded WITH a habit row + a book + an entry +
    /// reader-settings + a controls row) and returns its [File]. The v7
    /// connection is fully closed so the v8 `AppDatabase` can re-open the file.
    File seedV7File() {
      final file = File(p.join(tempDir.path, 'v7.sqlite'));
      buildV7DatabaseFile(
        file.path,
        books: const [
          V7BookSeed(
            title: 'Dune',
            uuid: 'uuid-book-1',
            confirmedOffset: 3000,
            bookmarkOffset: 4200,
          ),
        ],
        entries: const [
          V7EntrySeed(
            bookId: 1,
            isoDate: '2026-06-14',
            endPage: 40,
            pagesRead: 40,
          ),
        ],
        habits: const [V7HabitSeed(name: 'Read 50 pages a day')],
        readerSettings: const [
          V7ReaderSettingsSeed(
            fontScale: 1.2,
            fontFamily: 'serif',
            themeMode: 'night',
            orientationLock: 'landscape',
            readingMargin: 'small',
            fontWeight: 'semibold',
            lineSpacing: 'loose',
          ),
          V7ReaderSettingsSeed(bookId: 1, fontFamily: 'sans'),
        ],
        controls: const [V7ControlsSeed(brightness: 0.7)],
      );
      return file;
    }

    /// Opens [file] as the current (v8) [AppDatabase] and force-opens to run
    /// `onUpgrade(7 -> 8)`, registering teardown.
    Future<AppDatabase> openV8(File file) async {
      final db = AppDatabase(NativeDatabase(file));
      addTearDown(db.close);
      await db.customSelect('SELECT 1').get();
      return db;
    }

    test('TC-G-MIG-001a v7 fixture upgrades to v8 (schemaVersion bumped)',
        () async {
      final db = await openV8(seedV7File());
      expect(db.schemaVersion, 8);
      expect(await foreignKeysEnabled(db), isTrue);
    });

    test('TC-G-MIG-001b habits table is DROPPED (absent from schema)',
        () async {
      final db = await openV8(seedV7File());
      // `sqlite_master` reports no `habits` table after the v7→v8 drop.
      expect(await _tableExists(db, 'habits'), isFalse);
      // A raw SELECT against the dropped table throws (table is gone).
      await expectLater(
        db.customSelect('SELECT * FROM habits').get(),
        throwsA(anything),
      );
    });

    test('TC-G-MIG-001c goals table is created and EMPTY; setDailyGoal works',
        () async {
      final db = await openV8(seedV7File());
      expect(await _tableExists(db, 'goals'), isTrue);
      expect(await _rowCount(db, 'goals'), 0); // migration creates, never seeds

      // A post-migration GoalDao write round-trips.
      await db.goalDao.setGoalForPeriod(
        period: GoalDao.dailyPeriod,
        targetPages: 50,
        now: DateTime(2026, 6, 15),
      );
      final goal = await db.goalDao.getGoalForPeriod(GoalDao.dailyPeriod);
      expect(goal, isNotNull);
      expect(goal!.targetPages, 50);
    });

    test('TC-G-MIG-001d Books / ReadingEntries byte-intact', () async {
      final db = await openV8(seedV7File());

      final book = await db.bookDao.getById(1);
      expect(book, isNotNull);
      expect(book!.title, 'Dune');
      expect(book.uuid, 'uuid-book-1');
      expect(book.confirmedOffset, 3000);
      expect(book.bookmarkOffset, 4200);
      expect(book.format, 'fb2'); // unchanged

      final entries = await db.readingEntryDao
          .watchEntriesInRange('2000-01-01', '2999-12-31')
          .first;
      expect(entries, hasLength(1));
      expect(entries.single.endPage, 40);
      expect(entries.single.pagesRead, 40); // never recomputed
    });

    test(
        'TC-G-MIG-001e ReaderSettings / Controls / Bookmarks / Highlights '
        'intact', () async {
      final db = await openV8(seedV7File());

      final global = await db.readerSettingsDao.globalRow();
      expect(global, isNotNull);
      expect(global!.themeMode, 'night');
      expect(global.readingMargin, 'small');
      expect(global.fontWeight, 'semibold');
      expect(global.lineSpacing, 'loose');

      final controls = await db.readerControlsDao.getRow();
      expect(controls, isNotNull);
      expect(controls!.brightness, closeTo(0.7, 1e-9));

      // bookmarks / highlights tables still present + queryable (left empty).
      expect(await _tableExists(db, 'bookmarks'), isTrue);
      expect(await _tableExists(db, 'highlights'), isTrue);
      expect(await db.bookmarksDao.watchBookmarksForBook(1).first, isEmpty);
      expect(await db.bookmarksDao.watchHighlightsForBook(1).first, isEmpty);
    });

    test('TC-G-MIG-001f the drop is FK-safe + idempotent (re-open is a no-op)',
        () async {
      final file = seedV7File();
      // First open: runs onUpgrade(7→8), drops habits, creates goals.
      final db1 = await openV8(file);
      expect(db1.schemaVersion, 8);
      await db1.close();

      // Re-opening the SAME (now v8) file is a no-op: no upgrade step runs,
      // `DROP TABLE IF EXISTS` would be idempotent anyway, and it opens cleanly.
      final db2 = await openV8(file);
      expect(db2.schemaVersion, 8);
      expect(await _tableExists(db2, 'habits'), isFalse);
      expect(await _tableExists(db2, 'goals'), isTrue);
    });

    test(
        'TC-G-MIG-001g fresh v8 onCreate: goals present + empty, habits absent',
        () async {
      final db = newTestDatabase();
      addTearDown(db.close);

      expect(db.schemaVersion, 8);
      expect(await _tableExists(db, 'goals'), isTrue);
      expect(await _rowCount(db, 'goals'), 0);
      expect(await _tableExists(db, 'habits'), isFalse);
      // The GoalDao reads back null on the empty table.
      expect(await db.goalDao.getGoalForPeriod(GoalDao.dailyPeriod), isNull);
    });
  });

  group('id-generator seam (AC-R17 / C2)', () {
    test('TC-R1-ID-001 real uuidV4 yields distinct well-formed v4 strings', () {
      final a = uuidV4();
      final b = uuidV4();
      expect(a, isNot(b));
      final v4 = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      );
      expect(v4.hasMatch(a), isTrue, reason: 'a=$a');
      expect(v4.hasMatch(b), isTrue, reason: 'b=$b');
    });

    test('TC-R1-ID-002 injected fake sequence is consumed by the backfill',
        () async {
      final tempDir =
          await Directory.systemTemp.createTemp('read_log_idseam_test');
      addTearDown(() async {
        if (tempDir.existsSync()) await tempDir.delete(recursive: true);
      });
      final file = File(p.join(tempDir.path, 'v2.sqlite'));
      buildV2DatabaseFile(
        file.path,
        books: const [V2BookSeed(title: 'Dune')],
        entries: const [
          V2EntrySeed(
            bookId: 1,
            isoDate: '2026-06-14',
            endPage: 40,
            pagesRead: 40,
          ),
        ],
      );

      final fake = FakeIdGenerator();
      final db = AppDatabase(NativeDatabase(file), newId: fake.next);
      addTearDown(db.close);
      await db.customSelect('SELECT 1').get();

      // Two rows backfilled (1 book + 1 entry) ⇒ exactly two ids consumed, in
      // the injected (deterministic) sequence — never random uuids.
      expect(fake.count, 2);
      expect((await db.bookDao.getById(1))!.uuid, 'uuid-0001');
      final entry = (await db.readingEntryDao
              .watchEntriesInRange('2000-01-01', '2999-12-31')
              .first)
          .single;
      expect(entry.uuid, 'uuid-0002');
    });

    test('TC-R1-ID-003 default ctor mints ids without any getIt access',
        () async {
      // The migration path uses the constructor seam, not the locator: a default
      // AppDatabase (no getIt configured in this test) backfills via the real
      // uuidV4 and opens cleanly — proving no locator dependency.
      final tempDir =
          await Directory.systemTemp.createTemp('read_log_noloc_test');
      addTearDown(() async {
        if (tempDir.existsSync()) await tempDir.delete(recursive: true);
      });
      final file = File(p.join(tempDir.path, 'v2.sqlite'));
      buildV2DatabaseFile(
        file.path,
        books: const [V2BookSeed(title: 'Dune')],
      );
      final db = AppDatabase(NativeDatabase(file)); // no newId ⇒ real uuidV4.
      addTearDown(db.close);
      await db.customSelect('SELECT 1').get();
      final book = await db.bookDao.getById(1);
      expect(book!.uuid, isNotNull);
      expect(book.uuid, isNotEmpty);
    });
  });
}
