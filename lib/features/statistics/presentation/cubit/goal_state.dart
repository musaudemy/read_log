part of 'goal_cubit.dart';

/// State for [GoalCubit] — the goal setup sheet. Sealed so the sheet can
/// exhaustively switch. All variants are [Equatable] (AC-NF3) so an identical
/// re-emit (same goal) is suppressed.
sealed class GoalState extends Equatable {
  const GoalState();

  @override
  List<Object?> get props => [];
}

/// Initial state while the first goal value is in flight.
final class GoalLoading extends GoalState {
  const GoalLoading();
}

/// The persisted daily [goal] is loaded — `null` when no goal is set.
final class GoalLoaded extends GoalState {
  const GoalLoaded(this.goal);

  /// The persisted daily goal, or `null` if none is set.
  final Goal? goal;

  /// The currently-set daily target, or `null` when no goal is set (a sugar for
  /// the sheet's initial field value).
  int? get targetPages => goal?.targetPages;

  @override
  List<Object?> get props => [goal];
}

/// A transient error from a failed set/clear (e.g. the `targetPages >= 1`
/// validation surfaced from the repo's [ValidationFailure]). The sheet shows the
/// [message] inline and stays open; the next stream emission returns the cubit
/// to [GoalLoaded].
final class GoalEditError extends GoalState {
  const GoalEditError(this.message);

  /// A friendly, user-facing message.
  final String message;

  @override
  List<Object?> get props => [message];
}
