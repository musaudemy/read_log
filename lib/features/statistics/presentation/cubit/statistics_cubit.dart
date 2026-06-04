import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/utils/date_range.dart';
import '../../domain/statistics_repository.dart';

part 'statistics_state.dart';

/// Drives the Statistics screen for the currently selected [Period].
///
/// Holds the selected period and an injected [clock] (the anchor for every
/// range — no hidden `DateTime.now()`). For the selected period it exposes the
/// period [total], the zero-filled per-day [series], the per-book [breakdown]
/// (descending), and the current [streak] — all in one [StatisticsLoaded]
/// snapshot.
///
/// **Liveness:** the streak source (`watchCurrentStreak`) is the repository's
/// reactive stream and fires on every entry write. The cubit treats each
/// emission as a "data changed" tick and re-queries the period total / series /
/// breakdown, so the whole screen updates live when a page is logged elsewhere
/// (AC-09 / TC-BLOC-STAT-007). [setPeriod] cancels that subscription and
/// re-subscribes for the new period (TC-BLOC-STAT-002/003).
///
/// All state is [Equatable] (AC-NF3), so an identical re-query (same numbers)
/// does not rebuild the charts. Registered as a get_it **factory** (per-route).
class StatisticsCubit extends Cubit<StatisticsState> {
  StatisticsCubit(
    this._repository, {
    DateTime Function() clock = DateTime.now,
    Period initialPeriod = Period.day,
  })  : _clock = clock,
        _period = initialPeriod,
        super(const StatisticsLoading()) {
    _subscribe();
  }

  final StatisticsRepository _repository;
  final DateTime Function() _clock;

  Period _period;
  StreamSubscription<int>? _streakSub;

  /// Latest streak value from the reactive stream, folded into each snapshot.
  int _streak = 0;

  /// Monotonic guard: a re-query started for an older generation must not
  /// overwrite the state once the period/subscription has moved on (avoids a
  /// late `await` from a previous period clobbering the current one).
  int _generation = 0;

  /// The period currently being viewed.
  Period get period => _period;

  /// Switches to [period] and re-queries (TC-BLOC-STAT-002/003). A no-op if the
  /// period is unchanged so tapping the active segment doesn't thrash.
  void setPeriod(Period period) {
    if (period == _period) return;
    _period = period;
    // A period switch changes only the *view*, not the underlying data, so the
    // reactive streak stream would not re-emit — query immediately with the
    // last-known streak.
    _subscribe(queryNow: true);
  }

  /// (Re)subscribes to the reactive streak for the current civil day. Cancels
  /// any prior subscription first so subscriptions never stack.
  ///
  /// Each streak emission triggers a re-query of the period aggregates, which
  /// keeps the whole screen live (AC-09). On the initial subscribe the stream
  /// emits its current value straight away (Drift `watch` semantics), so the
  /// first [StatisticsLoaded] arrives from that emission. On a [setPeriod]
  /// re-subscribe ([queryNow] true) the data is unchanged so the stream won't
  /// re-emit — a query is issued immediately instead.
  void _subscribe({bool queryNow = false}) {
    final generation = ++_generation;
    _streakSub?.cancel();
    _streakSub = _repository.watchCurrentStreak(_clock()).listen(
      (streak) {
        _streak = streak;
        unawaited(_query(generation));
      },
      onError: (Object _, StackTrace __) =>
          emit(const StatisticsError('Could not load your statistics.')),
    );
    if (queryNow) unawaited(_query(generation));
  }

  /// One-shot fetch of total + series + breakdown for the selected period,
  /// merged with the latest [_streak] into a [StatisticsLoaded]. Guarded by
  /// [generation] so a stale result is discarded.
  Future<void> _query(int generation) async {
    final anchor = _clock();
    final period = _period;
    try {
      final results = await Future.wait<Object>([
        _repository.totalForPeriod(period, anchor: anchor),
        _repository.seriesForPeriod(period, anchor: anchor),
        _repository.breakdownForPeriod(period, anchor: anchor),
      ]);
      // Discard if the period/subscription moved on while we awaited.
      if (generation != _generation || isClosed) return;
      emit(
        StatisticsLoaded(
          period: period,
          total: results[0] as int,
          series: results[1] as List<DayPages>,
          breakdown: results[2] as List<BookPages>,
          streak: _streak,
        ),
      );
    } catch (_) {
      if (generation != _generation || isClosed) return;
      emit(const StatisticsError('Could not load your statistics.'));
    }
  }

  @override
  Future<void> close() async {
    await _streakSub?.cancel();
    return super.close();
  }
}
