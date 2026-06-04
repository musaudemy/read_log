part of 'statistics_cubit.dart';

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

/// The statistics for the selected [period] are loaded.
///
/// Carries everything the screen renders from one consistent snapshot: the
/// zero-filled [series] (so the chart axis is continuous, AC-10), the [total]
/// for the period, the per-book [breakdown] (descending, AC-11), and the
/// current [streak] (AC-20). [total], every series value, and every breakdown
/// value are `>= 0` — the engine clamp guarantees no negative bars (AC-13).
final class StatisticsLoaded extends StatisticsState {
  const StatisticsLoaded({
    required this.period,
    required this.series,
    required this.total,
    required this.breakdown,
    required this.streak,
  });

  /// The period the user is viewing (Day / Week / Month).
  final Period period;

  /// Per-day pages, **zero-filled** across every civil day in the period's
  /// range (ascending) — the chart's bars (AC-10).
  final List<DayPages> series;

  /// Total pages read across all books in the period.
  final int total;

  /// Per-book pages in the period, descending by pages (AC-11).
  final List<BookPages> breakdown;

  /// The current reading streak as of "today" (AC-20).
  final int streak;

  /// True when the period has no reading at all — drives `EmptyState.stats`.
  /// (`series` is always full of zero-filled days, so emptiness is judged by
  /// the [total], not the series length.)
  bool get isEmpty => total == 0;

  @override
  List<Object?> get props => [period, series, total, breakdown, streak];
}

/// A query-failed state shown instead of crashing.
final class StatisticsError extends StatisticsState {
  const StatisticsError(this.message);

  /// A friendly, user-facing message.
  final String message;

  @override
  List<Object?> get props => [message];
}
