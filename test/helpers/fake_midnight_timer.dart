// Shared FakeMidnightTimer for the cubit specs that use the MidnightScheduler
// seam (TodayTotalCubit + StatisticsCubit). A controllable TimerHandle that
// records its scheduled instant and only fires when the test explicitly calls
// [fire] — so the "midnight" rollover is driven deterministically with no
// wall-clock wait.
import 'package:flutter/widgets.dart';
import 'package:read_log/features/statistics/presentation/cubit/today_total_cubit.dart';

/// A controllable [TimerHandle] for the midnight-rollover specs.
class FakeMidnightTimer implements TimerHandle {
  FakeMidnightTimer(this.scheduledFor, this._callback);

  /// The instant this timer was armed for (asserted to be the next local
  /// midnight).
  final DateTime scheduledFor;
  final VoidCallback _callback;

  /// Whether [cancel] has been called.
  bool cancelled = false;

  /// Fires the armed callback (a no-op if already cancelled).
  void fire() {
    if (!cancelled) _callback();
  }

  @override
  void cancel() => cancelled = true;
}
