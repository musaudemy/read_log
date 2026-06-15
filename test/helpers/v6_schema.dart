// Frozen ReadLog **schemaVersion 6** SQLite DDL — the v6→v7 migration fixture
// baseline (reader-display-2: body font weight + line spacing). Mirrors
// `v5_schema.dart`.
//
// Drift 2.29 builds DDL from column metadata at runtime (it does not embed
// CREATE TABLE strings), so we hand-freeze the EXACT statements Drift emitted at
// v6 here — captured from `sqlite_master` on the current schema (the v7
// statements minus the two v7-only `reader_settings` columns `font_weight` /
// `line_spacing`). These must NOT be regenerated, so a later schema edit can
// never silently change the "v6" baseline the migration test upgrades from.
//
// v6 = v5 + the two `bookmarks`/`highlights` content TABLEs (Epic C). The
// `reader_settings` table is the v4 shape (incl. `reading_margin`) WITHOUT the
// v7 `font_weight`/`line_spacing` columns — the v6→v7 migration adds those.
//
// Datetime columns are INTEGER (Drift's default = Unix epoch **seconds**); the
// seed helpers encode `DateTime`s accordingly so the v7 DAO reads them back.
//
// Seeded with the raw `sqlite3` API (the same native library Drift's
// `NativeDatabase` uses) rather than by driving a Drift executor: that keeps us
// out of Drift's open/migration machinery entirely and lets us stamp
// `PRAGMA user_version = 6` directly, so a fresh `AppDatabase` (schemaVersion 7)
// re-opening the same file correctly runs `onUpgrade(from: 6, to: 7)`.
import 'package:sqlite3/sqlite3.dart';

/// `books` exactly as schemaVersion 6 created it (identical to v3/v4/v5).
const String v6CreateBooks =
    'CREATE TABLE "books" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
    '"title" TEXT NOT NULL, "author" TEXT NOT NULL DEFAULT \'\', '
    '"total_pages" INTEGER NOT NULL, "start_page" INTEGER NOT NULL DEFAULT 0, '
    '"current_page" INTEGER NOT NULL DEFAULT 0, "created_at" INTEGER NOT NULL, '
    '"finished_at" INTEGER NULL, "category_id" INTEGER NULL, '
    '"reminder_enabled" INTEGER NOT NULL DEFAULT 0 '
    'CHECK ("reminder_enabled" IN (0, 1)), "reminder_time" TEXT NULL, '
    '"uuid" TEXT NULL, "format" TEXT NOT NULL DEFAULT \'fb2\', '
    '"file_path" TEXT NULL, "file_hash" TEXT NULL, '
    '"total_chars" INTEGER NOT NULL DEFAULT 0, "series_name" TEXT NULL, '
    '"series_index" TEXT NULL, "bookmark_offset" INTEGER NOT NULL DEFAULT 0, '
    '"confirmed_offset" INTEGER NOT NULL DEFAULT 0)';

/// `habits` exactly as schemaVersion 6 created it (unchanged since v2).
const String v6CreateHabits =
    'CREATE TABLE "habits" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
    '"name" TEXT NOT NULL, "type" TEXT NOT NULL, "target_pages" INTEGER NULL, '
    '"created_at" INTEGER NOT NULL, "archived_at" INTEGER NULL, '
    '"sort_order" INTEGER NOT NULL DEFAULT 0, "category_id" INTEGER NULL)';

/// `reading_entries` exactly as schemaVersion 6 created it (unchanged since v3).
const String v6CreateReadingEntries =
    'CREATE TABLE "reading_entries" ("id" INTEGER NOT NULL PRIMARY KEY '
    'AUTOINCREMENT, "book_id" INTEGER NOT NULL REFERENCES books (id) ON DELETE '
    'CASCADE, "date" TEXT NOT NULL, "end_page" INTEGER NOT NULL, '
    '"pages_read" INTEGER NOT NULL, "updated_at" INTEGER NOT NULL, '
    '"uuid" TEXT NULL, UNIQUE ("book_id", "date"))';

/// `reader_settings` exactly as schemaVersion 6 created it (v4 shape — incl.
/// `reading_margin` but NOT the v7 `font_weight`/`line_spacing` columns). The
/// v6→v7 migration adds those two nullable columns.
const String v6CreateReaderSettings =
    'CREATE TABLE "reader_settings" ("id" INTEGER NOT NULL PRIMARY KEY '
    'AUTOINCREMENT, "book_id" INTEGER NULL REFERENCES books (id) ON DELETE '
    'CASCADE, "font_scale" REAL NULL, "font_family" TEXT NULL, '
    '"theme_mode" TEXT NULL, "orientation_lock" TEXT NULL, '
    '"reading_margin" TEXT NOT NULL DEFAULT \'none\', '
    'UNIQUE ("book_id"))';

/// `reader_controls` exactly as schemaVersion 6 created it (the v4→v5 addition —
/// Epic A). v6→v7 leaves this table untouched.
const String v6CreateReaderControls =
    'CREATE TABLE "reader_controls" ("id" INTEGER NOT NULL PRIMARY KEY '
    'AUTOINCREMENT, "volume_keys_enabled" INTEGER NOT NULL DEFAULT 1 '
    'CHECK ("volume_keys_enabled" IN (0, 1)), '
    '"volume_up_action" TEXT NOT NULL DEFAULT \'scrollUp\', '
    '"volume_down_action" TEXT NOT NULL DEFAULT \'scrollDown\', '
    '"tap_grid_columns" INTEGER NOT NULL DEFAULT 10, '
    '"tap_grid_rows" INTEGER NOT NULL DEFAULT 9, '
    '"tap_single_map" TEXT NOT NULL DEFAULT \'\', '
    '"tap_double_map" TEXT NOT NULL DEFAULT \'\', '
    '"brightness" REAL NOT NULL DEFAULT 1.0)';

/// `bookmarks` exactly as schemaVersion 6 created it (the v5→v6 addition —
/// Epic C). v6→v7 leaves this table untouched.
const String v6CreateBookmarks =
    'CREATE TABLE "bookmarks" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
    '"book_id" INTEGER NOT NULL REFERENCES books (id) ON DELETE CASCADE, '
    '"char_offset" INTEGER NOT NULL, "title" TEXT NOT NULL, '
    '"created_at" INTEGER NOT NULL)';

/// `highlights` exactly as schemaVersion 6 created it (the v5→v6 addition —
/// Epic C). v6→v7 leaves this table untouched.
const String v6CreateHighlights =
    'CREATE TABLE "highlights" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
    '"book_id" INTEGER NOT NULL REFERENCES books (id) ON DELETE CASCADE, '
    '"start_offset" INTEGER NOT NULL, "end_offset" INTEGER NOT NULL, '
    '"color_id" INTEGER NOT NULL, "snippet" TEXT NOT NULL, '
    '"created_at" INTEGER NOT NULL)';

/// The `date` index exactly as schemaVersion 6 created it (unchanged from v1).
const String v6CreateReadingEntriesDateIndex =
    'CREATE INDEX idx_reading_entries_date ON reading_entries (date)';

/// The standalone UNIQUE uuid / reader-settings indices the v2→v3 migration
/// creates (so a migrated-to-v6 DB matches the fixture). Inert for v6→v7.
const String v6CreateBooksUuidIndex =
    'CREATE UNIQUE INDEX IF NOT EXISTS idx_books_uuid ON books (uuid)';
const String v6CreateReadingEntriesUuidIndex =
    'CREATE UNIQUE INDEX IF NOT EXISTS idx_reading_entries_uuid '
    'ON reading_entries (uuid)';
const String v6CreateReaderSettingsBookIndex =
    'CREATE UNIQUE INDEX IF NOT EXISTS idx_reader_settings_book '
    'ON reader_settings (book_id)';

/// All v6 schema statements, in dependency order (tables → indices). NOTE: the
/// `reader_settings` table has NO `font_weight`/`line_spacing` columns at v6 —
/// the v6→v7 migration adds them.
const List<String> v6SchemaStatements = [
  v6CreateBooks,
  v6CreateHabits,
  v6CreateReadingEntries,
  v6CreateReaderSettings,
  v6CreateReaderControls,
  v6CreateBookmarks,
  v6CreateHighlights,
  v6CreateReadingEntriesDateIndex,
  v6CreateBooksUuidIndex,
  v6CreateReadingEntriesUuidIndex,
  v6CreateReaderSettingsBookIndex,
];

/// Encodes a [DateTime] the way Drift's default datetime mapping does (integer
/// **seconds** since the Unix epoch), for raw-SQL fixture inserts.
int driftEpochSeconds(DateTime dt) => dt.toUtc().millisecondsSinceEpoch ~/ 1000;

/// A book to seed into the v6 fixture (raw values).
class V6BookSeed {
  const V6BookSeed({
    this.title = 'Dune',
    this.author = 'Frank Herbert',
    this.totalPages = 412,
    this.startPage = 0,
    this.currentPage = 0,
    this.createdAt,
    this.finishedAt,
    this.uuid = 'uuid-book-1',
    this.format = 'fb2',
    this.filePath = 'uuid-book-1.fb2',
    this.fileHash = 'deadbeef',
    this.totalChars = 90000,
    this.bookmarkOffset = 0,
    this.confirmedOffset = 0,
  });

  final String title;
  final String author;
  final int totalPages;
  final int startPage;
  final int currentPage;
  final DateTime? createdAt;
  final DateTime? finishedAt;
  final String uuid;
  final String format;
  final String? filePath;
  final String? fileHash;
  final int totalChars;
  final int bookmarkOffset;
  final int confirmedOffset;
}

/// A reading entry to seed into the v6 fixture (raw values).
class V6EntrySeed {
  const V6EntrySeed({
    required this.bookId,
    required this.isoDate,
    required this.endPage,
    required this.pagesRead,
    this.uuid,
    this.updatedAt,
  });

  final int bookId;
  final String isoDate;
  final int endPage;
  final int pagesRead;
  final String? uuid;
  final DateTime? updatedAt;
}

/// A reader-settings row to seed into the v6 fixture (raw values — the v6 shape,
/// NO `font_weight`/`line_spacing`). `bookId == null` is the global-default row;
/// a concrete id is a per-book override.
class V6ReaderSettingsSeed {
  const V6ReaderSettingsSeed({
    this.bookId,
    this.fontScale,
    this.fontFamily,
    this.themeMode,
    this.orientationLock,
    this.readingMargin = 'none',
  });

  final int? bookId;
  final double? fontScale;
  final String? fontFamily;
  final String? themeMode;
  final String? orientationLock;
  final String readingMargin;
}

/// A habit row to seed into the v6 fixture.
class V6HabitSeed {
  const V6HabitSeed({
    this.name = 'Read 50 pages a day',
    this.type = 'count',
    this.targetPages = 50,
    this.sortOrder = 0,
    this.createdAt,
  });

  final String name;
  final String type;
  final int? targetPages;
  final int sortOrder;
  final DateTime? createdAt;
}

/// Builds a schemaVersion-6 SQLite database at [path] (the frozen v6 schema +
/// the given seed rows, stamped `PRAGMA user_version = 6`), using the raw
/// `sqlite3` API so a fresh `AppDatabase` (v7) re-opening the same file runs
/// `onUpgrade(from: 6, to: 7)`. The connection is fully closed before returning.
void buildV6DatabaseFile(
  String path, {
  List<V6BookSeed> books = const [],
  List<V6EntrySeed> entries = const [],
  List<V6ReaderSettingsSeed> readerSettings = const [],
  List<V6HabitSeed> habits = const [],
}) {
  final db = sqlite3.open(path);
  try {
    for (final stmt in v6SchemaStatements) {
      db.execute(stmt);
    }
    for (final b in books) {
      db.execute(
        'INSERT INTO "books" ("title", "author", "total_pages", "start_page", '
        '"current_page", "created_at", "finished_at", "uuid", "format", '
        '"file_path", "file_hash", "total_chars", "bookmark_offset", '
        '"confirmed_offset") '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [
          b.title,
          b.author,
          b.totalPages,
          b.startPage,
          b.currentPage,
          driftEpochSeconds(b.createdAt ?? DateTime.utc(2026, 6, 1)),
          b.finishedAt == null ? null : driftEpochSeconds(b.finishedAt!),
          b.uuid,
          b.format,
          b.filePath,
          b.fileHash,
          b.totalChars,
          b.bookmarkOffset,
          b.confirmedOffset,
        ],
      );
    }
    for (final e in entries) {
      db.execute(
        'INSERT INTO "reading_entries" ("book_id", "date", "end_page", '
        '"pages_read", "updated_at", "uuid") VALUES (?, ?, ?, ?, ?, ?)',
        [
          e.bookId,
          e.isoDate,
          e.endPage,
          e.pagesRead,
          driftEpochSeconds(e.updatedAt ?? DateTime.utc(2026, 6, 1)),
          e.uuid ?? 'uuid-entry-${e.bookId}-${e.isoDate}',
        ],
      );
    }
    for (final h in habits) {
      db.execute(
        'INSERT INTO "habits" ("name", "type", "target_pages", "created_at", '
        '"sort_order") VALUES (?, ?, ?, ?, ?)',
        [
          h.name,
          h.type,
          h.targetPages,
          driftEpochSeconds(h.createdAt ?? DateTime.utc(2026, 6, 1)),
          h.sortOrder,
        ],
      );
    }
    for (final s in readerSettings) {
      db.execute(
        'INSERT INTO "reader_settings" ("book_id", "font_scale", '
        '"font_family", "theme_mode", "orientation_lock", "reading_margin") '
        'VALUES (?, ?, ?, ?, ?, ?)',
        [
          s.bookId,
          s.fontScale,
          s.fontFamily,
          s.themeMode,
          s.orientationLock,
          s.readingMargin,
        ],
      );
    }
    // Stamp the prior version so the v7 AppDatabase takes the upgrade path.
    db.execute('PRAGMA user_version = 6');
  } finally {
    db.dispose();
  }
}
