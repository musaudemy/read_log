import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/utils/date_range.dart';
import '../../../../core/utils/result.dart';
import '../../../statistics/presentation/cubit/today_total_cubit.dart';
import '../../domain/habit.dart';
import '../../domain/habit_day.dart';
import '../../domain/habit_repository.dart';

part 'habit_detail_state.dart';

/// Drives the habit-detail screen: the expandable ✓/✗ history grid + the
/// current and best streak, plus the archive / un-archive / delete actions.
///
/// It watches three reactive sources and merges them into one [HabitDetailLoaded]
/// snapshot:
///  * `watchHabit(id)` — so an edit/archive reflects live, and a delete flips
///    the state to [HabitDetailGone] (the page pops);
///  * `watchHistory(habit, range)` — the grid for the **selected** window
///    (default **3 weeks / 21 days**, expandable to 6w/12w, capped at 12w);
///  * `watchCurrentStreak(habit)` — the current streak (re-emits on writes).
///
/// `bestStreak` is a one-shot future refreshed on every history tick (it can
/// only change when the history changes). Changing the range re-subscribes the
/// history stream for the new window (TC-HBLOC-DETAIL-002/003).
///
/// **Midnight rollover (CEO E-3):** "today" is the injected [clock]'s civil day;
/// the cubit re-anchors on `AppLifecycleState.resumed` **and** the shared
/// next-midnight [MidnightScheduler] seam (the same mechanism `TodayTotalCubit`
/// uses — not a duplicated Timer), re-subscribing history so the grid + streak
/// roll at midnight.
class HabitDetailCubit extends Cubit<HabitDetailState>
    with WidgetsBindingObserver {
  HabitDetailCubit(
    this._repository,
    this._habit, {
    DateTime Function() clock = DateTime.now,
    MidnightScheduler scheduler = scheduleWithRealTimer,
    HabitRange initialRange = HabitRange.threeWeeks,
    bool observeLifecycle = true,
  })  : _clock = clock,
        _scheduler = scheduler,
        _range = initialRange,
        super(const HabitDetailLoading()) {
    if (observeLifecycle) {
      WidgetsBinding.instance.addObserver(this);
      _observingLifecycle = true;
    }
    _subscribeHabit();
    _resubscribeHistory();
  }

  final HabitRepository _repository;
  final DateTime Function() _clock;
  final MidnightScheduler _scheduler;

  /// The habit being shown. Seeded from the constructor and refreshed by
  /// `watchHabit` so edits/archive reflect live.
  Habit _habit;

  HabitRange _range;

  StreamSubscription<Habit?>? _habitSub;
  StreamSubscription<List<HabitDay>>? _historySub;
  StreamSubscription<int>? _streakSub;
  TimerHandle? _midnightTimer;
  bool _observingLifecycle = false;

  /// Latest values from each source, merged on every emission.
  List<HabitDay>? _grid;
  int _currentStreak = 0;
  int _bestStreak = 0;

  /// The civil day the history window is anchored on (rollover detection).
  DateTime? _windowDay;

  /// Monotonic guard so a stale `bestStreak` await can't clobber a newer one.
  int _generation = 0;

  /// The habit id this cubit is bound to.
  int get habitId => _habit.id;

  /// The currently selected window.
  HabitRange get range => _range;

  /// Whether the habit is archived (drives the archive/un-archive action label).
  bool get isArchived => _habit.isArchived;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _maybeRollOver();
  }

  void _maybeRollOver() {
    final today = DateRange.startOfDay(_clock());
    if (_windowDay == null || today != _windowDay) _resubscribeHistory();
  }

  // ---- Range control --------------------------------------------------------

  /// Selects a specific window and re-queries the grid (a no-op if unchanged).
  void setRange(HabitRange range) {
    if (range == _range) return;
    _range = range;
    _resubscribeHistory();
  }

  /// Expands to the next wider window (3w→6w→12w); a no-op at the 12w cap.
  void expandRange() {
    final next = _range.wider;
    if (next != null) setRange(next);
  }

  // ---- Subscriptions --------------------------------------------------------

  void _subscribeHabit() {
    _habitSub = _repository.watchHabit(_habit.id).listen(
      (habit) {
        if (habit == null) {
          emit(const HabitDetailGone());
          return;
        }
        final wasArchived = _habit.isArchived;
        _habit = habit;
        // Archiving/un-archiving changes the bounded window → re-subscribe.
        if (wasArchived != habit.isArchived) {
          _resubscribeHistory();
        } else {
          _emit();
        }
      },
      onError: (Object _, StackTrace __) {/* keep last good state */},
    );
  }

  /// (Re)subscribes the history + streak for the current range/day and arms the
  /// next-midnight timer. Cancel-before-resubscribe so nothing stacks.
  void _resubscribeHistory() {
    final generation = ++_generation;
    final today = DateRange.startOfDay(_clock());
    _windowDay = today;
    final start =
        DateTime(today.year, today.month, today.day - (_range.days - 1));
    final range = DateRange(start, today);

    _historySub?.cancel();
    _historySub = _repository.watchHistory(_habit, range).listen(
      (grid) {
        _grid = grid;
        _refreshBest(generation);
        _emit();
      },
      onError: (Object _, StackTrace __) {/* keep last good state */},
    );

    _streakSub?.cancel();
    _streakSub = _repository.watchCurrentStreak(_habit).listen(
      (streak) {
        _currentStreak = streak;
        _emit();
      },
      onError: (Object _, StackTrace __) {/* keep last good state */},
    );

    _armMidnightTimer(today);
  }

  Future<void> _refreshBest(int generation) async {
    final best = await _repository.bestStreak(_habit);
    if (generation != _generation || isClosed) return;
    _bestStreak = best;
    _emit();
  }

  void _armMidnightTimer(DateTime today) {
    _midnightTimer?.cancel();
    final nextMidnight = DateTime(today.year, today.month, today.day + 1);
    _midnightTimer = _scheduler(nextMidnight, _resubscribeHistory);
  }

  void _emit() {
    final grid = _grid;
    if (grid == null) return;
    emit(
      HabitDetailLoaded(
        habit: _habit,
        range: _range,
        grid: grid,
        currentStreak: _currentStreak,
        bestStreak: _bestStreak,
      ),
    );
  }

  // ---- Actions (delegated to the repo; UI confirms first) -------------------

  /// Soft-archives the habit at the injected clock's instant.
  Future<Result<void>> archive() =>
      _repository.archiveHabit(_habit.id, at: _clock());

  /// Restores an archived habit to the active list.
  Future<Result<void>> unarchive() => _repository.unarchiveHabit(_habit.id);

  /// Permanently deletes the habit (the page pops on the resulting `Gone`).
  Future<Result<void>> delete() => _repository.deleteHabit(_habit.id);

  @override
  Future<void> close() async {
    if (_observingLifecycle) {
      WidgetsBinding.instance.removeObserver(this);
    }
    _midnightTimer?.cancel();
    await _habitSub?.cancel();
    await _historySub?.cancel();
    await _streakSub?.cancel();
    return super.close();
  }
}
