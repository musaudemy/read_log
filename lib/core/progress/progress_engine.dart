import 'dart:math' as math;

/// The pure, framework-free heart of ReadLog.
///
/// Contains every reading-progress calculation as a static, deterministic
/// function. It has no Flutter or Drift dependency and no hidden
/// `DateTime.now()` — all "today" decisions take an injected instant — so it is
/// trivially unit-testable and reusable by both features (books write-path +
/// statistics) and the backup import recompute.
///
/// Invariants enforced here (single source of truth):
///  * The non-negative day-delta clamp exists in **exactly one place**
///    ([pagesReadForDay]) — see AC-NF5 / TC-NF-005.
///  * Progress is clamped to `[0, 1]` / `[0, 100]` with a divide-by-zero guard
///    for `totalPages <= 0`.
///  * "Legal page" is defined once by [isValidPage] and used by both the book
///    form and the progress-update cubits (no duplicated range checks).
abstract final class ProgressEngine {
  const ProgressEngine._();

  /// Pages read on a given day = the non-negative delta from the page already
  /// reached **before** today (the [baseline]) to today's latest [endPage].
  ///
  /// The baseline is the end page of the most recent reading entry dated before
  /// today, or the book's `startPage` if there is no prior entry — so the start
  /// position is never counted (AC-06), and a downward correction yields `0`
  /// rather than a negative (AC-13).
  ///
  /// This is the ONLY definition of the non-negative day-delta clamp (AC-NF5).
  static int pagesReadForDay({required int baseline, required int endPage}) =>
      math.max(0, endPage - baseline);

  /// Sum of per-book pages read — the headline "today's total" (AC-08) and the
  /// building block for any period total.
  static int dailyTotal(Iterable<int> perBookPagesRead) =>
      perBookPagesRead.fold(0, (sum, pages) => sum + pages);

  /// Reading progress as a fraction in `[0.0, 1.0]` (drives `ProgressBar`).
  ///
  /// Clamped at both ends; `totalPages <= 0` is guarded to `0.0` (no
  /// divide-by-zero), per resolved spec Q2.
  static double progressFraction(int currentPage, int totalPages) {
    if (totalPages <= 0) return 0.0;
    final fraction = currentPage / totalPages;
    if (fraction <= 0.0) return 0.0;
    if (fraction >= 1.0) return 1.0;
    return fraction;
  }

  /// Reading progress as an integer percent in `[0, 100]` (drives labels).
  ///
  /// Derived from [progressFraction] so the clamp + zero-guard live in one
  /// place; `totalPages <= 0` returns `0` regardless of [currentPage].
  static int progressPercent(int currentPage, int totalPages) =>
      (progressFraction(currentPage, totalPages) * 100).round();

  /// Whether a book is finished: `totalPages > 0 && currentPage >= totalPages`.
  ///
  /// `totalPages <= 0` returns `false` (such a book is invalid and blocked at
  /// the form, AC-01) — per resolved spec Q3.
  static bool isFinished(int currentPage, int totalPages) =>
      totalPages > 0 && currentPage >= totalPages;

  /// Whether [page] is a legal page for a book: `startPage <= page <=
  /// totalPages`. Single source of truth used by BOTH `BookFormCubit`
  /// (validating start page) and `ProgressUpdateCubit` (validating a new page).
  ///
  /// There is **no silent clamp** — an out-of-range page returns `false` so the
  /// caller can show an inline error (AC-05).
  static bool isValidPage(
    int page, {
    required int startPage,
    required int totalPages,
  }) =>
      page >= startPage && page <= totalPages;

  /// Length of the current reading streak: the number of consecutive days
  /// ending at [today] **if logged, else yesterday**, on which at least one
  /// entry exists.
  ///
  /// Semantics (resolved spec Q1 / TC-STREAK-001..007):
  ///  * If [today] is logged, the run is counted ending today.
  ///  * If [today] is *not yet* logged, the run is counted ending **yesterday**
  ///    — so the streak does not appear to drop to `0` every morning before you
  ///    read. It breaks only after a full empty day passes.
  ///
  /// Input [entryDates] need not be sorted or distinct, and may carry a
  /// time-of-day component — only the civil (year/month/day) part matters.
  /// Pure + clock-injected ⇒ deterministic.
  static int currentStreak(
    Iterable<DateTime> entryDates, {
    required DateTime today,
  }) {
    // Collapse to a set of distinct civil-date "day numbers" for O(1) lookup.
    final loggedDays = <int>{};
    for (final date in entryDates) {
      loggedDays.add(_dayNumber(date.year, date.month, date.day));
    }
    if (loggedDays.isEmpty) return 0;

    final todayNum = _dayNumber(today.year, today.month, today.day);

    // Anchor the run at today if logged, otherwise at yesterday.
    int cursor;
    if (loggedDays.contains(todayNum)) {
      cursor = todayNum;
    } else if (loggedDays.contains(todayNum - 1)) {
      cursor = todayNum - 1;
    } else {
      // Neither today nor yesterday logged ⇒ streak broken.
      return 0;
    }

    var streak = 0;
    while (loggedDays.contains(cursor)) {
      streak++;
      cursor--;
    }
    return streak;
  }

  /// A monotonic integer index for a civil date (proleptic-Gregorian day count
  /// via [DateTime.utc]). Consecutive civil dates always differ by exactly one,
  /// independent of local DST — so streak adjacency is exact.
  static int _dayNumber(int year, int month, int day) =>
      DateTime.utc(year, month, day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
}
