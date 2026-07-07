import 'package:equatable/equatable.dart';

import '../../../core/utils/date_range.dart';
import '../../../core/utils/result.dart';
import 'goal.dart';

/// Pages read on one civil day, for the chart series.
///
/// [Equatable] so two series with the same days/values compare equal — this
/// lets [StatisticsState] suppress an identical re-emit and avoid rebuilding
/// the chart (AC-NF3).
class DayPages extends Equatable {
  const DayPages(this.date, this.pages);

  /// Civil date (local midnight).
  final DateTime date;

  /// Pages read that day (zero-filled days included by the repository).
  final int pages;

  @override
  List<Object?> get props => [date, pages];
}

/// Pages read by one book within a period, for the per-book breakdown.
///
/// [Equatable] so an identical breakdown compares equal (see [DayPages]).
class BookPages extends Equatable {
  const BookPages(this.bookId, this.title, this.pages);

  final int bookId;
  final String title;
  final int pages;

  @override
  List<Object?> get props => [bookId, title, pages];
}

/// Pages read by one book on one civil day — the per-book-per-day rows the
/// Week view folds into stacked bars (owner request 2026-06-16). Carries the
/// book [title] for the legend / accessibility. [Equatable] so an identical
/// series compares equal.
class BookDayPages extends Equatable {
  const BookDayPages(this.bookId, this.title, this.date, this.pages);

  final int bookId;
  final String title;

  /// Civil date (local midnight).
  final DateTime date;
  final int pages;

  @override
  List<Object?> get props => [bookId, title, date, pages];
}

/// One civil day's reading total and its goal-achievement flag, for the
/// statistics calendar's per-cell marks (schema v8 — goals-and-analytics).
///
/// [met] is **tri-valued**:
///  * `null` ⇒ **no goal is set** → the calendar renders the page count with
///    NO mark (working assumption);
///  * `true`/`false` ⇒ a goal is set and this day did / did not reach it
///    (`GoalEngine.isMet(target, pages)`).
///
/// The "today is never ✗" tri-state (a not-yet-met *today* shows neutral, not a
/// miss) is a **presentation** concern layered on top of this data — the
/// derivation here is purely `pages` vs `target`. [Equatable] so an identical
/// per-day series compares equal (suppresses redundant cubit re-emits).
class GoalDayMark extends Equatable {
  const GoalDayMark(this.date, this.pages, this.met);

  /// Civil date (local midnight).
  final DateTime date;

  /// Pages read that day (zero-filled days included).
  final int pages;

  /// Whether the goal was met that day, or `null` if no goal is set.
  final bool? met;

  @override
  List<Object?> get props => [date, pages, met];
}

/// The statistics data contract consumed by the statistics cubits.
///
/// All queries are anchored on an **injected** `now`/`anchor` (no hidden
/// `DateTime.now()`). The today-total is a reactive `Stream` so the headline
/// updates live (AC-08/09). Aggregation SUMs come pre-computed from the DAO.
abstract interface class StatisticsRepository {
  /// Reactive total pages read **today** (the civil day of [now]) across all
  /// books — the app-bar headline. Emits on every relevant write.
  Stream<int> watchTodayTotal(DateTime now);

  /// One-shot total pages read across all books for [period] anchored at
  /// [anchor].
  Future<int> totalForPeriod(Period period, {required DateTime anchor});

  /// Per-day series for [period] anchored at [anchor], **zero-filled** across
  /// every civil day in the range (ascending) so charts render a continuous
  /// axis (AC-10).
  Future<List<DayPages>> seriesForPeriod(
    Period period, {
    required DateTime anchor,
  });

  /// Per-book breakdown for [period] anchored at [anchor], descending by pages,
  /// resolving each book's title (AC-11).
  Future<List<BookPages>> breakdownForPeriod(
    Period period, {
    required DateTime anchor,
  });

  /// Per-book-per-day reading for [period] anchored at [anchor] — the rows the
  /// Week view folds into per-week **stacked** bars. Only `(book, day)` pairs
  /// with reading appear (NOT zero-filled); each carries the book's title.
  Future<List<BookDayPages>> seriesByBookForPeriod(
    Period period, {
    required DateTime anchor,
  });

  /// The current reading streak as of [now] — consecutive logged days ending
  /// today (if logged) else yesterday (AC-20).
  Future<int> currentStreak(DateTime now);

  /// Reactive variant of [currentStreak] so the chip updates live on writes.
  Stream<int> watchCurrentStreak(DateTime now);

  // ---- Reading goal (schema v8 — goals-and-analytics) -----------------------

  /// Reactive **daily** reading [Goal] (`null` until one is set; re-emits on
  /// every [setDailyGoal]/[clearDailyGoal]). The goal cubit + calendar watch it.
  Stream<Goal?> watchDailyGoal();

  /// Sets (or replaces) the daily goal to [targetPages]. Validates
  /// `targetPages >= 1` → a [ValidationFailure] otherwise, with **no** write
  /// (mirroring the old `Habit.isValidShape` form-rule — Eng S5). Upserts the
  /// single `Goals(period: 'daily')` row on success.
  Future<Result<void>> setDailyGoal(int targetPages);

  /// Clears the daily goal (deletes the `Goals(period: 'daily')` row).
  /// Idempotent — clearing when none is set succeeds with no row touched.
  Future<Result<void>> clearDailyGoal();

  /// Per-day goal-achievement marks for [period] anchored at [anchor], one
  /// [GoalDayMark] per civil day in the range (zero-filled, ascending). Reuses
  /// `sumByDateInRange` + `zeroFillByDate` for the page totals and
  /// `GoalEngine.isMet` for the flag. When no goal is set, every mark's `met` is
  /// `null` (the calendar renders counts with no marks); the page counts are
  /// always present.
  Future<List<GoalDayMark>> goalMetByDate(
    Period period, {
    required DateTime anchor,
  });
}
