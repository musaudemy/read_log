import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'daos/book_dao.dart';
import 'daos/habit_dao.dart';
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
  tables: [Books, ReadingEntries, Habits],
  daos: [BookDao, ReadingEntryDao, HabitDao],
)
class AppDatabase extends _$AppDatabase {
  /// Opens the database on the given [executor]. Used by the production factory
  /// ([open]) and directly by tests with `NativeDatabase.memory()`.
  AppDatabase(super.executor);

  /// Test constructor — semantic alias for in-memory / custom executors. Keeps
  /// test call sites self-documenting (`AppDatabase.forTesting(...)`).
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 2;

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
        },
        beforeOpen: (details) async {
          // Required for ON DELETE CASCADE (Books → ReadingEntries).
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  /// Opens the real on-device database, creating the app documents directory if
  /// needed.
  ///
  /// Any failure to resolve the path or open the SQLite file (corrupt DB,
  /// inaccessible storage, failed migration) is rethrown as a named
  /// [DatabaseOpenException] so the bootstrap can render a recovery screen
  /// instead of crashing (AC-18 / F4).
  static Future<AppDatabase> open() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File(p.join(dir.path, 'read_log.sqlite'));
      return await openFile(file);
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
  /// (TC-DAO-OPEN-001/002).
  static Future<AppDatabase> openFile(File file) async {
    final db = AppDatabase(NativeDatabase(file));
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
