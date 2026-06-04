// Inert midnight scheduler for tests that build the app-wide TodayTotalCubit
// (test-specs §5.4 seam). The real cubit arms a Timer to the next local
// midnight; in widget/integration tests an inert scheduler avoids leaking a
// pending Timer past the test (and keeps the rollover out of the wall clock).
import 'package:read_log/features/statistics/presentation/cubit/today_total_cubit.dart';

/// A [TimerHandle] that does nothing (no real [Timer] is ever scheduled).
class NoopTimerHandle implements TimerHandle {
  const NoopTimerHandle();

  @override
  void cancel() {}
}

/// A [MidnightScheduler] that never fires — inject where the today-total
/// rollover Timer is irrelevant to the test.
TimerHandle noopMidnightScheduler(DateTime when, void Function() callback) =>
    const NoopTimerHandle();
