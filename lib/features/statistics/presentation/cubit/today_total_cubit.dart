import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/statistics_repository.dart';

part 'today_total_state.dart';

/// Schedules [callback] to run at [when] and returns a handle that cancels it.
///
/// The seam the [TodayTotalCubit] uses to arm its "next local midnight" timer.
/// Production uses a real [Timer]; tests inject a fake so the rollover can be
/// driven deterministically without waiting on the wall clock
/// (TC-BLOC-TODAY-004/006).
typedef MidnightScheduler = TimerHandle Function(
  DateTime when,
  VoidCallback callback,
);

/// A cancellable scheduled callback (a thin wrapper over [Timer] so it can be
/// faked in tests).
abstract interface class TimerHandle {
  /// Cancels the pending callback. Safe to call more than once.
  void cancel();
}

/// Default [MidnightScheduler] backed by a real [Timer]. The delay is the
/// distance from "now" to [when]; a non-positive delay fires on the next tick.
TimerHandle scheduleWithRealTimer(DateTime when, VoidCallback callback) {
  final delay = when.difference(DateTime.now());
  final timer = Timer(delay.isNegative ? Duration.zero : delay, callback);
  return _RealTimerHandle(timer);
}

class _RealTimerHandle implements TimerHandle {
  _RealTimerHandle(this._timer);

  final Timer _timer;

  @override
  void cancel() => _timer.cancel();
}

/// The app-wide headline: total pages read **today** across all books (AC-08).
///
/// Registered as a get_it **lazy singleton** and exposed app-wide (SP-07 wires
/// it above the shell via `BlocProvider.value`) so the app-bar reads one shared
/// instance.
///
/// "Today" is the civil date of the injected [clock]; the cubit subscribes to
/// the repository's reactive today-total stream for that date so the headline
/// updates live whenever a page is logged (AC-09). It re-derives for a new day
/// on two triggers (AC-16 / F3):
///
///  * `AppLifecycleState.resumed` — the app was backgrounded across midnight;
///  * a [Timer] armed to the **next local midnight** (not a fixed +24h) — the
///    app stayed in the foreground across midnight, where no resume fires.
///
/// On every rollover (and on resume) the prior subscription **and** timer are
/// cancelled before re-subscribing, so subscriptions never stack
/// (TC-BLOC-TODAY-005). The midnight timer is injected via [MidnightScheduler]
/// so tests drive the rollover deterministically (TC-BLOC-TODAY-004/006).
class TodayTotalCubit extends Cubit<TodayTotalState>
    with WidgetsBindingObserver {
  TodayTotalCubit(
    this._repository, {
    DateTime Function() clock = DateTime.now,
    MidnightScheduler scheduler = scheduleWithRealTimer,
    bool observeLifecycle = true,
  })  : _clock = clock,
        _scheduler = scheduler,
        super(const TodayTotalState.loading()) {
    if (observeLifecycle) {
      WidgetsBinding.instance.addObserver(this);
      _observingLifecycle = true;
    }
    _resubscribe();
  }

  final StatisticsRepository _repository;
  final DateTime Function() _clock;
  final MidnightScheduler _scheduler;

  StreamSubscription<int>? _sub;
  TimerHandle? _midnightTimer;
  bool _observingLifecycle = false;

  /// The civil day the active subscription is bound to (year/month/day of the
  /// instant the subscription was created). Used to detect a rollover.
  DateTime? _subscribedDay;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // On resume the app may have crossed midnight while backgrounded — re-derive
    // for the current civil day (TC-BLOC-TODAY-003).
    if (state == AppLifecycleState.resumed) {
      _maybeRollOver();
    }
  }

  /// Re-derive only if the civil day actually changed, so a same-day resume is
  /// a no-op (and never blanks the headline).
  void _maybeRollOver() {
    final today = _civilDate(_clock());
    if (_subscribedDay == null || today != _subscribedDay) {
      _resubscribe();
    }
  }

  /// Cancels any existing subscription/timer (no stacking — TC-BLOC-TODAY-005),
  /// subscribes to today's total for the current civil day, and arms the
  /// next-midnight timer.
  void _resubscribe() {
    final now = _clock();
    final today = _civilDate(now);
    _subscribedDay = today;

    // Cancel-before-resubscribe: exactly one active subscription at a time.
    _sub?.cancel();
    _sub = _repository.watchTodayTotal(now).listen(
          (total) => emit(TodayTotalState.loaded(total)),
          onError: (Object _, StackTrace __) =>
              emit(const TodayTotalState.loaded(0)),
        );

    _armMidnightTimer(today);
  }

  /// Arms a single timer for the **start of tomorrow** (next local midnight),
  /// computed by calendar component so DST never shifts it (TC-BLOC-TODAY-006).
  void _armMidnightTimer(DateTime today) {
    _midnightTimer?.cancel();
    final nextMidnight = DateTime(today.year, today.month, today.day + 1);
    _midnightTimer = _scheduler(nextMidnight, _onMidnight);
  }

  /// Fired by the armed timer at local midnight: roll over to the new day and
  /// re-arm for the following midnight (TC-BLOC-TODAY-004).
  void _onMidnight() => _resubscribe();

  static DateTime _civilDate(DateTime dt) =>
      DateTime(dt.year, dt.month, dt.day);

  @override
  Future<void> close() async {
    if (_observingLifecycle) {
      WidgetsBinding.instance.removeObserver(this);
    }
    _midnightTimer?.cancel();
    await _sub?.cancel();
    return super.close();
  }
}
