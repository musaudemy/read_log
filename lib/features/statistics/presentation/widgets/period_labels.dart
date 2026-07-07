import 'package:intl/intl.dart';

import '../../../../core/utils/date_range.dart';

/// Human-readable labels for the analytics windows + their folded buckets
/// (goals-and-analytics). One place so the calendar header, the week/month rows,
/// and the [PeriodNavigator] all read identically. Pure formatting (no math, no
/// `DateTime.now()`); uses `intl` for locale-aware month names.
abstract final class PeriodLabels {
  const PeriodLabels._();

  static final DateFormat _monthYear = DateFormat.yMMMM(); // June 2026
  static final DateFormat _monthShortDay = DateFormat.MMMd(); // Jun 7
  static final DateFormat _monthShort = DateFormat.MMM(); // Jun
  static final DateFormat _monthFull = DateFormat.MMMM(); // June
  static final DateFormat _year = DateFormat.y(); // 2026

  /// `June 2026` — the calendar header / Day navigator label.
  static String monthYear(DateTime month) => _monthYear.format(month);

  /// `Jun 7` — a short month/day used for week labels.
  static String monthDay(DateTime day) => _monthShortDay.format(day);

  /// A week bucket's label — just its **start** date, e.g. `Jun 1` (the Monday
  /// the week begins). The week rows read as a clean date list rather than a
  /// `Jun 1 – Jun 7` span (owner request 2026-06-16).
  static String weekStart(DateRange range) => monthDay(range.start);

  /// The label of a month bucket — just the month name, e.g. `June` (the year is
  /// the window header's job; the Month view is a single calendar year).
  static String monthBucket(DateRange range) => _monthFull.format(range.start);

  /// The navigator's window label for [period] anchored at [anchor]:
  ///  * Day   → `June 2026` (the calendar month);
  ///  * Week  → `Apr – Jun 2026` (the 3-month window of weeks);
  ///  * Month → `2026` (the calendar year).
  static String windowLabel(Period period, DateTime anchor) {
    switch (period) {
      case Period.day:
        return monthYear(anchor);
      case Period.week:
        // Label the Week window by its LOGICAL month range derived from the
        // anchor — NOT the snapped Mon–Sun span of forPeriod(), whose start can
        // fall in the previous month and end in the next (so a 3-month window
        // would render a 4–5 month span, e.g. "Mar – Jul"). The window ends in
        // the anchor's month and covers kWeekWindowMonths whole months. The
        // per-week ROWS keep their (correct) Mon-first start labels; only this
        // header label is logical.
        final weekStart = DateTime(
          anchor.year,
          anchor.month - (DateRange.kWeekWindowMonths - 1),
          1,
        );
        return _monthRangeLabel(weekStart, DateRange.startOfMonth(anchor));
      case Period.month:
        // The Month view is one calendar year — the header is just that year.
        return _year.format(DateTime(anchor.year));
    }
  }

  /// A `Mon Yyyy – Mon Yyyy` label across the calendar months of [start] and
  /// [end] (collapsing the year when both ends share it).
  static String _monthRangeLabel(DateTime start, DateTime end) {
    final startMonth = DateTime(start.year, start.month, 1);
    final endMonth = DateTime(end.year, end.month, 1);
    final startM = _monthShort.format(startMonth);
    final endM = _monthShort.format(endMonth);
    if (startMonth.year == endMonth.year) {
      return '$startM – $endM ${_year.format(endMonth)}';
    }
    return '$startM ${_year.format(startMonth)} – '
        '$endM ${_year.format(endMonth)}';
  }
}
