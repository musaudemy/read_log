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

  /// Exactly one entry per book per day.
  @override
  List<Set<Column>> get uniqueKeys => [
        {bookId, date},
      ];
}
