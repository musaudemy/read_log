// In-memory Drift harness for DAO/repository tests (test-specs §1.1/§4).
//
// Builds a fresh `AppDatabase(NativeDatabase.memory())` per test — a REAL
// database, no mocks — so SQL, the UNIQUE constraint, FK cascade and
// transactions are all exercised. `tearDown` must close it.
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/book_dao.dart';
import 'package:read_log/core/database/daos/habit_dao.dart';

/// Builds a fresh in-memory [AppDatabase]. Caller closes it in `tearDown`.
///
/// Some tests intentionally open two in-memory databases (e.g. an empty-DB
/// comparison); each uses its own executor, so the "multiple databases"
/// warning is a false positive here and is silenced.
AppDatabase newTestDatabase() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return AppDatabase.forTesting(NativeDatabase.memory());
}

/// Asserts `PRAGMA foreign_keys` is actually ON (cascade depends on it).
Future<bool> foreignKeysEnabled(AppDatabase db) async {
  final row = await db.customSelect('PRAGMA foreign_keys').getSingle();
  return row.data.values.first == 1;
}

/// Inserts a book with sensible defaults and returns its id. Mirrors the
/// canonical fixtures (test-specs §1.6) without pulling in the full fixture
/// file (kept self-contained for the data-layer suite).
Future<int> seedBook(
  BookDao dao, {
  String title = 'Dune',
  String author = 'Frank Herbert',
  int totalPages = 412,
  int startPage = 0,
  int? currentPage,
  DateTime? createdAt,
}) =>
    dao.insertBook(
      BooksCompanion.insert(
        title: title,
        author: Value(author),
        totalPages: totalPages,
        startPage: Value(startPage),
        currentPage: Value(currentPage ?? startPage),
        createdAt: createdAt ?? DateTime(2026, 6, 1),
      ),
    );

/// Inserts a habit with sensible defaults and returns its id. Mirrors the
/// canonical habit fixtures (test-specs §1.6) for the data-layer suite.
Future<int> seedHabit(
  HabitDao dao, {
  String name = 'Read 50 pages a day',
  String type = 'count',
  int? targetPages = 50,
  int sortOrder = 0,
  DateTime? createdAt,
  DateTime? archivedAt,
}) =>
    dao.insertHabit(
      HabitsCompanion.insert(
        name: name,
        type: type,
        targetPages: Value(targetPages),
        sortOrder: Value(sortOrder),
        createdAt: createdAt ?? DateTime(2026, 6, 1),
        archivedAt: Value(archivedAt),
      ),
    );
