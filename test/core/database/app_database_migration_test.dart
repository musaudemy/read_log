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

      // Construct the real (current = v3) database on the seeded v1 file and
      // force-open, which runs beforeOpen (FK pragma) + onUpgrade(1 -> 3). The
      // v1 → v2 surface this test asserts is applied by the from<2 block on the
      // way to v3; the v2 → v3 additions are covered by the dedicated group
      // below. (The schema is now v3 — there is no longer a v2-only build.)
      final db = AppDatabase(NativeDatabase(file));
      addTearDown(db.close);
      await db.customSelect('SELECT 1').get();

      // (g) schemaVersion is the current 3 (v1 fully upgraded through v2 to v3).
      expect(db.schemaVersion, 3);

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

      // (d) the Habits table is queryable and empty; (e) Habits.categoryId
      //     exists and is null on a round-tripped row.
      final habits = await db.habitDao.watchAllHabits().first;
      expect(habits, isEmpty);
      final habitId = await db.habitDao.insertHabit(
        HabitsCompanion.insert(
          name: 'Read every day',
          type: 'yesno',
          createdAt: DateTime.utc(2026, 6, 15),
        ),
      );
      final habit = await db.habitDao.getById(habitId);
      expect(habit, isNotNull);
      expect(habit!.categoryId, isNull);
      expect(habit.targetPages, isNull);
      expect(habit.archivedAt, isNull);
      expect(habit.sortOrder, 0);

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

      expect(db.schemaVersion, 3);
      expect(await foreignKeysEnabled(db), isTrue);
      // All tables exist and are empty.
      expect(await db.bookDao.watchActiveBooks().first, isEmpty);
      expect(
        await db.readingEntryDao
            .watchEntriesInRange('2000-01-01', '2999-12-31')
            .first,
        isEmpty,
      );
      expect(await db.habitDao.watchAllHabits().first, isEmpty);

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

    /// Opens [file] as the current (v3) [AppDatabase] with the deterministic
    /// [fake] id generator wired into the constructor (so the UUID backfill is
    /// assertable), force-opens to run `onUpgrade(2 -> 3)`, and registers
    /// teardown.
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

      expect(db.schemaVersion, 3);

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
        'TC-R1-MIG-007 additive / non-destructive: rows + habit intact, '
        'pagesRead unchanged', () async {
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

      final habits = await db.habitDao.getAllHabits();
      expect(habits, hasLength(1));
      expect(habits.single.name, 'Habit 0');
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

      expect(db.schemaVersion, 3);
      expect(await foreignKeysEnabled(db), isTrue);
      expect(await db.bookDao.watchActiveBooks().first, isEmpty);
      expect(await db.habitDao.watchAllHabits().first, isEmpty);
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
