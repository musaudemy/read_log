import '../database/daos/reading_entry_dao.dart';
import 'date_range.dart';
import 'date_x.dart';

/// One zero-filled `(civil date, pages)` point on a continuous date axis.
///
/// Framework-free value pair the repositories map onto their own domain types
/// (statistics' `DayPages`, habits' `HabitDay`). Kept tiny and local to the
/// helper so neither `core/utils` nor the feature layers gain a dependency on
/// the other.
class DatePoint {
  const DatePoint(this.date, this.pages);

  /// Civil date (local midnight).
  final DateTime date;

  /// Pages read that day (`0` for a zero-filled gap day).
  final int pages;
}

/// Turns the **sparse** per-day SUM rows from
/// `ReadingEntryDao.sumByDateInRange` / `watchSumByDateInRange` into a
/// **continuous, ascending** series across every civil day in [range], filling
/// days with no entries with `0`.
///
/// This is the single source of the `sparse rows → byDate map → daysIn
/// zero-fill` skeleton (Eng Q-2): it is reused by
/// `StatisticsRepositoryImpl.seriesForPeriod` (chart axis) **and**
/// `HabitRepositoryImpl.watchHistory` (the ✓/✗ grid's per-day totals), so the
/// gap-filling logic and its DST-safety (via [DateRange.daysIn]) live in one
/// place rather than being copy-pasted per feature.
List<DatePoint> zeroFillByDate(Iterable<DatePagesRow> rows, DateRange range) {
  // Index the sparse rows by ISO date for O(1) lookup during the fill.
  final byDate = {for (final row in rows) row.date: row.pages};
  return [
    for (final day in DateRange.daysIn(range))
      DatePoint(day, byDate[civilDate(day)] ?? 0),
  ];
}
