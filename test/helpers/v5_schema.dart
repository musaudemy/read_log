// Frozen ReadLog **schemaVersion 5** SQLite DDL — the v5→v6 migration fixture
// baseline (Epic C: user bookmarks + highlights / S1). Mirrors `v4_schema.dart`.
//
// Drift 2.29 builds DDL from column metadata at runtime (it does not embed
// CREATE TABLE strings), so we hand-freeze the EXACT statements Drift emitted at
// v5 here — captured from `sqlite_master` on the current schema (the v6
// statements minus the two v6-only `bookmarks`/`highlights` TABLEs). These must
// NOT be regenerated, so a later schema edit can never silently change the "v5"
// baseline the migration test upgrades from.
//
// v5 = v4 + the single `reader_controls` TABLE (Epic A). The standalone UNIQUE
// uuid / reader-settings indices the v2→v3 migration creates via customStatement
// are included so the fixture matches a real migrated-to-v5 database; they are
// inert for the v5→v6 createTable.
//
// Datetime columns are INTEGER (Drift's default = Unix epoch **seconds**); the
// seed helpers encode `DateTime`s accordingly so the v6 DAO reads them back.
//
// Seeded with the raw `sqlite3` API (the same native library Drift's
// `NativeDatabase` uses) rather than by driving a Drift executor: that keeps us
// out of Drift's open/migration machinery entirely and lets us stamp
// `PRAGMA user_version = 5` directly, so a fresh `AppDatabase` (schemaVersion 6)
// re-opening the same file correctly runs `onUpgrade(from: 5, to: 6)`.
import 'package:sqlite3/sqlite3.dart';

/// `books` exactly as schemaVersion 5 created it (identical to v3/v4).
const String v5CreateBooks =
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

/// `habits` exactly as schemaVersion 5 created it (unchanged since v2).
const String v5CreateHabits =
    'CREATE TABLE "habits" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
    '"name" TEXT NOT NULL, "type" TEXT NOT NULL, "target_pages" INTEGER NULL, '
    '"created_at" INTEGER NOT NULL, "archived_at" INTEGER NULL, '
    '"sort_order" INTEGER NOT NULL DEFAULT 0, "category_id" INTEGER NULL)';

/// `reading_entries` exactly as schemaVersion 5 created it (unchanged since v3).
const String v5CreateReadingEntries =
    'CREATE TABLE "reading_entries" ("id" INTEGER NOT NULL PRIMARY KEY '
    'AUTOINCREMENT, "book_id" INTEGER NOT NULL REFERENCES books (id) ON DELETE '
    'CASCADE, "date" TEXT NOT NULL, "end_page" INTEGER NOT NULL, '
    '"pages_read" INTEGER NOT NULL, "updated_at" INTEGER NOT NULL, '
    '"uuid" TEXT NULL, UNIQUE ("book_id", "date"))';

/// `reader_settings` exactly as schemaVersion 5 created it (v4 — incl. the
/// `reading_margin TEXT DEFAULT 'none'` column). v5→v6 leaves this untouched.
const String v5CreateReaderSettings =
    'CREATE TABLE "reader_settings" ("id" INTEGER NOT NULL PRIMARY KEY '
    'AUTOINCREMENT, "book_id" INTEGER NULL REFERENCES books (id) ON DELETE '
    'CASCADE, "font_scale" REAL NULL, "font_family" TEXT NULL, '
    '"theme_mode" TEXT NULL, "orientation_lock" TEXT NULL, '
    '"reading_margin" TEXT NOT NULL DEFAULT \'none\', '
    'UNIQUE ("book_id"))';

/// `reader_controls` exactly as schemaVersion 5 created it (the v4→v5 addition —
/// Epic A). v5→v6 leaves this table untouched.
const String v5CreateReaderControls =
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

/// The `date` index exactly as schemaVersion 5 created it (unchanged from v1).
const String v5CreateReadingEntriesDateIndex =
    'CREATE INDEX idx_reading_entries_date ON reading_entries (date)';

/// The standalone UNIQUE uuid / reader-settings indices the v2→v3 migration
/// creates (so a migrated-to-v5 DB matches the fixture). Inert for v5→v6.
const String v5CreateBooksUuidIndex =
    'CREATE UNIQUE INDEX IF NOT EXISTS idx_books_uuid ON books (uuid)';
const String v5CreateReadingEntriesUuidIndex =
    'CREATE UNIQUE INDEX IF NOT EXISTS idx_reading_entries_uuid '
    'ON reading_entries (uuid)';
const String v5CreateReaderSettingsBookIndex =
    'CREATE UNIQUE INDEX IF NOT EXISTS idx_reader_settings_book '
    'ON reader_settings (book_id)';

/// All v5 schema statements, in dependency order (tables → indices). NOTE: there
/// are NO `bookmarks`/`highlights` tables at v5 — the v5→v6 migration creates
/// them.
const List<String> v5SchemaStatements = [
  v5CreateBooks,
  v5CreateHabits,
  v5CreateReadingEntries,
  v5CreateReaderSettings,
  v5CreateReaderControls,
  v5CreateReadingEntriesDateIndex,
  v5CreateBooksUuidIndex,
  v5CreateReadingEntriesUuidIndex,
  v5CreateReaderSettingsBookIndex,
];

/// Encodes a [DateTime] the way Drift's default datetime mapping does (integer
/// **seconds** since the Unix epoch), for raw-SQL fixture inserts.
int driftEpochSeconds(DateTime dt) => dt.toUtc().millisecondsSinceEpoch ~/ 1000;

/// A book to seed into the v5 fixture (raw values; includes the v3 file/offset
/// columns so the migration is exercised against a realistic FB2 row).
class V5BookSeed {
  const V5BookSeed({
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

/// A reading entry to seed into the v5 fixture (raw values).
class V5EntrySeed {
  const V5EntrySeed({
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

/// A reader-settings row to seed into the v5 fixture (raw values). `bookId ==
/// null` is the global-default row; a concrete id is a per-book override.
class V5ReaderSettingsSeed {
  const V5ReaderSettingsSeed({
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

/// A habit row to seed into the v5 fixture.
class V5HabitSeed {
  const V5HabitSeed({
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

/// Whether to seed the single `reader_controls` row (the lazily-materialised
/// default row may already exist on a real migrated-to-v5 DB if the user opened
/// the reader). Default: seed it, to prove the v5→v6 migration preserves it.
class V5ControlsSeed {
  const V5ControlsSeed({
    this.volumeKeysEnabled = true,
    this.volumeUpAction = 'scrollUp',
    this.volumeDownAction = 'scrollDown',
    this.tapGridColumns = 10,
    this.tapGridRows = 9,
    this.tapSingleMap = '',
    this.tapDoubleMap = '',
    this.brightness = 1.0,
  });

  final bool volumeKeysEnabled;
  final String volumeUpAction;
  final String volumeDownAction;
  final int tapGridColumns;
  final int tapGridRows;
  final String tapSingleMap;
  final String tapDoubleMap;
  final double brightness;
}

/// Builds a schemaVersion-5 SQLite database at [path] (the frozen v5 schema +
/// the given seed rows, stamped `PRAGMA user_version = 5`), using the raw
/// `sqlite3` API so a fresh `AppDatabase` (v6) re-opening the same file runs
/// `onUpgrade(from: 5, to: 6)`. The connection is fully closed before returning.
void buildV5DatabaseFile(
  String path, {
  List<V5BookSeed> books = const [],
  List<V5EntrySeed> entries = const [],
  List<V5ReaderSettingsSeed> readerSettings = const [],
  List<V5HabitSeed> habits = const [],
  List<V5ControlsSeed> controls = const [],
}) {
  final db = sqlite3.open(path);
  try {
    for (final stmt in v5SchemaStatements) {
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
    for (final c in controls) {
      db.execute(
        'INSERT INTO "reader_controls" ("volume_keys_enabled", '
        '"volume_up_action", "volume_down_action", "tap_grid_columns", '
        '"tap_grid_rows", "tap_single_map", "tap_double_map", "brightness") '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        [
          c.volumeKeysEnabled ? 1 : 0,
          c.volumeUpAction,
          c.volumeDownAction,
          c.tapGridColumns,
          c.tapGridRows,
          c.tapSingleMap,
          c.tapDoubleMap,
          c.brightness,
        ],
      );
    }
    // Stamp the prior version so the v6 AppDatabase takes the upgrade path.
    db.execute('PRAGMA user_version = 5');
  } finally {
    db.dispose();
  }
}
