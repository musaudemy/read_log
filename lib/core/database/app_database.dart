import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../utils/id_generator.dart';
import 'daos/book_dao.dart';
import 'daos/habit_dao.dart';
import 'daos/reader_settings_dao.dart';
import 'daos/reading_entry_dao.dart';
import 'database_open_exception.dart';
import 'tables.dart';

part 'app_database.g.dart';

/// The ReadLog Drift database — the single SQLite store for the offline app.
///
/// Owns the [Books], [ReadingEntries] and [Habits] tables and exposes their
/// DAOs. `PRAGMA foreign_keys = ON` is enabled in
/// [MigrationStrategy.beforeOpen] so deleting a book cascades its entries
/// (AC-03). Opening is wrapped so any failure surfaces as a named
/// [DatabaseOpenException] (AC-18 / F4).
@DriftDatabase(
  tables: [Books, ReadingEntries, Habits, ReaderSettings],
  daos: [BookDao, ReadingEntryDao, HabitDao, ReaderSettingsDao],
)
class AppDatabase extends _$AppDatabase {
  /// Opens the database on the given [executor]. Used by the production factory
  /// ([open]) and directly by tests with `NativeDatabase.memory()`.
  ///
  /// [newId] is the **id-generator seam** (ADR-7 / C2): the v2→v3 migration
  /// backfills `Books.uuid` / `ReadingEntries.uuid` for pre-existing rows by
  /// calling it. It is threaded through the **constructor** (not `getIt`) because
  /// the migration runs *before* DI is configured. Production omits it ⇒ a real
  /// random [uuidV4]; tests inject a deterministic sequence so backfilled ids are
  /// assertable.
  AppDatabase(super.executor, {IdGenerator? newId}) : _newId = newId ?? uuidV4;

  /// Test constructor — semantic alias for in-memory / custom executors. Keeps
  /// test call sites self-documenting (`AppDatabase.forTesting(...)`). Accepts
  /// the same [newId] seam so migration/backfill tests stay deterministic.
  AppDatabase.forTesting(super.executor, {IdGenerator? newId})
      : _newId = newId ?? uuidV4;

  /// The injected id generator used by the migration backfill (and available to
  /// any write path that needs a fresh UUID).
  final IdGenerator _newId;

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
        },
        // Stepwise, additive, non-destructive upgrades (guarded by `from`).
        onUpgrade: (m, from, to) async {
          // v1 → v2 (Habits + per-book reminders + category hook). All
          // additive: a new table + ADD COLUMNs. Existing Books/ReadingEntries
          // rows are preserved (ACH-11/18). `Habits.categoryId` ships inside
          // the new table's createTable; only `Books.categoryId` is an
          // addColumn. `reminderEnabled` carries a column default so the ADD
          // COLUMN backfills existing rows (Eng A-4.2).
          if (from < 2) {
            await m.createTable(habits);
            await m.addColumn(books, books.categoryId);
            await m.addColumn(books, books.reminderEnabled);
            await m.addColumn(books, books.reminderTime);
          }
          // v2 → v3 (FB2 reader + library). Purely ADDITIVE and non-destructive
          // (AC-R17): existing Books/ReadingEntries/Habits rows are preserved.
          //
          // UUID backfill follows the 3-step path (C2 / TC-R1-MIG-010): a
          // populated table cannot take a `NOT NULL UNIQUE` column directly, so
          // we (1) ADD COLUMN uuid nullable, (2) backfill each pre-existing row
          // via the injected `_newId` seam, (3) CREATE UNIQUE INDEX. The seam is
          // the constructor-injected generator — the migration never reaches into
          // `getIt` (it runs before DI exists).
          if (from < 3) {
            // (a) Additive Books columns. `format`/`totalChars`/`bookmarkOffset`/
            //     `confirmedOffset` carry column defaults so the ADD COLUMN
            //     backfills non-empty tables (Eng A-4.2); the rest are nullable.
            await m.addColumn(books, books.uuid);
            await m.addColumn(books, books.format);
            await m.addColumn(books, books.filePath);
            await m.addColumn(books, books.fileHash);
            await m.addColumn(books, books.totalChars);
            await m.addColumn(books, books.seriesName);
            await m.addColumn(books, books.seriesIndex);
            await m.addColumn(books, books.bookmarkOffset);
            await m.addColumn(books, books.confirmedOffset);

            // (b) Additive ReadingEntries column.
            await m.addColumn(readingEntries, readingEntries.uuid);

            // (c) New typed settings table (global defaults + per-book overrides).
            await m.createTable(readerSettings);

            // (d) Backfill UUIDs for every pre-existing row via the id seam, then
            //     index. Done one row at a time so each gets a distinct id.
            await _backfillUuids(books, books.id, books.uuid);
            await _backfillUuids(
              readingEntries,
              readingEntries.id,
              readingEntries.uuid,
            );

            // (e) Enforce uniqueness now that every row has a value (step 3).
            await customStatement(
              'CREATE UNIQUE INDEX IF NOT EXISTS idx_books_uuid '
              'ON books (uuid)',
            );
            await customStatement(
              'CREATE UNIQUE INDEX IF NOT EXISTS idx_reading_entries_uuid '
              'ON reading_entries (uuid)',
            );
            // One settings row per book; the single global row is `bookId IS
            // NULL` (SQLite treats NULLs as distinct, so this still allows it).
            await customStatement(
              'CREATE UNIQUE INDEX IF NOT EXISTS idx_reader_settings_book '
              'ON reader_settings (book_id)',
            );

            // (f) Mark every pre-existing (manual) book as `legacy` — no FB2 file
            //     backing it, read-only, but fully preserved + trackable
            //     (AC-MIGRATE-COMPAT). New rows default to `'fb2'`.
            await customStatement(
              "UPDATE books SET format = 'legacy' WHERE format = 'fb2'",
            );
          }
        },
        beforeOpen: (details) async {
          // Required for ON DELETE CASCADE (Books → ReadingEntries).
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  /// Backfills a fresh UUID (via the injected [_newId] seam) into [uuidColumn]
  /// for **every** existing row of [table], keyed by [idColumn]. Used by the
  /// v2→v3 migration's step 2 — after the nullable `uuid` column is added and
  /// before the UNIQUE index is created (C2). Each row gets a distinct id, so a
  /// later duplicate INSERT trips the UNIQUE index (TC-R1-MIG-003).
  ///
  /// Uses raw SQL (`tableName`/`columnName` from the generated schema) so it does
  /// not depend on the generated row mapping being current mid-migration.
  Future<void> _backfillUuids(
    TableInfo<Table, dynamic> table,
    GeneratedColumn<int> idColumn,
    GeneratedColumn<String> uuidColumn,
  ) async {
    final tableName = table.actualTableName;
    final idName = idColumn.$name;
    final uuidName = uuidColumn.$name;
    final rows =
        await customSelect('SELECT "$idName" AS id FROM "$tableName"').get();
    for (final row in rows) {
      final id = row.read<int>('id');
      await customUpdate(
        'UPDATE "$tableName" SET "$uuidName" = ? WHERE "$idName" = ?',
        variables: [Variable<String>(_newId()), Variable<int>(id)],
        updates: {table},
      );
    }
  }

  /// Opens the real on-device database, creating the app documents directory if
  /// needed.
  ///
  /// Any failure to resolve the path or open the SQLite file (corrupt DB,
  /// inaccessible storage, failed migration) is rethrown as a named
  /// [DatabaseOpenException] so the bootstrap can render a recovery screen
  /// instead of crashing (AC-18 / F4).
  ///
  /// [newId] threads the id-generator seam into the constructor so a v2→v3
  /// migration on first open backfills UUIDs deterministically when a test
  /// supplies one (production omits it ⇒ real [uuidV4]).
  static Future<AppDatabase> open({IdGenerator? newId}) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File(p.join(dir.path, 'read_log.sqlite'));
      return await openFile(file, newId: newId);
    } on DatabaseOpenException {
      rethrow;
    } catch (error) {
      throw DatabaseOpenException(
        'Could not open your reading data. The database may be corrupt.',
        cause: error,
      );
    }
  }

  /// Opens the database backed by [file], forcing the connection to open now so
  /// a failure (corrupt file, failed migration) surfaces here as a
  /// [DatabaseOpenException] rather than on first query (AC-18 / F4).
  ///
  /// Separated from [open] so it is unit-testable without `path_provider`
  /// (TC-DAO-OPEN-001/002). [newId] is forwarded to the constructor as the
  /// migration's id-generator seam.
  static Future<AppDatabase> openFile(File file, {IdGenerator? newId}) async {
    final db = AppDatabase(NativeDatabase(file), newId: newId);
    try {
      // Force the connection to actually open (and run beforeOpen / migration).
      await db.customSelect('SELECT 1').get();
      return db;
    } catch (error) {
      await db.close();
      throw DatabaseOpenException(
        'Could not open your reading data. The database may be corrupt.',
        cause: error,
      );
    }
  }
}
