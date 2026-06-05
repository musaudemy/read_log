import 'package:drift/drift.dart';

/// One row per tracked book.
///
/// Schema mirrors the parent plan's data model. `currentPage` carries the
/// invariant `currentPage == max(startPage, latest entry endPage)`, maintained
/// transactionally by `BookRepositoryImpl`. `finishedAt` is set when
/// `currentPage >= totalPages` and **cleared** on a downward correction (AC-17).
@DataClassName('BookRow')
class Books extends Table {
  /// Surrogate primary key.
  IntColumn get id => integer().autoIncrement()();

  /// Book title (required, non-empty enforced at the form / cubit layer).
  TextColumn get title => text()();

  /// Author; optional, defaults to empty string.
  TextColumn get author => text().withDefault(const Constant(''))();

  /// Total page count. Business rule `> 0` is enforced at the form layer; the
  /// DB keeps it a plain non-null int.
  IntColumn get totalPages => integer()();

  /// Baseline page the reader started from (not counted as read). Defaults 0.
  IntColumn get startPage => integer().withDefault(const Constant(0))();

  /// Current page reached. INVARIANT: `max(startPage, latest endPage)`.
  IntColumn get currentPage => integer().withDefault(const Constant(0))();

  /// When the book row was created.
  DateTimeColumn get createdAt => dateTime()();

  /// When the book was finished (`currentPage >= totalPages`); null while
  /// active. Set *and* cleared by the transactional write path (AC-17 / F2).
  DateTimeColumn get finishedAt => dateTime().nullable()();

  // ---- v2 (Habits + Reminders migration) ------------------------------------

  /// Forward-compatible category hook (parent "Resolved Decisions"). Always
  /// `null` this iteration — no `Categories` table yet; null = uncategorized.
  /// Pre-added so the future category feature is a pure additive change.
  IntColumn get categoryId => integer().nullable()();

  /// Whether a daily "log your progress" reminder is scheduled for this book.
  /// Declared `withDefault(false)` so the v1→v2 `ALTER TABLE ADD COLUMN`
  /// backfills existing rows (a NOT NULL add without a default would fail on a
  /// non-empty table — Eng A-4.2).
  BoolColumn get reminderEnabled =>
      boolean().withDefault(const Constant(false))();

  /// The reminder fire time as canonical zero-padded 24-hour `HH:mm` local;
  /// `null` whenever [reminderEnabled] is false.
  TextColumn get reminderTime => text().nullable()();

  // ---- v3 (FB2 reader + library) --------------------------------------------
  //
  // All v3 columns are ADDITIVE: each is either nullable or carries a column
  // default so the v2→v3 `ALTER TABLE ADD COLUMN` backfills existing (legacy)
  // rows without failing on a non-empty table (mirrors the v2 `reminderEnabled`
  // discipline — Eng A-4.2 / C2). `uuid` is added nullable here and backfilled +
  // UNIQUE-indexed during the migration (a populated table cannot take a
  // `NOT NULL UNIQUE` column directly — C2 / TC-R1-MIG-010).

  /// Client-generated **UUID v4** sync identity (ADR-7). Nullable in the column
  /// definition so the migration can add it then backfill via the id seam before
  /// applying the UNIQUE index; always non-null in practice (set on insert /
  /// backfilled on upgrade). Tracked for a future backend without a schema break.
  TextColumn get uuid => text().nullable()();

  /// Book source format: `'fb2'` for imported FB2 books (the default for new
  /// rows). The v2→v3 migration stamps pre-existing manual rows as `'legacy'`
  /// (no file, read-only) so they stay fully trackable (AC-MIGRATE-COMPAT).
  TextColumn get format => text().withDefault(const Constant('fb2'))();

  /// Relative path (under `<appDocs>/books/`) to the imported `.fb2` file, or
  /// `null` for a legacy book with no backing file. Stored relative so a moved
  /// app sandbox still resolves (sp-r3 owns the copy/resolve).
  TextColumn get filePath => text().nullable()();

  /// sha256 content hash of the imported file, used to dedupe re-imports of the
  /// same bytes (AC-R3). `null` for legacy books.
  TextColumn get fileHash => text().nullable()();

  /// Total character count of the parsed FB2 body — the content-stable unit the
  /// synthetic-page engine derives `totalPages` from (`ceil(totalChars /
  /// pageSize)`, ADR-2). Defaults 0 (legacy / not-yet-parsed); populated by the
  /// importer, never hand-entered (AC-R6).
  IntColumn get totalChars => integer().withDefault(const Constant(0))();

  /// Series name from FB2 `<sequence name=…>`, or `null` if the book is not part
  /// of a series.
  TextColumn get seriesName => text().nullable()();

  /// Series index from FB2 `<sequence number=…>`, stored as TEXT to preserve odd
  /// values (e.g. `"2.5"`); `null` when there is no series.
  TextColumn get seriesIndex => text().nullable()();

  /// **Resume bookmark** as a CHAR OFFSET into the book (ADR-4 / C4). Follows the
  /// current scroll position (incl. peeks); controls only "reopen here". Stored
  /// as a char offset (device-independent — a `pageSize` tune never invalidates
  /// it). Defaults 0 (start of book).
  IntColumn get bookmarkOffset => integer().withDefault(const Constant(0))();

  /// **Confirmed progress** as a CHAR OFFSET (ADR-3 / C4): the furthest *read*
  /// position that drives stats. Monotonic up-only (sp-r7). Decoupled from
  /// [bookmarkOffset] so peeking ahead never inflates progress. Defaults 0.
  IntColumn get confirmedOffset => integer().withDefault(const Constant(0))();
}

/// One row per user-defined reading **goal** (a "habit"). There is **no**
/// per-day check-in table — the daily ✓/✗ grid is *derived* from
/// [ReadingEntries] via `HabitEngine.isMet` (parent decision: fully derived).
///
/// `type` is stored as TEXT (`'yesno' | 'count'`) — not an enum index — so the
/// enum is rename-safe; the single mapping lives on `HabitType` in the domain.
@DataClassName('HabitRow')
class Habits extends Table {
  /// Surrogate primary key.
  IntColumn get id => integer().autoIncrement()();

  /// Habit name (required, non-empty enforced at the form / cubit layer).
  TextColumn get name => text()();

  /// `'yesno'` (read anything) or `'count'` (read ≥ [targetPages]).
  TextColumn get type => text()();

  /// Daily page target — required (≥1) for `count`, `null` for `yesno`.
  IntColumn get targetPages => integer().nullable()();

  /// When the habit was created.
  DateTimeColumn get createdAt => dateTime()();

  /// Soft-archive instant; `null` while active. Archiving keeps history but
  /// hides the habit from the active list (ACH-02).
  DateTimeColumn get archivedAt => dateTime().nullable()();

  /// Stable list ordering; defaults 0. Lower sorts first.
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  /// Forward-compatible category hook (parent "Resolved Decisions"). Always
  /// `null` this iteration; null = global/uncategorized.
  IntColumn get categoryId => integer().nullable()();
}

/// One row per `(book, civil day)` — the dated reading events that drive every
/// statistic. `UNIQUE(bookId, date)` makes same-day updates an upsert (no
/// double counting, GAP-6); `INDEX(date)` keeps range SUMs fast.
@DataClassName('ReadingEntryRow')
@TableIndex(name: 'idx_reading_entries_date', columns: {#date})
class ReadingEntries extends Table {
  /// Surrogate primary key.
  IntColumn get id => integer().autoIncrement()();

  /// FK to the owning book. `ON DELETE CASCADE` so deleting a book removes its
  /// entries (requires `PRAGMA foreign_keys = ON`, asserted on open).
  IntColumn get bookId =>
      integer().references(Books, #id, onDelete: KeyAction.cascade)();

  /// The civil date as ISO `yyyy-MM-dd` TEXT (timezone/DST-proof, decision #8).
  TextColumn get date => text()();

  /// The current page reached as of that day's latest update.
  IntColumn get endPage => integer()();

  /// Pages read that day = `ProgressEngine.pagesReadForDay(baseline, endPage)`;
  /// stored pre-aggregated for fast SUM.
  IntColumn get pagesRead => integer()();

  /// When this entry row was last written.
  DateTimeColumn get updatedAt => dateTime()();

  // ---- v3 (FB2 reader + library) --------------------------------------------

  /// Client-generated **UUID v4** sync identity (ADR-7). Added nullable by the
  /// v2→v3 migration, backfilled via the id seam, then UNIQUE-indexed (the same
  /// 3-step path as `Books.uuid` — C2). Always non-null in practice.
  TextColumn get uuid => text().nullable()();

  /// Exactly one entry per book per day.
  @override
  List<Set<Column>> get uniqueKeys => [
        {bookId, date},
      ];
}

/// Reader display/behaviour settings, keyed by **nullable `bookId`** (C5 / L8).
///
/// A row with `bookId == null` holds the **global defaults**; a row with a
/// concrete `bookId` holds that book's **overrides**. The effective setting is a
/// **field-level merge** — `perBookField ?? globalField ?? hardcodedDefault` —
/// computed by `ReaderSettings.resolve(...)` in `reader_settings_dao.dart`
/// (TC-R1-RS-003). Each nullable field means "inherit"; a non-null value
/// overrides. This is a typed table, NOT a key-value blob.
@DataClassName('ReaderSettingsRow')
class ReaderSettings extends Table {
  /// Surrogate primary key.
  IntColumn get id => integer().autoIncrement()();

  /// The book these settings apply to, or `null` for the global-default row.
  /// `ON DELETE CASCADE` so deleting a book drops its per-book override row
  /// (requires `PRAGMA foreign_keys = ON`). `UNIQUE` (one settings row per book;
  /// the global row is the single `null`) is enforced by a partial/expression
  /// index created in the migration — SQLite treats multiple NULLs as distinct,
  /// so a plain UNIQUE would still allow one null row, which is exactly the one
  /// global row we want.
  IntColumn get bookId => integer()
      .nullable()
      .references(Books, #id, onDelete: KeyAction.cascade)();

  /// Font scale multiplier (e.g. `1.0`), or `null` to inherit.
  RealColumn get fontScale => real().nullable()();

  /// Font family: `'serif'` or `'sans'`, or `null` to inherit.
  TextColumn get fontFamily => text().nullable()();

  /// Reader theme: `'day'`, `'night'` or `'system'`, or `null` to inherit.
  TextColumn get themeMode => text().nullable()();

  /// Orientation lock token (e.g. `'portrait'` / `'landscape'` / `'none'`), or
  /// `null` to inherit.
  TextColumn get orientationLock => text().nullable()();

  /// At most one settings row per book (and one global `null` row). Enforced as
  /// a uniqueness constraint; SQLite's NULL-distinct semantics keep the single
  /// global row valid alongside it.
  @override
  List<Set<Column>> get uniqueKeys => [
        {bookId},
      ];
}
