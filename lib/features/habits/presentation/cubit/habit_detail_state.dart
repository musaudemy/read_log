part of 'habit_detail_cubit.dart';

/// The selectable history windows on the detail grid: 3 / 6 / 12 weeks, capped
/// at 12 (the parent decision). 3 weeks (21 days) is the default.
enum HabitRange {
  threeWeeks(3),
  sixWeeks(6),
  twelveWeeks(12);

  const HabitRange(this.weeks);

  /// Number of weeks this range spans.
  final int weeks;

  /// Days in this range (`weeks * 7`).
  int get days => weeks * 7;

  /// The next wider range, or `null` if already at the 12-week cap.
  HabitRange? get wider => switch (this) {
        HabitRange.threeWeeks => HabitRange.sixWeeks,
        HabitRange.sixWeeks => HabitRange.twelveWeeks,
        HabitRange.twelveWeeks => null,
      };
}

/// State for [HabitDetailCubit]. Sealed for exhaustive switching; [Equatable].
sealed class HabitDetailState extends Equatable {
  const HabitDetailState();

  @override
  List<Object?> get props => [];
}

/// Initial state while the first history + streak arrive.
final class HabitDetailLoading extends HabitDetailState {
  const HabitDetailLoading();
}

/// The loaded detail snapshot for the current [range].
final class HabitDetailLoaded extends HabitDetailState {
  const HabitDetailLoaded({
    required this.habit,
    required this.range,
    required this.grid,
    required this.currentStreak,
    required this.bestStreak,
  });

  /// The habit being shown (refreshed reactively so an edit reflects live).
  final Habit habit;

  /// The currently selected window (3w/6w/12w).
  final HabitRange range;

  /// The weekday-aligned ✓/✗ days for [range], ascending (zero-filled, today
  /// flagged so a not-yet-met today renders neutral).
  final List<HabitDay> grid;

  /// Consecutive met-days ending today (else yesterday).
  final int currentStreak;

  /// Longest consecutive met-day run over the habit's history.
  final int bestStreak;

  @override
  List<Object?> get props => [habit, range, grid, currentStreak, bestStreak];
}

/// The habit no longer exists (deleted while open) — the page pops.
final class HabitDetailGone extends HabitDetailState {
  const HabitDetailGone();
}
