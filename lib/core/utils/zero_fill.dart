import '../database/daos/reading_entry_dao.dart';
import 'date_range.dart';
import 'date_x.dart';

/// One zero-filled `(civil date, pages)` point on a continuous date axis.
///
/// Framework-free value pair the repositories map onto their own domain types
/// (statistics' `DayPages`). Kept tiny and local to the helper so neither
/// `core/utils` nor the feature layers gain a dependency on the other.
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
/// zero-fill` skeleton (Eng Q-2): it backs the analytics windows in
/// `StatisticsRepositoryImpl` (the per-day series + its week/month folds and the
/// month-calendar marks), so the gap-filling logic and its DST-safety (via
/// [DateRange.daysIn]) live in one place rather than being copy-pasted.
List<DatePoint> zeroFillByDate(Iterable<DatePagesRow> rows, DateRange range) {
  // Index the sparse rows by ISO date for O(1) lookup during the fill.
  final byDate = {for (final row in rows) row.date: row.pages};
  return [
    for (final day in DateRange.daysIn(range))
      DatePoint(day, byDate[civilDate(day)] ?? 0),
  ];
}

/// Folds a **continuous per-day** [series] (as produced by [zeroFillByDate])
/// into whole-week buckets via [DateRange.weeksIn] — the Week view's rows
/// (goals-and-analytics). Each bucket sums the pages of the civil days that fall
/// in its Mon–Sun span; every day lands in exactly one bucket, so
/// `Σ(bucket pages) == Σ(series pages)`.
///
/// This is a **pure fold** of an already-queried series (≤365 day-rows) — not a
/// business rule and not new SQL (one query path, DST-safe via calendar
/// stepping). [span] bounds the week partition (typically
/// `forPeriod(Period.week, …)`); days in [series] outside any week of [span] are
/// ignored.
List<PeriodBucket> foldByWeek(List<DatePoint> series, DateRange span) =>
    _foldInto(series, DateRange.weeksIn(span));

/// Folds a continuous per-day [series] into calendar-month buckets via
/// [DateRange.monthsIn] — the Month view's rows. Mirror of [foldByWeek];
/// `Σ(bucket pages) == Σ(series pages)`.
List<PeriodBucket> foldByMonth(List<DatePoint> series, DateRange span) =>
    _foldInto(series, DateRange.monthsIn(span));

/// Sums [series] day-pages into each sub-range of [buckets]. Indexes the series
/// by ISO date once (O(days)), then walks each bucket's `daysIn`. Days outside
/// every bucket are dropped; a day cannot land in two buckets because the
/// partitions ([DateRange.weeksIn]/[DateRange.monthsIn]) are non-overlapping.
List<PeriodBucket> _foldInto(List<DatePoint> series, List<DateRange> buckets) {
  final byDate = {for (final p in series) civilDate(p.date): p.pages};
  return [
    for (final bucket in buckets)
      PeriodBucket(
        bucket,
        [
          for (final day in DateRange.daysIn(bucket))
            byDate[civilDate(day)] ?? 0,
        ].fold<int>(0, (a, b) => a + b),
      ),
  ];
}
