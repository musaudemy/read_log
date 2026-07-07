import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'reading_entry_dao.g.dart';

/// A `(bookId, pages)` pair returned by the per-book breakdown aggregation.
class BookPagesRow {
  const BookPagesRow(this.bookId, this.pages);

  final int bookId;
  final int pages;
}

/// A `(date, pages)` pair returned by the per-day series aggregation.
class DatePagesRow {
  const DatePagesRow(this.date, this.pages);

  /// ISO `yyyy-MM-dd` civil date.
  final String date;
  final int pages;
}

/// A `(bookId, date, pages)` triple returned by the per-book-per-day
/// aggregation — the input to the Week view's per-book stacked bars.
class BookDatePagesRow {
  const BookDatePagesRow(this.bookId, this.date, this.pages);

  final int bookId;

  /// ISO `yyyy-MM-dd` civil date.
  final String date;
  final int pages;
}

/// Data-access object for the [ReadingEntries] table.
///
/// Provides the upsert used by the write path, the baseline lookup, and the
/// SUM / GROUP BY aggregation queries that feed statistics. The only "logic"
/// here is SQL aggregation; deltas/streak math live in `core/progress`.
@DriftAccessor(tables: [ReadingEntries])
class ReadingEntryDao extends DatabaseAccessor<AppDatabase>
    with _$ReadingEntryDaoMixin {
  ReadingEntryDao(super.db);

  /// Inclusive `startIso <= date <= endIso` predicate, shared by the range
  /// queries so the bounds logic lives in one place.
  Expression<bool> _inRange(
    ReadingEntries e,
    String startIso,
    String endIso,
  ) =>
      e.date.isBiggerOrEqualValue(startIso) &
      e.date.isSmallerOrEqualValue(endIso);

  /// Inclusive range predicate for `selectOnly` aggregation queries (no row
  /// alias available there — references the table columns directly).
  Expression<bool> _inRangeAgg(String startIso, String endIso) =>
      readingEntries.date.isBiggerOrEqualValue(startIso) &
      readingEntries.date.isSmallerOrEqualValue(endIso);

  /// Inserts or updates the single `(bookId, isoDate)` entry (UNIQUE upsert).
  ///
  /// Multiple updates on the same civil day collapse onto one row, so a day is
  /// never double-counted (GAP-6 / TC-DAO-E-002). [pagesRead] must already be
  /// the engine-computed non-negative delta.
  Future<void> upsertForDay({
    required int bookId,
    required String isoDate,
    required int endPage,
    required int pagesRead,
    required DateTime updatedAt,
  }) =>
      into(readingEntries).insert(
        ReadingEntriesCompanion.insert(
          bookId: bookId,
          date: isoDate,
          endPage: endPage,
          pagesRead: pagesRead,
          updatedAt: updatedAt,
        ),
        onConflict: DoUpdate(
          (_) => ReadingEntriesCompanion(
            endPage: Value(endPage),
            pagesRead: Value(pagesRead),
            updatedAt: Value(updatedAt),
          ),
          target: [readingEntries.bookId, readingEntries.date],
        ),
      );

  /// The most recent entry for [bookId] strictly **before** [isoDate], or
  /// `null` if none. Its `endPage` is the baseline for the new day's delta;
  /// callers fall back to the book's `startPage` when this is `null`.
  Future<ReadingEntryRow?> latestEntryBefore(int bookId, String isoDate) {
    final query = select(readingEntries)
      ..where(
        (e) => e.bookId.equals(bookId) & e.date.isSmallerThanValue(isoDate),
      )
      ..orderBy([(e) => OrderingTerm.desc(e.date)])
      ..limit(1);
    return query.getSingleOrNull();
  }

  /// Reactive stream of a single book's entries, most recent day first, capped
  /// at [limit]. Powers the book-detail "recent entries" list (SP-05); emits on
  /// every write to that book's entries so the history stays live (AC-09).
  Stream<List<ReadingEntryRow>> watchRecentForBook(
    int bookId, {
    int limit = 7,
  }) {
    final query = select(readingEntries)
      ..where((e) => e.bookId.equals(bookId))
      ..orderBy([(e) => OrderingTerm.desc(e.date)])
      ..limit(limit);
    return query.watch();
  }

  /// One-shot read of the `(bookId, isoDate)` entry, or `null`.
  Future<ReadingEntryRow?> entryForDay(int bookId, String isoDate) =>
      (select(readingEntries)
            ..where((e) => e.bookId.equals(bookId) & e.date.equals(isoDate)))
          .getSingleOrNull();

  /// One-shot read of every entry row, ordered by id ascending. Used by the
  /// backup export to serialize all reading entries (SP-10 / AC-19).
  Future<List<ReadingEntryRow>> getAllEntries() =>
      (select(readingEntries)..orderBy([(e) => OrderingTerm.asc(e.id)])).get();

  /// Inserts an entry row (used by the backup import to reinsert recomputed
  /// entries). [pagesRead] must already be the engine-computed non-negative
  /// delta — the import recomputes it, never trusting the file (SP-10 / AC-3).
  Future<void> insertEntry(ReadingEntriesCompanion entry) =>
      into(readingEntries).insert(entry);

  /// Deletes every entry row. Used by the transactional replace-import to wipe
  /// before reinserting (SP-10 / AC-5).
  Future<int> deleteAllEntries() => delete(readingEntries).go();

  /// Deletes all reading entries for [bookId]. Backs the transactional
  /// **reset reading progress** path (sp-r7 / AC-R15): clearing a single book's
  /// history for a deliberate re-read, without touching other books' entries.
  /// Returns the number of rows removed.
  Future<int> deleteForBook(int bookId) =>
      (delete(readingEntries)..where((e) => e.bookId.equals(bookId))).go();

  /// Reactive stream of all entries whose date is within
  /// `[startIso, endIso]` (inclusive), ascending by date.
  Stream<List<ReadingEntryRow>> watchEntriesInRange(
    String startIso,
    String endIso,
  ) {
    final query = select(readingEntries)
      ..where((e) => _inRange(e, startIso, endIso))
      ..orderBy([(e) => OrderingTerm.asc(e.date)]);
    return query.watch();
  }

  /// Reactive stream of the total pages read across all books within
  /// `[startIso, endIso]` (inclusive). Emits on every relevant write.
  Stream<int> watchSumPagesInRange(String startIso, String endIso) {
    final total = readingEntries.pagesRead.sum();
    final query = selectOnly(readingEntries)
      ..addColumns([total])
      ..where(_inRangeAgg(startIso, endIso));
    return query.map((row) => row.read(total) ?? 0).watchSingle();
  }

  /// One-shot total pages read within `[startIso, endIso]` (inclusive).
  Future<int> sumPagesInRange(String startIso, String endIso) {
    final total = readingEntries.pagesRead.sum();
    final query = selectOnly(readingEntries)
      ..addColumns([total])
      ..where(_inRangeAgg(startIso, endIso));
    return query.map((row) => row.read(total) ?? 0).getSingle();
  }

  /// Per-day SUM of pages read within `[startIso, endIso]` (inclusive).
  /// Only days with entries appear — callers zero-fill via `DateRange.daysIn`.
  Future<List<DatePagesRow>> sumByDateInRange(
    String startIso,
    String endIso,
  ) {
    final total = readingEntries.pagesRead.sum();
    final query = selectOnly(readingEntries)
      ..addColumns([readingEntries.date, total])
      ..where(_inRangeAgg(startIso, endIso))
      ..groupBy([readingEntries.date])
      ..orderBy([OrderingTerm.asc(readingEntries.date)]);
    return query.map((row) {
      return DatePagesRow(
        row.read(readingEntries.date)!,
        row.read(total) ?? 0,
      );
    }).get();
  }

  /// Reactive per-day SUM of pages read within `[startIso, endIso]`
  /// (inclusive), ascending by date — the streaming twin of [sumByDateInRange].
  /// Only days with entries appear (callers zero-fill via `DateRange.daysIn`);
  /// emits on every relevant write so the analytics windows + goal marks stay
  /// live (ACH-12).
  Stream<List<DatePagesRow>> watchSumByDateInRange(
    String startIso,
    String endIso,
  ) {
    final total = readingEntries.pagesRead.sum();
    final query = selectOnly(readingEntries)
      ..addColumns([readingEntries.date, total])
      ..where(_inRangeAgg(startIso, endIso))
      ..groupBy([readingEntries.date])
      ..orderBy([OrderingTerm.asc(readingEntries.date)]);
    return query.map((row) {
      return DatePagesRow(
        row.read(readingEntries.date)!,
        row.read(total) ?? 0,
      );
    }).watch();
  }

  /// Per-book SUM of pages read within `[startIso, endIso]` (inclusive),
  /// descending by pages. Empty books are absent.
  Future<List<BookPagesRow>> sumByBookInRange(String startIso, String endIso) {
    final total = readingEntries.pagesRead.sum();
    final query = selectOnly(readingEntries)
      ..addColumns([readingEntries.bookId, total])
      ..where(_inRangeAgg(startIso, endIso))
      ..groupBy([readingEntries.bookId])
      ..orderBy([OrderingTerm.desc(total)]);
    return query.map((row) {
      return BookPagesRow(
        row.read(readingEntries.bookId)!,
        row.read(total) ?? 0,
      );
    }).get();
  }

  /// Per-`(book, day)` SUM of pages read within `[startIso, endIso]`
  /// (inclusive) — the input to the Week view's per-book stacked bars. Only
  /// `(book, day)` pairs with reading appear; the cubit folds these into per-week
  /// per-book segments. Unordered (the fold groups by week + book).
  Future<List<BookDatePagesRow>> sumByBookAndDateInRange(
    String startIso,
    String endIso,
  ) {
    final total = readingEntries.pagesRead.sum();
    final query = selectOnly(readingEntries)
      ..addColumns([readingEntries.bookId, readingEntries.date, total])
      ..where(_inRangeAgg(startIso, endIso))
      ..groupBy([readingEntries.bookId, readingEntries.date]);
    return query.map((row) {
      return BookDatePagesRow(
        row.read(readingEntries.bookId)!,
        row.read(readingEntries.date)!,
        row.read(total) ?? 0,
      );
    }).get();
  }

  /// All distinct civil dates that have at least one entry (any book), as ISO
  /// strings ascending. Feeds the pure `ProgressEngine.currentStreak`.
  Future<List<String>> distinctEntryDates() async {
    final query = selectOnly(readingEntries, distinct: true)
      ..addColumns([readingEntries.date])
      ..orderBy([OrderingTerm.asc(readingEntries.date)]);
    final rows = await query.map((row) => row.read(readingEntries.date)!).get();
    return rows;
  }

  /// Reactive stream of distinct entry dates (ISO), ascending — so the streak
  /// chip updates live on writes.
  Stream<List<String>> watchDistinctEntryDates() {
    final query = selectOnly(readingEntries, distinct: true)
      ..addColumns([readingEntries.date])
      ..orderBy([OrderingTerm.asc(readingEntries.date)]);
    return query.map((row) => row.read(readingEntries.date)!).watch();
  }
}
