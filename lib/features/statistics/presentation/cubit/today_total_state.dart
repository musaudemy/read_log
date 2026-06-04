part of 'today_total_cubit.dart';

/// State for [TodayTotalCubit]. Sealed so the app-bar can exhaustively switch.
/// All variants are [Equatable] (AC-NF3) so an identical re-emit (the same
/// total) does not rebuild the headline.
sealed class TodayTotalState extends Equatable {
  const TodayTotalState();

  /// Initial state before the first stream value arrives. Const factory so it
  /// reads as one of the union variants alongside [loaded].
  const factory TodayTotalState.loading() = TodayTotalLoading;

  /// Loaded with today's [total] pages read across all books.
  const factory TodayTotalState.loaded(int total) = TodayTotalLoaded;

  @override
  List<Object?> get props => [];
}

/// Awaiting the first total from the today-total stream.
final class TodayTotalLoading extends TodayTotalState {
  const TodayTotalLoading();
}

/// Today's total is known. [total] is always `>= 0` (the repo/engine clamp
/// guarantees no negative day-deltas, AC-13).
final class TodayTotalLoaded extends TodayTotalState {
  const TodayTotalLoaded(this.total);

  /// Total pages read today across all books (the app-bar headline).
  final int total;

  @override
  List<Object?> get props => [total];
}
