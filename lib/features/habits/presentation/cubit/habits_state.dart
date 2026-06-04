part of 'habits_cubit.dart';

/// One row of the Habits tab: a [habit] with its recently-derived ✓/✗ [recent]
/// run (newest→oldest, today never ✗), the current [streak], and — for a `count`
/// habit whose today is not yet met — how many [pagesToGoToday] remain.
///
/// All of this is computed once in the cubit from the single shared per-day
/// totals subscription (P-1), so the widget renders without any business math:
/// it reads [recent]/[streak]/[pagesToGoToday]/[todayMet] straight off this row.
///
/// [Equatable] so an unchanged row compares equal and suppresses needless
/// rebuilds when an unrelated row in the list changes.
class HabitListItem extends Equatable {
  const HabitListItem({
    required this.habit,
    required this.recent,
    required this.streak,
    required this.todayMet,
    required this.pagesToGoToday,
  });

  /// The habit this row represents.
  final Habit habit;

  /// The recent ✓/✗ cells **newest→oldest** (today first), already carrying the
  /// tri-state today flag via [HabitDay.isToday] (today-not-yet-met → neutral).
  final List<HabitDay> recent;

  /// Current streak (consecutive met-days ending today, else yesterday).
  final int streak;

  /// Whether the habit is met **today** — the same boolean the today cell and
  /// the streak derive from (they can never disagree).
  final bool todayMet;

  /// For a `count` habit not yet met today, the pages still needed to hit the
  /// target; `0` when already met or for a yes/no habit (its nudge is "read
  /// anything today", not a page count).
  final int pagesToGoToday;

  @override
  List<Object?> get props => [habit, recent, streak, todayMet, pagesToGoToday];
}

/// State for [HabitsCubit]. Sealed so the page can switch exhaustively; every
/// variant is [Equatable] (AC-NF3) so an identical re-derive does not rebuild.
sealed class HabitsState extends Equatable {
  const HabitsState();

  @override
  List<Object?> get props => [];
}

/// Initial state while the first habit list + per-day totals arrive.
final class HabitsLoading extends HabitsState {
  const HabitsLoading();
}

/// The active habits, each rendered as a [HabitListItem].
final class HabitsLoaded extends HabitsState {
  const HabitsLoaded(this.items);

  /// One row per active habit, in `sortOrder`.
  final List<HabitListItem> items;

  /// True when there are no active habits → the first-run empty state.
  bool get isEmpty => items.isEmpty;

  @override
  List<Object?> get props => [items];
}

/// A friendly error state shown instead of crashing when a source stream fails.
final class HabitsError extends HabitsState {
  const HabitsError(this.message);

  /// A short, user-facing message.
  final String message;

  @override
  List<Object?> get props => [message];
}
