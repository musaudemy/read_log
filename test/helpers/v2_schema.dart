// Frozen ReadLog **schemaVersion 2** SQLite DDL — the v2→v3 migration fixture
// baseline (test-specs §1.2 / sp-r1 / C2). Mirrors `v1_schema.dart`.
//
// Drift 2.29 builds DDL from column metadata at runtime (it does not embed
// CREATE TABLE strings), so we hand-freeze the EXACT statements Drift emitted at
// v2 here — captured from `sqlite_master` on a v2 database (the v3 statements
// minus the nine v3-only Books columns, the `reading_entries.uuid` column and
// the `reader_settings` table). These must NOT be regenerated, so a later schema
// edit can never silently change the "v2" baseline the migration test upgrades
// from.
//
// v2 = v1 + (Books.category_id, Books.reminder_enabled, Books.reminder_time) +
// the Habits table. ReadingEntries + its date index are unchanged from v1.
//
// Datetime columns are INTEGER (Drift's default = Unix epoch **seconds**); the
// seed helpers encode `DateTime`s accordingly so the v3 DAO reads them back.
//
// Seeded with the raw `sqlite3` API (the same native library Drift's
// `NativeDatabase` uses) rather than by driving a Drift executor: that keeps us
// out of Drift's open/migration machinery entirely and lets us stamp
// `PRAGMA user_version = 2` directly, so a fresh `AppDatabase` (schemaVersion 3)
// re-opening the same file correctly runs `onUpgrade(from: 2, to: 3)`.
import 'package:sqlite3/sqlite3.dart';

/// `books` exactly as schemaVersion 2 created it (v1 columns + the three v2
/// columns; NO v3 `uuid`/`format`/`file_*`/`total_chars`/`series_*`/`*_offset`).
const String v2CreateBooks =
    'CREATE TABLE "books" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
    '"title" TEXT NOT NULL, "author" TEXT NOT NULL DEFAULT \'\', '
    '"total_pages" INTEGER NOT NULL, "start_page" INTEGER NOT NULL DEFAULT 0, '
    '"current_page" INTEGER NOT NULL DEFAULT 0, "created_at" INTEGER NOT NULL, '
    '"finished_at" INTEGER NULL, "category_id" INTEGER NULL, '
    '"reminder_enabled" INTEGER NOT NULL DEFAULT 0 '
    'CHECK ("reminder_enabled" IN (0, 1)), "reminder_time" TEXT NULL)';

/// `habits` exactly as schemaVersion 2 created it (unchanged at v3).
const String v2CreateHabits =
    'CREATE TABLE "habits" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
    '"name" TEXT NOT NULL, "type" TEXT NOT NULL, "target_pages" INTEGER NULL, '
    '"created_at" INTEGER NOT NULL, "archived_at" INTEGER NULL, '
    '"sort_order" INTEGER NOT NULL DEFAULT 0, "category_id" INTEGER NULL)';

/// `reading_entries` exactly as schemaVersion 2 created it (NO v3 `uuid`).
const String v2CreateReadingEntries =
    'CREATE TABLE "reading_entries" ("id" INTEGER NOT NULL PRIMARY KEY '
    'AUTOINCREMENT, "book_id" INTEGER NOT NULL REFERENCES books (id) ON DELETE '
    'CASCADE, "date" TEXT NOT NULL, "end_page" INTEGER NOT NULL, '
    '"pages_read" INTEGER NOT NULL, "updated_at" INTEGER NOT NULL, '
    'UNIQUE ("book_id", "date"))';

/// The `date` index exactly as schemaVersion 2 created it (unchanged from v1).
const String v2CreateReadingEntriesDateIndex =
    'CREATE INDEX idx_reading_entries_date ON reading_entries (date)';

/// All v2 schema statements, in dependency order (books → habits → entries →
/// index).
const List<String> v2SchemaStatements = [
  v2CreateBooks,
  v2CreateHabits,
  v2CreateReadingEntries,
  v2CreateReadingEntriesDateIndex,
];

/// Encodes a [DateTime] the way Drift's default datetime mapping does (integer
/// **seconds** since the Unix epoch), for raw-SQL fixture inserts.
int driftEpochSeconds(DateTime dt) => dt.toUtc().millisecondsSinceEpoch ~/ 1000;

/// A book to seed into the v2 fixture (raw values; includes the v2 reminder /
/// category columns so the migration is exercised against a realistic row).
class V2BookSeed {
  const V2BookSeed({
    this.title = 'Dune',
    this.author = 'Frank Herbert',
    this.totalPages = 412,
    this.startPage = 0,
    this.currentPage = 0,
    this.createdAt,
    this.finishedAt,
    this.categoryId,
    this.reminderEnabled = false,
    this.reminderTime,
  });

  final String title;
  final String author;
  final int totalPages;
  final int startPage;
  final int currentPage;
  final DateTime? createdAt;
  final DateTime? finishedAt;
  final int? categoryId;
  final bool reminderEnabled;
  final String? reminderTime;
}

/// A reading entry to seed into the v2 fixture (raw values).
class V2EntrySeed {
  const V2EntrySeed({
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

/// A habit to seed into the v2 fixture (raw values).
class V2HabitSeed {
  const V2HabitSeed({
    this.name = 'Read every day',
    this.type = 'yesno',
    this.targetPages,
    this.sortOrder = 0,
    this.createdAt,
    this.archivedAt,
    this.categoryId,
  });

  final String name;
  final String type;
  final int? targetPages;
  final int sortOrder;
  final DateTime? createdAt;
  final DateTime? archivedAt;
  final int? categoryId;
}

/// Builds a schemaVersion-2 SQLite database at [path] (the frozen v2 schema +
/// the given seed rows, stamped `PRAGMA user_version = 2`), using the raw
/// `sqlite3` API so a fresh `AppDatabase` (v3) re-opening the same file runs
/// `onUpgrade(from: 2, to: 3)`. The connection is fully closed before returning.
void buildV2DatabaseFile(
  String path, {
  List<V2BookSeed> books = const [],
  List<V2EntrySeed> entries = const [],
  List<V2HabitSeed> habits = const [],
}) {
  final db = sqlite3.open(path);
  try {
    for (final stmt in v2SchemaStatements) {
      db.execute(stmt);
    }
    for (final b in books) {
      db.execute(
        'INSERT INTO "books" ("title", "author", "total_pages", "start_page", '
        '"current_page", "created_at", "finished_at", "category_id", '
        '"reminder_enabled", "reminder_time") '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [
          b.title,
          b.author,
          b.totalPages,
          b.startPage,
          b.currentPage,
          driftEpochSeconds(b.createdAt ?? DateTime.utc(2026, 6, 1)),
          b.finishedAt == null ? null : driftEpochSeconds(b.finishedAt!),
          b.categoryId,
          b.reminderEnabled ? 1 : 0,
          b.reminderTime,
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
    for (final h in habits) {
      db.execute(
        'INSERT INTO "habits" ("name", "type", "target_pages", "created_at", '
        '"archived_at", "sort_order", "category_id") '
        'VALUES (?, ?, ?, ?, ?, ?, ?)',
        [
          h.name,
          h.type,
          h.targetPages,
          driftEpochSeconds(h.createdAt ?? DateTime.utc(2026, 6, 15)),
          h.archivedAt == null ? null : driftEpochSeconds(h.archivedAt!),
          h.sortOrder,
          h.categoryId,
        ],
      );
    }
    // Stamp the prior version so the v3 AppDatabase takes the upgrade path.
    db.execute('PRAGMA user_version = 2');
  } finally {
    db.dispose();
  }
}
