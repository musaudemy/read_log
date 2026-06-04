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

  /// The inclusive civil-date range for [period], anchored on [anchor]
  /// (an injected "today" — never a hidden `DateTime.now()`):
  ///
  ///  * [Period.day]   → rolling **last 7 days** ending on [anchor]
  ///    (`anchor - 6 … anchor`), per resolved spec Q4.
  ///  * [Period.week]  → Monday … Sunday of the week containing [anchor].
  ///  * [Period.month] → first … last day of [anchor]'s month.
  static DateRange forPeriod(Period period, {required DateTime anchor}) {
    switch (period) {
      case Period.day:
        final end = startOfDay(anchor);
        final start = DateTime(end.year, end.month, end.day - 6);
        return DateRange(start, end);
      case Period.week:
        final start = startOfWeek(anchor);
        final end = DateTime(start.year, start.month, start.day + 6);
        return DateRange(start, end);
      case Period.month:
        final start = startOfMonth(anchor);
        // Day 0 of next month == last day of this month (no overflow).
        final end = DateTime(anchor.year, anchor.month + 1, 0);
        return DateRange(start, end);
    }
  }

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

  @override
  List<Object?> get props => [start, endInclusive];
}
