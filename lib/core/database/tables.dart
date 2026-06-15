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

/// One row per user-created **navigation bookmark** (Epic C / ADR-C3 — schema
/// v6). Fully SEPARATE from the single [Books.bookmarkOffset] resume position:
/// a book may have many of these, each marking a place the user wants to return
/// to. The domain value object is named `UserBookmark` (NOT `Bookmark`) so the
/// multi-bookmark feature can never be conflated with the resume offset in code.
///
/// A bookmark is just `(book, charOffset, title, createdAt)`: the [charOffset]
/// is the global char position to jump to; the [title] is the auto-label (page
/// number or selected snippet — no typed notes in v1, ADR-C4).
@DataClassName('BookmarkRow')
class Bookmarks extends Table {
  /// Surrogate primary key.
  IntColumn get id => integer().autoIncrement()();

  /// FK to the owning book. `ON DELETE CASCADE` so deleting a book removes its
  /// bookmarks (requires `PRAGMA foreign_keys = ON`, asserted on open — AC-C7
  /// keeps this table independent of the resume/progress offsets on [Books]).
  IntColumn get bookId =>
      integer().references(Books, #id, onDelete: KeyAction.cascade)();

  /// The global char offset this bookmark marks (the jump target — ADR-C2). The
  /// device/reflow-independent position, like the resume/confirmed offsets.
  IntColumn get charOffset => integer()();

  /// The auto-label shown in the bookmarks sheet ("Page N" for a page bookmark,
  /// the selected snippet for a selection bookmark — ADR-C4).
  TextColumn get title => text()();

  /// When the bookmark was created (drives list display; injected-clock sourced).
  DateTimeColumn get createdAt => dateTime()();
}

/// One row per user-created **highlight** (Epic C / ADR-C2 — schema v6): a
/// colored span over a char range, rendered as a background behind the text.
///
/// A highlight is `(book, [startOffset, endOffset), colorId, snippet, createdAt)`
/// where `startOffset < endOffset`, [colorId] is the 4-color palette index
/// (`0..3` — yellow/green/blue/pink, the render colors come from
/// `reading_theme.dart` in a later stage), and [snippet] is the highlighted text
/// kept for the list label. Like [Bookmarks], it is fully separate from the
/// [Books] resume/progress offsets (AC-C7).
@DataClassName('HighlightRow')
class Highlights extends Table {
  /// Surrogate primary key.
  IntColumn get id => integer().autoIncrement()();

  /// FK to the owning book. `ON DELETE CASCADE` so deleting a book removes its
  /// highlights (requires `PRAGMA foreign_keys = ON`).
  IntColumn get bookId =>
      integer().references(Books, #id, onDelete: KeyAction.cascade)();

  /// Inclusive start char offset of the highlighted span (`start < end`).
  IntColumn get startOffset => integer()();

  /// Exclusive end char offset of the highlighted span.
  IntColumn get endOffset => integer()();

  /// The 4-color palette index (`0..3`). The actual render color is resolved
  /// (day/night aware) by the palette in a later stage; here it is just the int.
  IntColumn get colorId => integer()();

  /// The highlighted text, kept for the bookmarks-sheet list label (ADR-C4).
  TextColumn get snippet => text()();

  /// When the highlight was created. The most-recent highlight's [colorId] is
  /// the derived "last-used color" (ADR-C4 — no extra column).
  DateTimeColumn get createdAt => dateTime()();
}

/// One row per active reading **goal**, keyed by [period] (schema v8 — the
/// goals-and-analytics refactor that REPLACED the auto-derived Habits feature).
///
/// A goal is just a target: its daily achievement (✓/✗ on the statistics
/// calendar) is *derived* from [ReadingEntries] via `GoalEngine.isMet`
/// (`dayTotal >= targetPages`) — there is no per-day check-in to store.
///
/// [period] is a **stable string token** (`'daily'` is the only row built now;
/// `'weekly'`/`'monthly'` are future rows — no schema change needed, per the
/// plan's scope note: the column makes *storage* extensible, the weekly/monthly
/// *logic* is future work). It is `NOT NULL UNIQUE` (via [uniqueKeys]) so there
/// is at most one goal per period; **no row = no goal**, and clearing a goal
/// deletes the row. `targetPages >= 1` is validated at the **repo/form** layer
/// (mirroring the old `Habit.isValidShape`), NOT a DB CHECK (Eng S5).
@DataClassName('GoalRow')
class Goals extends Table {
  /// Surrogate primary key.
  IntColumn get id => integer().autoIncrement()();

  /// The goal period as a stable string token (`'daily'` now). `NOT NULL`
  /// (a plain unique key works — unlike a nullable column SQLite would treat
  /// multiple NULLs as distinct) and UNIQUE via [uniqueKeys] (one goal per
  /// period). The enum-like token is rename-safe; the daily-goal mapping lives
  /// in the repository.
  TextColumn get period => text()();

  /// Daily page target. `>= 1` enforced at the repo/form layer (Eng S5), not as
  /// a DB CHECK — the DAO stores whatever it is given.
  IntColumn get targetPages => integer()();

  /// When the goal row was created.
  DateTimeColumn get createdAt => dateTime()();

  /// When the goal row was last written.
  DateTimeColumn get updatedAt => dateTime()();

  /// At most one goal per [period].
  @override
  List<Set<Column>> get uniqueKeys => [
        {period},
      ];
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

  // ---- v4 (reader side margins — reader-polish-2 Task B) --------------------

  /// Reading side-margin token (`'none'` | `'small'` | `'medium'` | `'large'`)
  /// — drives the reader body's horizontal padding (reader-polish-2 AC-P3/P4).
  /// **Defaults `'none'`** (no left/right gutter — the explicit owner ask,
  /// AC-P4) so the v3→v4 `ADD COLUMN` backfills existing rows without failing on
  /// a populated table (Eng A-4.2). NOT nullable — it carries the inherit-able
  /// default directly; the codec maps any unknown/empty token back to `none`.
  TextColumn get readingMargin => text().withDefault(const Constant('none'))();

  // ---- v7 (reader body weight + line spacing — reader-display-2) ------------
  //
  // Two NULLABLE display tokens added by the v6→v7 migration (each guarded by
  // `_columnExists`), mirroring the field-level inherit model: `null` means
  // "inherit" (per-book ?? global ?? hardcoded default), exactly like the other
  // nullable reader-settings fields. The codec maps any unknown/empty token back
  // to its default (`regular` / `normal`).

  /// Body font-weight token (`'light'` | `'regular'` | `'medium'` |
  /// `'semibold'`) — the base weight body prose renders at (reader-display-2), or
  /// `null` to inherit. Resolved to a [FontWeight] by the reader.
  TextColumn get fontWeight => text().nullable()();

  /// Line-spacing token (`'tight'` | `'normal'` | `'relaxed'` | `'loose'`) — the
  /// body prose line-height (reader-display-2), or `null` to inherit. Resolved to
  /// a height multiplier by the reader.
  TextColumn get lineSpacing => text().nullable()();

  /// At most one settings row per book (and one global `null` row). Enforced as
  /// a uniqueness constraint; SQLite's NULL-distinct semantics keep the single
  /// global row valid alongside it.
  @override
  List<Set<Column>> get uniqueKeys => [
        {bookId},
      ];
}

/// The **single-row, global** reading-controls configuration (Epic A / ADR-A2 —
/// schema v5). Unlike [ReaderSettings] there is no per-book variant this round
/// (owner: global only); the whole table is one row keyed `id == 1`, upserted by
/// the `ReaderControlsDao`. The two tap maps are stored as a compact **CSV of
/// action tokens** (`ReaderControlsCodec`); `tapGridColumns`/`tapGridRows` are
/// stored alongside so a future grid resize makes a stale map detectable. This
/// is a typed table (every column its own field), NOT a key-value blob.
///
/// The migration creates this table **empty**; the `ReaderControlsStore` lazily
/// inserts the default row on first read (so the default row is materialised in
/// exactly one place — no double-insert).
@DataClassName('ReaderControlsRow')
class ReaderControls extends Table {
  /// Surrogate primary key. The single global row is always `id == 1` (the DAO
  /// upserts by this id), so the table holds at most one row.
  IntColumn get id => integer().autoIncrement()();

  /// Whether the volume keys run their mapped actions (master on/off — AC-A1).
  /// Defaults `true` (carries a SQL default so the table-create / any future
  /// ADD COLUMN backfills cleanly).
  BoolColumn get volumeKeysEnabled =>
      boolean().withDefault(const Constant(true))();

  /// The volume-**up** action token (e.g. `'scrollUp'`). Stored as TEXT via
  /// [ReaderAction]'s stable token (unknown → `none` on decode).
  TextColumn get volumeUpAction =>
      text().withDefault(const Constant('scrollUp'))();

  /// The volume-**down** action token (default `'scrollDown'`).
  TextColumn get volumeDownAction =>
      text().withDefault(const Constant('scrollDown'))();

  /// The tap-grid column count (default 10). Persisted so a stale map (dims
  /// mismatch) resets rather than mis-indexing (codec).
  IntColumn get tapGridColumns => integer().withDefault(const Constant(10))();

  /// The tap-grid row count (default 9).
  IntColumn get tapGridRows => integer().withDefault(const Constant(9))();

  /// The single-tap map as a CSV of action tokens (one per cell, row-major).
  /// Defaults empty TEXT; the codec rebuilds the default map from an empty /
  /// wrong-length CSV.
  TextColumn get tapSingleMap => text().withDefault(const Constant(''))();

  /// The double-tap map as a CSV of action tokens.
  TextColumn get tapDoubleMap => text().withDefault(const Constant(''))();

  /// The in-app brightness dimmer level (`1.0` = no dim, floor `0.15`). Defaults
  /// `1.0`; the config value object clamps the range.
  RealColumn get brightness => real().withDefault(const Constant(1.0))();
}
