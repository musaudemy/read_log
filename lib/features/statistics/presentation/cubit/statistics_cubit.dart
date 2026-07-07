import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/utils/date_range.dart';
import '../../../../core/utils/date_x.dart';
import '../../../../core/utils/zero_fill.dart';
import '../../domain/goal.dart';
import '../../domain/goal_engine.dart';
import '../../domain/stacked_bucket.dart';
import '../../domain/statistics_repository.dart';
import 'today_total_cubit.dart';

part 'statistics_state.dart';

/// Drives the Statistics / Tracking screen over **two reactive axes**: the
/// selected [Period] and a user-navigable [anchor] (goals-and-analytics).
///
/// The injected [clock] is the present "now" used to (a) default the anchor and
/// (b) clamp forward navigation at the present period (D-FUTURE) — there is no
/// hidden `DateTime.now()`. For the current `(period, anchor)` window it
/// produces, in one [StatisticsLoaded] snapshot: the window [total]; the
/// zero-filled per-day [series] (the source the Day calendar looks up per-cell
/// page counts from); the three **folded views** the UI consumes — the month
/// [monthGrid] (Day), week [weekRows] (Week), month [monthRows] (Month); the
/// per-book [breakdown]; the current [streak]; and the [canGoNext] clamp flag.
///
/// **Liveness:** the cubit subscribes to **two** reactive sources — the streak
/// stream (`watchCurrentStreak`, fires on every entry write) and the daily-goal
/// stream (`watchDailyGoal`, fires on every set/clear — goals-and-analytics
/// Stage 3). Each emission is a "data changed" tick that re-queries the
/// **currently anchored** window — so a write to a non-current month the user
/// has paged back to still updates live (TC-G-CUBIT-008), and setting/clearing
/// the goal makes the calendar marks appear/disappear live (TC-G-MARK-001/002).
/// [setPeriod] and [prev]/[next] re-subscribe/re-query.
///
/// **Midnight rollover (AC-G8):** the cubit re-anchors "today" — re-deriving the
/// tri-state marks + the streak for the new civil day — on `resumed` AND on a
/// timer armed to the **next local midnight**, reusing the SHARED
/// [MidnightScheduler] seam (the same one [TodayTotalCubit] uses); it never arms
/// a bespoke `Timer` (TC-G-ROLL-001).
///
/// **Stale-fold guard:** a monotonic [_generation] bumps on **every** axis
/// change — `setPeriod` AND `prev`/`next` — and every late `await` is discarded
/// unless its generation is still current, so rapid navigation can never let a
/// stale fold clobber the latest window (AC-NF / TC-G-CUBIT-004/005).
///
/// All state is [Equatable] (AC-NF3), so an identical re-query (same numbers)
/// does not rebuild. Registered as a get_it **factory** (per-route).
class StatisticsCubit extends Cubit<StatisticsState>
    with WidgetsBindingObserver {
  StatisticsCubit(
    this._repository, {
    DateTime Function() clock = DateTime.now,
    Period initialPeriod = Period.day,
    MidnightScheduler scheduler = scheduleWithRealTimer,
    bool observeLifecycle = true,
  })  : _clock = clock,
        _scheduler = scheduler,
        _period = initialPeriod,
        _anchor = clock(),
        super(const StatisticsLoading()) {
    if (observeLifecycle) {
      WidgetsBinding.instance.addObserver(this);
      _observingLifecycle = true;
    }
    _today = _civilDate(clock());
    _subscribe();
    _armMidnightTimer();
  }

  final StatisticsRepository _repository;
  final DateTime Function() _clock;

  /// The next-local-midnight timer seam (shared with [TodayTotalCubit]):
  /// production arms a real [Timer]; tests inject a fake so the rollover is
  /// driven deterministically with no wall-clock wait (TC-G-ROLL-001).
  final MidnightScheduler _scheduler;

  Period _period;

  /// The navigable anchor of the current window. Defaults to "now"; moved one
  /// window at a time by [prev]/[next].
  DateTime _anchor;

  /// The civil day "today" currently resolves to (for the tri-state marks +
  /// streak). Re-derived on a midnight rollover so an open app flips the today
  /// cell at midnight (AC-G8).
  late DateTime _today;

  StreamSubscription<int>? _streakSub;
  StreamSubscription<Goal?>? _goalSub;
  TimerHandle? _midnightTimer;
  bool _observingLifecycle = false;

  /// Latest streak value from the reactive stream, folded into each snapshot.
  int _streak = 0;

  /// Latest daily goal from the reactive stream (`null` ⇒ no goal set), folded
  /// into the per-day [metByDate] marks.
  Goal? _goal;

  /// Monotonic guard: a re-query started for an older generation must not
  /// overwrite the state once the period/anchor/subscription has moved on
  /// (avoids a late `await` from a previous window clobbering the current one).
  int _generation = 0;

  /// The period currently being viewed.
  Period get period => _period;

  /// The anchor of the window currently being viewed.
  DateTime get anchor => _anchor;

  /// Whether paging **forward** is currently allowed (false ⇒ the window
  /// already reaches the present period — `next()` is clamped, D-FUTURE).
  bool get canGoNext => DateRange.canStepForward(_period, _anchor, _clock());

  /// Switches to [period] and re-queries (TC-G-CUBIT-002/003). A no-op if the
  /// period is unchanged so tapping the active segment doesn't thrash. The
  /// anchor is preserved across a period switch (the same anchor month is the
  /// last month of the new window).
  void setPeriod(Period period) {
    if (period == _period) return;
    _period = period;
    // A period switch changes only the *view*, not the underlying data, so the
    // reactive streak stream would not re-emit — query immediately with the
    // last-known streak. The re-subscribe also bumps `_generation`.
    _subscribe(queryNow: true);
  }

  /// Moves the anchor to the **previous** window for the current period and
  /// re-queries (bumps `_generation`, discarding any in-flight fold for the old
  /// anchor — TC-G-CUBIT-004/005).
  void prev() {
    _anchor = DateRange.previousAnchor(_period, _anchor);
    _subscribe(queryNow: true);
  }

  /// Moves the anchor to the **next** window for the current period and
  /// re-queries — **unless** the window already reaches the present period, in
  /// which case it is a no-op (D-FUTURE / TC-G-CUBIT-006/007): no future query
  /// fires and the anchor is unchanged.
  void next() {
    if (!canGoNext) return; // Clamp at the present — no empty future windows.
    _anchor = DateRange.nextAnchor(_period, _anchor);
    _subscribe(queryNow: true);
  }

  /// (Re)subscribes to the two reactive sources — the streak (for the current
  /// civil day) and the daily goal. Cancels any prior subscriptions first so
  /// subscriptions never stack, and bumps [_generation] so any in-flight query
  /// for the previous window is discarded.
  ///
  /// Each emission from EITHER source triggers a re-query of the **currently
  /// anchored** window's aggregates, which keeps the whole screen live
  /// (AC-09 / AC-G8) and makes the calendar marks appear/disappear when the goal
  /// is set/cleared (TC-G-MARK-001/002). On the initial subscribe both streams
  /// emit their current value straight away (Drift `watch` semantics), so the
  /// first [StatisticsLoaded] arrives from those emissions. On a
  /// [setPeriod]/[prev]/[next] re-subscribe ([queryNow] true) the underlying data
  /// is unchanged so the streams won't re-emit — a query is issued immediately
  /// instead.
  void _subscribe({bool queryNow = false}) {
    final generation = ++_generation;
    _streakSub?.cancel();
    _goalSub?.cancel();
    _streakSub = _repository.watchCurrentStreak(_clock()).listen(
      (streak) {
        _streak = streak;
        unawaited(_query(generation));
      },
      onError: (Object _, StackTrace __) =>
          emit(const StatisticsError('Could not load your statistics.')),
    );
    _goalSub = _repository.watchDailyGoal().listen(
      (goal) {
        _goal = goal;
        unawaited(_query(generation));
      },
      onError: (Object _, StackTrace __) =>
          emit(const StatisticsError('Could not load your statistics.')),
    );
    if (queryNow) unawaited(_query(generation));
  }

  /// One-shot fetch of total + series + breakdown for the current
  /// `(period, anchor)` window, folded into the month-grid / week-rows /
  /// month-rows the new views consume, merged with the latest [_streak] into a
  /// [StatisticsLoaded]. Guarded by [generation] so a stale result is discarded.
  Future<void> _query(int generation) async {
    // Snapshot the axes for THIS generation (a later prev/next must not change
    // what this in-flight query produces).
    final period = _period;
    final anchor = _anchor;
    try {
      final results = await Future.wait<Object>([
        _repository.totalForPeriod(period, anchor: anchor),
        _repository.seriesForPeriod(period, anchor: anchor),
        _repository.breakdownForPeriod(period, anchor: anchor),
        _repository.seriesByBookForPeriod(period, anchor: anchor),
      ]);
      // Discard if the period/anchor/subscription moved on while we awaited.
      if (generation != _generation || isClosed) return;
      final series = results[1] as List<DayPages>;
      emit(
        _fold(
          period,
          anchor,
          results[0] as int,
          series,
          results[2] as List<BookPages>,
          results[3] as List<BookDayPages>,
        ),
      );
    } catch (_) {
      if (generation != _generation || isClosed) return;
      emit(const StatisticsError('Could not load your statistics.'));
    }
  }

  /// Folds the window's per-day [series] into the three navigable views (a pure
  /// transform — no new query). The Day view uses the month grid; Week/Month
  /// use the week/month buckets. The legacy chart [series]/[total]/[breakdown]
  /// are carried through unchanged so the old chart still renders (Stage 2a).
  StatisticsLoaded _fold(
    Period period,
    DateTime anchor,
    int total,
    List<DayPages> series,
    List<BookPages> breakdown,
    List<BookDayPages> bookSeries,
  ) {
    // Map the domain DayPages back to the framework-free DatePoint the fold
    // helpers operate on (one allocation; ≤365 rows).
    final points = [for (final d in series) DatePoint(d.date, d.pages)];
    final span = DateRange.forPeriod(period, anchor: anchor);
    // A stable color rank per book = its index in the descending per-book
    // breakdown, so the same book is the same color in every week bar + legend.
    final colorIndexByBook = <int, int>{
      for (var i = 0; i < breakdown.length; i++) breakdown[i].bookId: i,
    };
    return StatisticsLoaded(
      period: period,
      anchor: anchor,
      total: total,
      series: series,
      today: _today,
      monthGrid: DateRange.monthGridDays(anchor),
      weekRows: foldByWeek(points, span),
      weekStacks: foldStacksByWeek(bookSeries, span, colorIndexByBook),
      monthRows: foldByMonth(points, span),
      breakdown: breakdown,
      streak: _streak,
      metByDate: _metByDate(series),
      canGoNext: DateRange.canStepForward(period, anchor, _clock()),
    );
  }

  /// Builds the calendar's per-day goal-met lookup (ISO `yyyy-MM-dd` →
  /// tri-state) from the latest goal + the window's per-day [series]:
  ///
  ///  * **no goal set** ⇒ `null` (the whole map) — the calendar renders counts
  ///    with NO marks (working assumption / TC-G-MARK-002);
  ///  * `true`  ⇒ that day met the goal (`GoalEngine.isMet` — the SINGLE rule);
  ///  * `false` ⇒ a **past** day that missed the goal (a ✗);
  ///  * `null` (per-day) ⇒ **today or any later day** that has not yet met it —
  ///    the "today is never ✗" tri-state (D-GOAL-MET): a day that has not
  ///    finished cannot be a miss, so it renders neutral, never ✗. (Future days
  ///    of the current month are likewise neutral, not ✗.)
  ///
  /// The repository owns the same `GoalEngine.isMet` derivation (`goalMetByDate`)
  /// for non-presentation callers; here we layer the today-neutral rule (a pure
  /// presentation concern) on top of the already-fetched [series] so the marks
  /// stay consistent with the displayed counts and need no extra query.
  Map<String, bool?>? _metByDate(List<DayPages> series) {
    final goal = _goal;
    if (goal == null) return null; // No goal → no marks.
    final target = goal.targetPages;
    return {
      for (final day in series)
        civilDate(day.date): _civilDate(day.date).isBefore(_today)
            // A finished (past) day is a definite met/miss.
            ? GoalEngine.isMet(target, day.pages)
            // Today / the future: met shows ✓, otherwise neutral (never ✗).
            : (GoalEngine.isMet(target, day.pages) ? true : null),
    };
  }

  // ---- Midnight rollover (AC-G8) -------------------------------------------

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // On resume the app may have crossed midnight while backgrounded — re-derive
    // "today" for the new civil day (TC-G-ROLL-001b).
    if (state == AppLifecycleState.resumed) {
      _maybeRollOver();
    }
  }

  /// Re-derive only if the civil day actually changed, so a same-day resume is a
  /// no-op (mirrors [TodayTotalCubit]). Re-subscribing rebinds the streak to the
  /// new "today" and re-queries (so the previously-today cell can now resolve a
  /// definite met/miss), and re-arms the next-midnight timer.
  void _maybeRollOver() {
    final today = _civilDate(_clock());
    if (today == _today) return;
    _today = today;
    _subscribe(queryNow: true);
    _armMidnightTimer();
  }

  /// Arms a single timer for the **start of tomorrow** (next local midnight),
  /// computed by calendar component so DST never shifts it — reusing the SHARED
  /// [MidnightScheduler] seam (no bespoke `Timer`, TC-G-ROLL-001c).
  void _armMidnightTimer() {
    _midnightTimer?.cancel();
    final nextMidnight = DateTime(_today.year, _today.month, _today.day + 1);
    _midnightTimer = _scheduler(nextMidnight, _maybeRollOver);
  }

  static DateTime _civilDate(DateTime dt) =>
      DateTime(dt.year, dt.month, dt.day);

  @override
  Future<void> close() async {
    if (_observingLifecycle) {
      WidgetsBinding.instance.removeObserver(this);
    }
    _midnightTimer?.cancel();
    await _streakSub?.cancel();
    await _goalSub?.cancel();
    return super.close();
  }
}
