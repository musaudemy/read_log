import 'habit.dart';

/// The pure, framework-free heart of the **habits** feature.
///
/// It defines the *single* "met" rule and the longest-run streak — and nothing
/// else. Like `ProgressEngine`, it has no Flutter/Drift dependency and no hidden
/// `DateTime.now()`, so it is trivially unit-testable and reused by both the
/// repository read-paths and (future) the backup recompute.
///
/// Deliberate non-goals (single-source-of-truth, Eng Q-1 / ACH-NF2):
///  * It does **not** redefine the *current* streak — callers reuse
///    `ProgressEngine.currentStreak(metDates, today: …)`. Duplicating that here
///    is the documented anti-pattern.
///  * It does **not** clamp day deltas — that single non-negative clamp lives
///    in `ProgressEngine.pagesReadForDay`.
abstract final class HabitEngine {
  const HabitEngine._();

  /// **THE** definition of whether a habit is "met" on a day, given that day's
  /// total pages read across all books ([dayTotalPages]):
  ///
  ///  * [HabitType.yesno] → `dayTotalPages > 0` ("read anything today").
  ///  * [HabitType.count] → `dayTotalPages >= targetPages`.
  ///
  /// For a `count` habit [targetPages] is **non-null** — the form and the
  /// repository guarantee a target `>= 1` (see `Habit.isValidShape`). Reaching
  /// here with a null target on a `count` habit is a *programming error*, not
  /// "always met": this asserts/throws rather than silently passing, so the bug
  /// surfaces instead of corrupting every grid cell to ✓.
  static bool isMet(HabitType type, int? targetPages, int dayTotalPages) {
    switch (type) {
      case HabitType.yesno:
        // Target is irrelevant for yes/no — any positive total is met.
        return dayTotalPages > 0;
      case HabitType.count:
        final target = ArgumentError.checkNotNull(targetPages, 'targetPages');
        return dayTotalPages >= target;
    }
  }

  /// The **longest run of consecutive civil days** among [metDates] — the
  /// habit's best streak (independent of "today", unlike the current streak).
  ///
  /// [metDates] are the days where [isMet] was true (the grid's ✓ days), in any
  /// order and at any time-of-day; only the civil (year/month/day) part matters
  /// and duplicate days collapse. Adjacency uses a DST-safe civil day-number
  /// (consecutive dates always differ by exactly one), so a spring-forward or
  /// fall-back week never breaks or pads a run. Empty ⇒ `0`.
  static int bestStreak(Iterable<DateTime> metDates) {
    // Distinct civil-date "day numbers", sorted ascending.
    final days = <int>{};
    for (final date in metDates) {
      days.add(_dayNumber(date.year, date.month, date.day));
    }
    if (days.isEmpty) return 0;

    final sorted = days.toList()..sort();
    var best = 1;
    var run = 1;
    for (var i = 1; i < sorted.length; i++) {
      if (sorted[i] == sorted[i - 1] + 1) {
        run++;
        if (run > best) best = run;
      } else {
        run = 1;
      }
    }
    return best;
  }

  /// A monotonic integer index for a civil date (proleptic-Gregorian day count
  /// via [DateTime.utc]). Consecutive civil dates always differ by exactly one,
  /// independent of local DST — so run adjacency is exact. (Mirrors the private
  /// helper in `ProgressEngine`; kept local to keep the engines decoupled and
  /// each independently pure.)
  static int _dayNumber(int year, int month, int day) =>
      DateTime.utc(year, month, day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
}
