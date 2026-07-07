import 'package:equatable/equatable.dart';

/// The statistics period the user can view.
enum Period { day, week, month }

/// The first day of the week, exposed so changing it is a one-line edit.
/// ReadLog uses Monday (ISO-8601), matching the test specs.
const int kFirstDayOfWeek = DateTime.monday;

/// An **inclusive** civil-date range `[start, endInclusive]` (both endpoints
/// belong to the range). Endpoints are local civil dates; only their
/// year/month/day are meaningful for charting.
///
/// Framework-free value object so it can be shared by both features. Used for
/// period totals, per-day series (with [daysIn] filling gaps with zeros), and
/// per-book breakdowns.
class DateRange extends Equatable {
  const DateRange(this.start, this.endInclusive);

  /// First day of the range (inclusive).
  final DateTime start;

  /// Last day of the range (inclusive).
  final DateTime endInclusive;

  /// The number of whole months the **Week** window spans (3-month window of
  /// weeks ending the anchor's month).
  static const int kWeekWindowMonths = 3;

  /// The number of whole months the **Month** window spans (rolling 12 months
  /// ending the anchor's month).
  static const int kMonthWindowMonths = 12;

  /// The inclusive civil-date range for [period], anchored on [anchor]
  /// (an injected anchor — never a hidden `DateTime.now()`). The analytics
  /// refactor (goals-and-analytics) redefines every window as a navigable span:
  ///
  ///  * [Period.day]   → the **calendar month** containing [anchor]
  ///    (`first … last day of the month`). The Day view renders this as a
  ///    weekday-aligned month grid (see [monthGridDays]).
  ///  * [Period.week]  → a **3-month window of whole weeks** ([kWeekWindowMonths]
  ///    months) ending in [anchor]'s month. The window snaps **outward** to whole
  ///    Mon–Sun weeks: it starts on the Monday on/before the first month's first
  ///    day and ends on the Sunday on/after the last month's last day, so every
  ///    bucket in [weeksIn] is a complete week.
  ///  * [Period.month] → the **whole calendar year** of [anchor] (Jan 1 … Dec
  ///    31), so the Month view always reads January → December regardless of the
  ///    current month (owner request 2026-06-16). Each bucket is a calendar month
  ///    (see [monthsIn]); the window's *year* is what matters (the anchor's month
  ///    is ignored). [kMonthWindowMonths] (= 12) is the year's month count.
  static DateRange forPeriod(Period period, {required DateTime anchor}) {
    switch (period) {
      case Period.day:
        // The whole calendar month containing the anchor.
        final start = startOfMonth(anchor);
        // Day 0 of next month == last day of this month (no overflow).
        final end = DateTime(anchor.year, anchor.month + 1, 0);
        return DateRange(start, end);
      case Period.week:
        // A 3-month window of months, snapped outward to whole Mon–Sun weeks so
        // weeksIn() partitions it into complete weeks. Anchor's month is the
        // last month of the window.
        final firstMonthStart =
            DateTime(anchor.year, anchor.month - (kWeekWindowMonths - 1), 1);
        final lastMonthEnd = DateTime(anchor.year, anchor.month + 1, 0);
        final start = startOfWeek(firstMonthStart);
        final end = endOfWeek(lastMonthEnd);
        return DateRange(start, end);
      case Period.month:
        // The full calendar year of the anchor: Jan 1 … Dec 31. monthsIn() then
        // partitions it into the 12 calendar months Jan…Dec.
        final start = DateTime(anchor.year, 1, 1);
        final end = DateTime(anchor.year, 12, 31);
        return DateRange(start, end);
    }
  }

  /// The anchor of the window **immediately before** [anchor]'s window for
  /// [period] — used by the cubit's `prev()`:
  ///
  ///  * Day   → one calendar month earlier.
  ///  * Week  → [kWeekWindowMonths] months earlier (the previous 3-month window).
  ///  * Month → [kMonthWindowMonths] months earlier (the previous year window).
  ///
  /// Stepping is by **calendar component** (DST-safe) on the first of the month,
  /// so the returned anchor's *month* is what matters (the day is normalized to
  /// the 1st).
  static DateTime previousAnchor(Period period, DateTime anchor) =>
      _shiftAnchorMonths(anchor, -_windowMonths(period));

  /// The anchor of the window **immediately after** [anchor]'s window for
  /// [period] — used by the cubit's `next()`. Mirror of [previousAnchor].
  static DateTime nextAnchor(Period period, DateTime anchor) =>
      _shiftAnchorMonths(anchor, _windowMonths(period));

  /// Whether a `next()` step from [anchor] would cross into the future relative
  /// to [now] — i.e. the window already reaches the present period, so paging
  /// forward is **clamped** (D-FUTURE: no empty future windows).
  ///
  /// True ⇒ a "next" is allowed; false ⇒ "next" is disabled.
  ///
  ///  * Day/Week windows end on the anchor's month, so the test is "is the
  ///    anchor's month strictly before now's month" (compared on the first of the
  ///    month, so the time-of-day is irrelevant).
  ///  * The **Month** window is a whole calendar **year**, so paging forward is
  ///    allowed only while the anchor's *year* is strictly before now's year (no
  ///    empty future years).
  static bool canStepForward(Period period, DateTime anchor, DateTime now) {
    if (period == Period.month) {
      return anchor.year < now.year;
    }
    final anchorMonth = DateTime(anchor.year, anchor.month, 1);
    final nowMonth = DateTime(now.year, now.month, 1);
    return anchorMonth.isBefore(nowMonth);
  }

  static int _windowMonths(Period period) => switch (period) {
        Period.day => 1,
        Period.week => kWeekWindowMonths,
        Period.month => kMonthWindowMonths,
      };

  static DateTime _shiftAnchorMonths(DateTime anchor, int months) =>
      DateTime(anchor.year, anchor.month + months, 1);

  /// Local midnight at the start of [date]'s civil day.
  static DateTime startOfDay(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  /// The last representable instant of [date]'s civil day (one millisecond
  /// before the next day's midnight) — used to arm the next-midnight timer.
  static DateTime endOfDay(DateTime date) =>
      DateTime(date.year, date.month, date.day + 1)
          .subtract(const Duration(milliseconds: 1));

  /// Local midnight of the Monday of [date]'s week.
  static DateTime startOfWeek(DateTime date) {
    final day = startOfDay(date);
    // DateTime.weekday: Monday=1 … Sunday=7. Step back by calendar component
    // so DST never shifts the result off the intended civil day.
    final diff = day.weekday - kFirstDayOfWeek;
    return DateTime(day.year, day.month, day.day - diff);
  }

  /// Local midnight of the Sunday that **ends** [date]'s week (Mon-first weeks).
  /// Stepped by calendar component (DST-safe), mirroring [startOfWeek].
  static DateTime endOfWeek(DateTime date) {
    final start = startOfWeek(date);
    return DateTime(start.year, start.month, start.day + 6);
  }

  /// Local midnight of the first day of [date]'s month.
  static DateTime startOfMonth(DateTime date) =>
      DateTime(date.year, date.month, 1);

  /// Every civil day in [range], inclusive, in ascending order — the chart
  /// axis (callers zero-fill days with no reading).
  ///
  /// **DST-safe:** days are stepped by **calendar component**
  /// (`DateTime(y, m, d + i)`), never by `Duration(days: 1)`. A spring-forward
  /// day is 23h and a fall-back day is 25h, so 24-hour arithmetic would skip or
  /// duplicate a date across those weeks; calendar stepping always yields
  /// exactly the inclusive day count with each civil date appearing once
  /// (TC-DATE-DST-001/002).
  static List<DateTime> daysIn(DateRange range) {
    final start = startOfDay(range.start);
    final end = startOfDay(range.endInclusive);
    final days = <DateTime>[];
    var i = 0;
    while (true) {
      final day = DateTime(start.year, start.month, start.day + i);
      if (day.isAfter(end)) break;
      days.add(day);
      i++;
    }
    return days;
  }

  /// The weekday-aligned **month grid** for [anchor]'s month — the cells a
  /// calendar widget renders, Monday-first ([kFirstDayOfWeek]). Leading blanks
  /// pad the first row back to its Monday and trailing blanks pad the last row
  /// forward to its Sunday, so the result length is always a multiple of 7
  /// (whole Mon–Sun rows).
  ///
  /// A blank cell ([MonthGridCell.isBlank]) has a `null` [MonthGridCell.date];
  /// a real day cell carries its civil [MonthGridCell.date]. **DST-safe** — like
  /// [daysIn], cells are stepped by calendar component, never `Duration`.
  ///
  /// Example: a month whose 1st is a **Sunday** (e.g. 2026-03) yields the
  /// maximum **6** leading blanks (Mon–Sat) before the 1st.
  static List<MonthGridCell> monthGridDays(DateTime anchor) {
    final monthStart = startOfMonth(anchor);
    // Day 0 of next month == last day of this month.
    final monthEnd = DateTime(anchor.year, anchor.month + 1, 0);
    final gridStart = startOfWeek(monthStart); // Monday on/before the 1st.
    final gridEnd = endOfWeek(monthEnd); // Sunday on/after the last day.

    final cells = <MonthGridCell>[];
    var i = 0;
    while (true) {
      final day = DateTime(gridStart.year, gridStart.month, gridStart.day + i);
      if (day.isAfter(gridEnd)) break;
      final inMonth =
          !day.isBefore(monthStart) && !day.isAfter(startOfDay(monthEnd));
      cells.add(inMonth ? MonthGridCell(day) : const MonthGridCell.blank());
      i++;
    }
    return cells;
  }

  /// Partitions [range] into the **whole Mon–Sun weeks** it covers, ascending.
  /// Each sub-range is exactly 7 civil days (Monday … Sunday). [range] is
  /// expected to already be week-aligned (as `forPeriod(Period.week, …)`
  /// produces); a non-aligned range snaps outward to whole weeks. DST-safe
  /// (calendar stepping).
  static List<DateRange> weeksIn(DateRange range) {
    final start = startOfWeek(range.start);
    final lastWeekStart = startOfWeek(range.endInclusive);
    final weeks = <DateRange>[];
    var weekIndex = 0;
    while (true) {
      // Step Mondays forward by 7 calendar days each (DST-safe).
      final weekStart =
          DateTime(start.year, start.month, start.day + weekIndex * 7);
      if (weekStart.isAfter(lastWeekStart)) break;
      final weekEnd =
          DateTime(weekStart.year, weekStart.month, weekStart.day + 6);
      weeks.add(DateRange(weekStart, weekEnd));
      weekIndex++;
    }
    return weeks;
  }

  /// Partitions [range] into the **calendar months** it covers, ascending. Each
  /// sub-range is `first … last day` of one month. Months are stepped by
  /// calendar component (no overflow at year boundaries).
  static List<DateRange> monthsIn(DateRange range) {
    final firstMonth = startOfMonth(range.start);
    final lastMonth = startOfMonth(range.endInclusive);
    final months = <DateRange>[];
    var i = 0;
    while (true) {
      final monthStart = DateTime(firstMonth.year, firstMonth.month + i, 1);
      if (monthStart.isAfter(lastMonth)) break;
      // Day 0 of the following month == this month's last day.
      final monthEnd = DateTime(monthStart.year, monthStart.month + 1, 0);
      months.add(DateRange(monthStart, monthEnd));
      i++;
    }
    return months;
  }

  @override
  List<Object?> get props => [start, endInclusive];
}

/// One cell of a [DateRange.monthGridDays] calendar grid: either a real civil
/// [date] or a **blank** padding cell (`date == null`) that fills a Mon–Sun row.
///
/// Framework-free value type the calendar widget consumes directly. [Equatable]
/// so two grids with the same cells compare equal (suppresses redundant
/// rebuilds).
class MonthGridCell extends Equatable {
  /// A real day cell for civil [date].
  const MonthGridCell(this.date);

  /// A blank padding cell (no day).
  const MonthGridCell.blank() : date = null;

  /// The civil date this cell represents, or `null` for a blank padding cell.
  final DateTime? date;

  /// True for a padding cell that fills out a Mon–Sun row.
  bool get isBlank => date == null;

  @override
  List<Object?> get props => [date];
}

/// One folded bucket of a per-day series over a [range] (a week or a month),
/// carrying the bucket's total [pages]. Produced by [foldByWeek] / [foldByMonth].
///
/// Framework-free value type. [Equatable] so an identical fold compares equal.
class PeriodBucket extends Equatable {
  const PeriodBucket(this.range, this.pages);

  /// The civil-date sub-range this bucket spans (a whole week or month).
  final DateRange range;

  /// Total pages read across every day in [range].
  final int pages;

  @override
  List<Object?> get props => [range, pages];
}
