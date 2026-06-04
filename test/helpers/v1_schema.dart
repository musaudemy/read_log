// Frozen ReadLog **schemaVersion 1** SQLite DDL — the migration fixture baseline
// (test-specs §6 / TC-HMIG-001 / ACH-18).
//
// The repo has no prior-version schema fixture and Drift 2.29 builds DDL from
// column metadata at runtime (it does not embed CREATE TABLE strings). So we
// hand-freeze the EXACT statements Drift emitted at v1 here — the v2 statements
// (verified via `sqlite_master`) minus the three v2-only Books columns. These
// must NOT be regenerated, so a later schema edit can never silently change the
// "v1" baseline the migration test upgrades from.
//
// Datetime columns are INTEGER (Drift's default = Unix epoch **seconds**); the
// seed helpers encode `DateTime`s accordingly so the v2 DAO reads them back.
//
// The fixture is seeded with the raw `sqlite3` API (the same native library
// Drift's `NativeDatabase` uses) rather than by driving a Drift executor: that
// keeps us out of Drift's open/migration machinery entirely and lets us stamp
// `PRAGMA user_version = 1` directly, so a fresh `AppDatabase` (schemaVersion 2)
// re-opening the same file correctly runs `onUpgrade(from: 1, to: 2)`.
import 'package:sqlite3/sqlite3.dart';

/// `books` exactly as schemaVersion 1 created it (no `category_id` /
/// `reminder_enabled` / `reminder_time`).
const String v1CreateBooks =
    'CREATE TABLE "books" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
    '"title" TEXT NOT NULL, "author" TEXT NOT NULL DEFAULT \'\', '
    '"total_pages" INTEGER NOT NULL, "start_page" INTEGER NOT NULL DEFAULT 0, '
    '"current_page" INTEGER NOT NULL DEFAULT 0, "created_at" INTEGER NOT NULL, '
    '"finished_at" INTEGER NULL)';

/// `reading_entries` exactly as schemaVersion 1 created it (unchanged at v2).
const String v1CreateReadingEntries =
    'CREATE TABLE "reading_entries" ("id" INTEGER NOT NULL PRIMARY KEY '
    'AUTOINCREMENT, "book_id" INTEGER NOT NULL REFERENCES books (id) ON DELETE '
    'CASCADE, "date" TEXT NOT NULL, "end_page" INTEGER NOT NULL, '
    '"pages_read" INTEGER NOT NULL, "updated_at" INTEGER NOT NULL, '
    'UNIQUE ("book_id", "date"))';

/// The `date` index exactly as schemaVersion 1 created it (unchanged at v2).
const String v1CreateReadingEntriesDateIndex =
    'CREATE INDEX idx_reading_entries_date ON reading_entries (date)';

/// All v1 schema statements, in dependency order (books → entries → index).
const List<String> v1SchemaStatements = [
  v1CreateBooks,
  v1CreateReadingEntries,
  v1CreateReadingEntriesDateIndex,
];

/// Encodes a [DateTime] the way Drift's default datetime mapping does (integer
/// **seconds** since the Unix epoch), for raw-SQL fixture inserts.
int driftEpochSeconds(DateTime dt) => dt.toUtc().millisecondsSinceEpoch ~/ 1000;

/// A book to seed into the v1 fixture (raw values; `createdAt` defaults sane).
class V1BookSeed {
  const V1BookSeed({
    this.title = 'Dune',
    this.author = 'Frank Herbert',
    this.totalPages = 412,
    this.startPage = 0,
    this.currentPage = 0,
    this.createdAt,
  });

  final String title;
  final String author;
  final int totalPages;
  final int startPage;
  final int currentPage;
  final DateTime? createdAt;
}

/// A reading entry to seed into the v1 fixture (raw values).
class V1EntrySeed {
  const V1EntrySeed({
    required this.bookId,
    required this.isoDate,
    required this.endPage,
    required this.pagesRead,
    this.updatedAt,
  });

  final int bookId;
  final String isoDate;
  final int endPage;
  final int pagesRead;
  final DateTime? updatedAt;
}

/// Builds a schemaVersion-1 SQLite database at [path] (the frozen v1 schema +
/// the given seed rows, stamped `PRAGMA user_version = 1`), using the raw
/// `sqlite3` API so a fresh `AppDatabase` (v2) re-opening the same file runs
/// `onUpgrade(from: 1, to: 2)`. The connection is fully closed before
/// returning.
void buildV1DatabaseFile(
  String path, {
  List<V1BookSeed> books = const [],
  List<V1EntrySeed> entries = const [],
}) {
  final db = sqlite3.open(path);
  try {
    for (final stmt in v1SchemaStatements) {
      db.execute(stmt);
    }
    for (final b in books) {
      db.execute(
        'INSERT INTO "books" ("title", "author", "total_pages", "start_page", '
        '"current_page", "created_at") VALUES (?, ?, ?, ?, ?, ?)',
        [
          b.title,
          b.author,
          b.totalPages,
          b.startPage,
          b.currentPage,
          driftEpochSeconds(b.createdAt ?? DateTime.utc(2026, 6, 1)),
        ],
      );
    }
    for (final e in entries) {
      db.execute(
        'INSERT INTO "reading_entries" ("book_id", "date", "end_page", '
        '"pages_read", "updated_at") VALUES (?, ?, ?, ?, ?)',
        [
          e.bookId,
          e.isoDate,
          e.endPage,
          e.pagesRead,
          driftEpochSeconds(e.updatedAt ?? DateTime.utc(2026, 6, 14)),
        ],
      );
    }
    // Stamp the prior version so the v2 AppDatabase takes the upgrade path.
    db.execute('PRAGMA user_version = 1');
  } finally {
    db.dispose();
  }
}
