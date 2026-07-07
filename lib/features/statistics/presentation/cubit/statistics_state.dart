part of 'statistics_cubit.dart';

// `StackedBucket` (the Week view's per-book stacked rows) is imported by the
// cubit library from `../../domain/stacked_bucket.dart`.

/// State for [StatisticsCubit]. Sealed so the screen can exhaustively switch.
/// All variants are [Equatable] (AC-NF3) so an identical re-query (same
/// numbers) does not rebuild the charts.
sealed class StatisticsState extends Equatable {
  const StatisticsState();

  @override
  List<Object?> get props => [];
}

/// Initial state while the first query for the default period is in flight.
final class StatisticsLoading extends StatisticsState {
  const StatisticsLoading();
}

/// The statistics for the selected [period] at the navigable [anchor] are
/// loaded.
///
/// Carries everything the screen renders from one consistent snapshot. The
/// two-axis analytics refactor (goals-and-analytics) adds a user-navigable
/// [anchor] alongside [period] and three **folded views** of the window's
/// per-day series:
///
///  * [monthGrid] — the weekday-aligned month grid for the Day view
///    (`DateRange.monthGridDays`), one cell per Mon–Sun grid slot.
///  * [weekRows]  — whole-week buckets for the Week view (`foldByWeek`).
///  * [monthRows] — calendar-month buckets for the Month view (`foldByMonth`).
///
/// The zero-filled [series] + [total] + [breakdown] + [streak] are carried in
/// the same snapshot: the Day calendar looks up its per-cell page counts from
/// [series], the [total] feeds the calendar header / window total, and the
/// [breakdown] feeds the retained per-book list. [canGoNext] reflects the
/// D-FUTURE clamp (false ⇒ the window already reaches the present period, so
/// `next()` is disabled). Every page/total value is `>= 0` (the engine clamp —
/// AC-13).
final class StatisticsLoaded extends StatisticsState {
  const StatisticsLoaded({
    required this.period,
    required this.series,
    required this.total,
    required this.breakdown,
    required this.streak,
    this.anchor,
    this.today,
    this.monthGrid = const [],
    this.weekRows = const [],
    this.weekStacks = const [],
    this.monthRows = const [],
    this.metByDate,
    this.canGoNext = false,
  });

  /// The period the user is viewing (Day / Week / Month).
  final Period period;

  /// The navigable anchor of the current window (defaults to "now"; moved by
  /// `prev()`/`next()`). All windows for this app end on the anchor's month.
  final DateTime? anchor;

  /// The civil day "today" currently resolves to (re-derived on a midnight
  /// rollover). Threaded to the Day calendar so it can mark today distinctly and
  /// blank out future days (no `0` ahead of today). `null` only in legacy/test
  /// states that don't set it.
  final DateTime? today;

  /// Per-day pages, **zero-filled** across every civil day in the window's
  /// range (ascending) — the legacy chart's bars (AC-10). Retained in Stage 2a.
  final List<DayPages> series;

  /// The weekday-aligned month grid for the Day view (Mon-first), one cell per
  /// slot incl. leading/trailing blanks. Empty until populated by the cubit.
  final List<MonthGridCell> monthGrid;

  /// Whole-week buckets for the Week view (chronological). Each row carries its
  /// Mon–Sun span + total pages. Empty until populated.
  final List<PeriodBucket> weekRows;

  /// Per-book **stacked** week buckets for the Week view (chronological) — each
  /// week's bar split into one colored segment per book by pages read (owner
  /// request 2026-06-16). Empty until populated.
  final List<StackedBucket> weekStacks;

  /// Calendar-month buckets for the Month view (chronological, 12 of them for a
  /// full window). Each row carries its month span + total pages. Empty until
  /// populated.
  final List<PeriodBucket> monthRows;

  /// Total pages read across all books in the window.
  final int total;

  /// Per-book pages in the window, descending by pages (AC-11).
  final List<BookPages> breakdown;

  /// The current reading streak as of "today" (AC-20).
  final int streak;

  /// The Day calendar's per-day goal-met lookup (ISO `yyyy-MM-dd` → tri-state),
  /// or `null` when **no goal is set** (the calendar then renders counts with no
  /// marks — TC-G-MARK-002). Per-day: `true` met / `false` past-miss / `null`
  /// today-or-later not-yet-met (neutral, never ✗ — D-GOAL-MET). Passed straight
  /// to `MonthCalendarView.metByDate`; the widget does NO `isMet` math itself.
  final Map<String, bool?>? metByDate;

  /// Whether paging **forward** is allowed (false ⇒ already at the present
  /// window; `next()` is clamped — D-FUTURE).
  final bool canGoNext;

  /// True when the window has no reading at all — drives `EmptyState.stats`.
  /// (`series` is always full of zero-filled days, so emptiness is judged by
  /// the [total], not the series length.)
  bool get isEmpty => total == 0;

  @override
  List<Object?> get props => [
        period,
        anchor,
        today,
        series,
        monthGrid,
        weekRows,
        weekStacks,
        monthRows,
        total,
        breakdown,
        streak,
        metByDate,
        canGoNext,
      ];
}

/// A query-failed state shown instead of crashing.
final class StatisticsError extends StatisticsState {
  const StatisticsError(this.message);

  /// A friendly, user-facing message.
  final String message;

  @override
  List<Object?> get props => [message];
}
