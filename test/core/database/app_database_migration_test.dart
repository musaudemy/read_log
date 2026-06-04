// Migration v1 → v2 specs (test-specs §6 / TC-HMIG-*). The repo has no
// prior-version schema fixture, so we hand-roll a v1 database from the frozen
// v1 DDL (`test/helpers/v1_schema.dart`), seed it, then construct the real
// `AppDatabase` (schemaVersion 2) on the SAME backing file and assert
// `onUpgrade(from: 1, to: 2)` preserved all existing data and added the new
// surface (ACH-11 / ACH-18). A temp file is used so the v1 seed connection and
// the v2 upgrade connection observe the same persisted database.
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:read_log/core/database/app_database.dart';

import '../../helpers/db_harness.dart';
import '../../helpers/v1_schema.dart';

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

      // Construct the real (v2) database on the seeded v1 file and force-open,
      // which runs beforeOpen (FK pragma) + onUpgrade(1 -> 2).
      final db = AppDatabase(NativeDatabase(file));
      addTearDown(db.close);
      await db.customSelect('SELECT 1').get();

      // (g) schemaVersion is 2.
      expect(db.schemaVersion, 2);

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

    test('TC-HMIG-003 fresh v2 onCreate builds full schema (no upgrade)',
        () async {
      // A brand-new empty DB takes the onCreate path (createAll), not onUpgrade.
      final db = newTestDatabase();
      addTearDown(db.close);

      expect(db.schemaVersion, 2);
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
}
