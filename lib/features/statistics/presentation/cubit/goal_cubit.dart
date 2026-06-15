import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/utils/failures.dart';
import '../../../../core/utils/result.dart';
import '../../domain/goal.dart';
import '../../domain/statistics_repository.dart';

part 'goal_state.dart';

/// Drives the **goal setup** sheet (goals-and-analytics Stage 3).
///
/// Watches the single reactive daily-goal stream (`watchDailyGoal()`) so the
/// sheet always reflects the persisted goal: `null` (no goal) → a target, and
/// back to `null` on clear. [setGoal]/[clearGoal] delegate to the **existing**
/// `StatisticsRepository` goal methods (folded in, not a separate
/// `GoalRepository` — CEO S2); the `targetPages >= 1` validation lives there and
/// is surfaced as a [GoalEditError] **without** ever emitting a `GoalLoaded`
/// with a `< 1` target (TC-G-GOALCUBIT-003).
///
/// Distinct from [StatisticsCubit] (which ALSO watches the goal to drive the
/// calendar marks): this cubit is the small per-sheet write/watch surface, kept
/// separate so the sheet can be opened over a fresh instance. All states are
/// [Equatable] so an identical re-emit is suppressed. Registered as a get_it
/// **factory** (fresh per sheet).
class GoalCubit extends Cubit<GoalState> {
  GoalCubit(this._repository) : super(const GoalLoading()) {
    _subscribe();
  }

  final StatisticsRepository _repository;
  StreamSubscription<Goal?>? _sub;

  void _subscribe() {
    _sub = _repository.watchDailyGoal().listen(
          (goal) => emit(GoalLoaded(goal)),
          onError: (Object _, StackTrace __) =>
              emit(const GoalEditError('Could not load your goal.')),
        );
  }

  /// Sets (or replaces) the daily goal to [targetPages] and **returns** the
  /// repo's [Result] so the caller can branch on the actual outcome of *this*
  /// call. On a repo [ValidationFailure] (`< 1`) it also emits a [GoalEditError]
  /// carrying the message and writes nothing; on success nothing is emitted
  /// synchronously — the reactive stream re-emits the new [GoalLoaded] later.
  /// (The form also guards `< 1` so this is defence in depth.)
  ///
  /// The sheet must decide pop/error from the **returned** result, not from
  /// `state` after the await: on success the cubit stays in its prior state
  /// (e.g. a stale [GoalEditError] from a previous failed attempt) until the
  /// async stream catches up, so post-await `state` would be misleading.
  Future<Result<void>> setGoal(int targetPages) async {
    final result = await _repository.setDailyGoal(targetPages);
    if (result.isFailure) {
      emit(GoalEditError(result.failureOrNull!.message));
    }
    return result;
  }

  /// Clears the daily goal (deletes the row) and **returns** the repo's
  /// [Result]. On success the reactive stream re-emits `GoalLoaded(null)`; a
  /// failure also surfaces as a [GoalEditError]. Like [setGoal], the caller
  /// branches on the returned result, not on post-await `state`.
  Future<Result<void>> clearGoal() async {
    final result = await _repository.clearDailyGoal();
    if (result.isFailure) {
      emit(GoalEditError(result.failureOrNull!.message));
    }
    return result;
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
