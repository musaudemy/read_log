// Canonical habit fixtures for the habit cubit + widget specs (test-specs §1.6).
// Realistic data, no foo/bar. The fixed "today" anchor matches the spec.
import 'package:read_log/core/database/daos/reading_entry_dao.dart';
import 'package:read_log/core/utils/date_x.dart';
import 'package:read_log/features/habits/domain/habit.dart';
import 'package:read_log/features/habits/domain/habit_day.dart';

/// The default injected "today": Monday 2026-06-15, 09:00 local.
final DateTime kAnchorToday = DateTime(2026, 6, 15, 9);

/// "Read every day" — yes/no, no target.
Habit habitReadToday({int id = 1, DateTime? createdAt, DateTime? archivedAt}) =>
    Habit(
      id: id,
      name: 'Read every day',
      type: HabitType.yesno,
      createdAt: createdAt ?? DateTime(2026, 1, 1),
      archivedAt: archivedAt,
    );

/// "Read 50 pages a day" — count, target 50.
Habit habitFiftyADay({int id = 2, DateTime? createdAt, DateTime? archivedAt}) =>
    Habit(
      id: id,
      name: 'Read 50 pages a day',
      type: HabitType.count,
      targetPages: 50,
      createdAt: createdAt ?? DateTime(2026, 1, 1),
      archivedAt: archivedAt,
    );

/// A `(isoDate, pages)` per-day total row for the shared totals stream.
DatePagesRow dayTotal(DateTime date, int pages) =>
    DatePagesRow(civilDate(date), pages);

/// A civil date `daysAgo` before [kAnchorToday] (0 = today).
DateTime daysBeforeAnchor(int daysAgo) => DateTime(
      kAnchorToday.year,
      kAnchorToday.month,
      kAnchorToday.day - daysAgo,
    );

/// Builds a simple ascending grid for the detail-cubit specs: [days] cells
/// ending today, with `met` true on the dates in [metDays] (civil-compared).
List<HabitDay> gridEndingToday(int days, {Set<int> metDaysAgo = const {}}) {
  return [
    for (var i = days - 1; i >= 0; i--)
      HabitDay(
        daysBeforeAnchor(i),
        met: metDaysAgo.contains(i),
        isToday: i == 0,
      ),
  ];
}
