// TodayTotalCubit specs — test-specs §5.4 (TC-BLOC-TODAY-001..007).
//
// The app-wide headline. Mocks the StatisticsRepository; the today-total is a
// test-owned broadcast StreamController so live updates are deterministic. The
// clock is injected (advanceable) and the next-midnight timer is injected via a
// fake MidnightScheduler so the F3 foreground-midnight rollover is driven
// WITHOUT the wall clock. Lifecycle resume is driven by calling
// didChangeAppLifecycleState directly.
import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/features/statistics/presentation/cubit/today_total_cubit.dart';

import '../../../../helpers/mocks.dart';

/// A controllable [TimerHandle] that records its scheduled instant and only
/// fires when the test explicitly calls [fire] — so the "midnight" rollover is
/// driven deterministically.
class FakeMidnightTimer implements TimerHandle {
  FakeMidnightTimer(this.scheduledFor, this._callback);

  final DateTime scheduledFor;
  final VoidCallback _callback;
  bool cancelled = false;

  void fire() {
    if (!cancelled) _callback();
  }

  @override
  void cancel() => cancelled = true;
}

void main() {
  setUpAll(registerCommonFallbacks);

  // Anchor: Monday 2026-06-01. A separate "late evening" instant is used for
  // the foreground-midnight test.
  final june1Morning = DateTime(2026, 6, 1, 9);
  final june1LateNight = DateTime(2026, 6, 1, 23, 59);
  final june2Morning = DateTime(2026, 6, 2, 0, 0, 30);

  late MockStatisticsRepository repo;

  setUp(() {
    repo = MockStatisticsRepository();
  });

  // A mutable clock the tests advance to simulate the passage of time.
  late DateTime now;
  DateTime clock() => now;

  // The most recently armed fake timer (captured by the fake scheduler).
  FakeMidnightTimer? lastTimer;
  TimerHandle scheduler(DateTime when, VoidCallback cb) =>
      lastTimer = FakeMidnightTimer(when, cb);

  TodayTotalCubit build() => TodayTotalCubit(
        repo,
        clock: clock,
        scheduler: scheduler,
        // Avoid touching the real WidgetsBinding in unit tests; resume is
        // driven by calling didChangeAppLifecycleState directly.
        observeLifecycle: false,
      );

  group('TodayTotalCubit — value + liveness', () {
    blocTest<TodayTotalCubit, TodayTotalState>(
      'TC-BLOC-TODAY-001: watchTodayTotal(06-01) → 45 ⇒ state.total == 45',
      setUp: () {
        now = june1Morning;
        when(() => repo.watchTodayTotal(any()))
            .thenAnswer((_) => Stream<int>.value(45));
      },
      build: build,
      expect: () => [const TodayTotalLoaded(45)],
      verify: (_) {
        // Subscribed for the civil day of the injected clock.
        verify(() => repo.watchTodayTotal(june1Morning)).called(1);
      },
    );

    blocTest<TodayTotalCubit, TodayTotalState>(
      'TC-BLOC-TODAY-002 (live): controller pushes 40 then 50 ⇒ emits 40, 50',
      setUp: () {
        now = june1Morning;
      },
      build: () {
        final ctrl = StreamController<int>.broadcast();
        when(() => repo.watchTodayTotal(any())).thenAnswer((_) => ctrl.stream);
        final cubit = build();
        // Push after subscribe so both values are observed.
        scheduleMicrotask(() {
          ctrl
            ..add(40)
            ..add(50);
        });
        addTearDown(ctrl.close);
        return cubit;
      },
      expect: () => [const TodayTotalLoaded(40), const TodayTotalLoaded(50)],
    );
  });

  group('TodayTotalCubit — rollover (CRITICAL F3)', () {
    test(
        'TC-BLOC-TODAY-003 (resume): clock advances past midnight, '
        'resume re-derives for 06-02 (cancels old sub, re-subscribes → 0)',
        () async {
      now = june1Morning;
      final day1 = StreamController<int>.broadcast();
      final day2 = StreamController<int>.broadcast();
      when(() => repo.watchTodayTotal(june1Morning))
          .thenAnswer((_) => day1.stream);
      when(() => repo.watchTodayTotal(june2Morning))
          .thenAnswer((_) => day2.stream);
      addTearDown(day1.close);
      addTearDown(day2.close);

      final cubit = build();
      final emitted = <TodayTotalState>[];
      final sub = cubit.stream.listen(emitted.add);

      day1.add(45);
      await Future<void>.delayed(Duration.zero);
      expect((cubit.state as TodayTotalLoaded).total, 45);

      // Cross midnight then resume (app was backgrounded).
      now = june2Morning;
      cubit.didChangeAppLifecycleState(AppLifecycleState.resumed);
      day2.add(0);
      await Future<void>.delayed(Duration.zero);

      expect((cubit.state as TodayTotalLoaded).total, 0);
      // Re-subscribed for the NEW civil day.
      verify(() => repo.watchTodayTotal(june2Morning)).called(1);
      // The day-1 stream no longer drives state (cancelled): a late push is
      // ignored.
      day1.add(999);
      await Future<void>.delayed(Duration.zero);
      expect((cubit.state as TodayTotalLoaded).total, 0);

      await sub.cancel();
      await cubit.close();
    });

    test(
        'TC-BLOC-TODAY-004 (foreground midnight / F3): never backgrounded; '
        'firing the armed midnight Timer re-derives for 06-02 → 0 and re-arms',
        () async {
      now = june1LateNight; // 23:59, still "today" = 06-01
      final day1 = StreamController<int>.broadcast();
      final day2 = StreamController<int>.broadcast();
      when(() => repo.watchTodayTotal(june1LateNight))
          .thenAnswer((_) => day1.stream);
      // After the timer fires we advance the clock into 06-02.
      when(() => repo.watchTodayTotal(june2Morning))
          .thenAnswer((_) => day2.stream);
      addTearDown(day1.close);
      addTearDown(day2.close);

      final cubit = build();
      day1.add(45);
      await Future<void>.delayed(Duration.zero);
      expect((cubit.state as TodayTotalLoaded).total, 45);

      final firstTimer = lastTimer!;
      // The timer is armed for the START of 06-02 (next local midnight).
      expect(firstTimer.scheduledFor, DateTime(2026, 6, 2));

      // Foreground rollover: the clock crosses midnight and the armed timer
      // fires (no resume event at all).
      now = june2Morning;
      firstTimer.fire();
      day2.add(0);
      await Future<void>.delayed(Duration.zero);

      expect((cubit.state as TodayTotalLoaded).total, 0);
      verify(() => repo.watchTodayTotal(june2Morning)).called(1);

      // A NEW timer was armed for the following midnight (06-03), and the old
      // one was cancelled.
      expect(firstTimer.cancelled, isTrue);
      expect(lastTimer, isNot(same(firstTimer)));
      expect(lastTimer!.scheduledFor, DateTime(2026, 6, 3));

      await cubit.close();
    });

    test(
        'TC-BLOC-TODAY-005 (no sub stacking): rollover twice ⇒ exactly one '
        'active subscription (prior cancelled each time)', () async {
      now = june1Morning;
      final day1 = StreamController<int>.broadcast();
      final day2 = StreamController<int>.broadcast();
      when(() => repo.watchTodayTotal(june1Morning))
          .thenAnswer((_) => day1.stream);
      when(() => repo.watchTodayTotal(june2Morning))
          .thenAnswer((_) => day2.stream);
      addTearDown(day1.close);
      addTearDown(day2.close);

      final cubit = build();
      day1.add(45);
      await Future<void>.delayed(Duration.zero);

      // Fire the rollover twice back-to-back (timer then resume) on the same
      // new day — must NOT leave two day-1 subscriptions alive.
      now = june2Morning;
      lastTimer!.fire();
      cubit.didChangeAppLifecycleState(AppLifecycleState.resumed);
      day2.add(7);
      await Future<void>.delayed(Duration.zero);

      // Day-1 has exactly one historical listen and is now cancelled — pushing
      // into it changes nothing.
      day1.add(123);
      await Future<void>.delayed(Duration.zero);
      expect((cubit.state as TodayTotalLoaded).total, 7);

      // Exactly ONE subscription to day-2 is active: a single push yields a
      // single value (no duplicate emissions from stacked subs). Re-firing the
      // resume on the SAME day is a no-op (no extra re-subscribe).
      cubit.didChangeAppLifecycleState(AppLifecycleState.resumed);
      final emitted = <int>[];
      final sub = cubit.stream
          .listen((s) => emitted.add((s as TodayTotalLoaded).total));
      day2.add(8);
      await Future<void>.delayed(Duration.zero);
      expect(emitted, [8]); // one emission, not two

      await sub.cancel();
      await cubit.close();
    });

    test(
        'TC-BLOC-TODAY-006 (timer arming): armed for next LOCAL midnight, '
        'not a fixed +24h', () async {
      now = june1Morning; // 09:00
      when(() => repo.watchTodayTotal(any()))
          .thenAnswer((_) => const Stream<int>.empty());

      final cubit = build();
      // Next local midnight is 06-02 00:00 — ~15h away, NOT now + 24h (which
      // would be 06-02 09:00).
      final plus24h = now.add(const Duration(hours: 24));
      expect(lastTimer!.scheduledFor, DateTime(2026, 6, 2));
      expect(lastTimer!.scheduledFor, isNot(plus24h));

      await cubit.close();
    });
  });

  group('TodayTotalCubit — lifecycle', () {
    test(
        'TC-BLOC-TODAY-007 (close): timer + subscription cancelled; no '
        'callback after close', () async {
      now = june1Morning;
      final ctrl = StreamController<int>.broadcast();
      when(() => repo.watchTodayTotal(any())).thenAnswer((_) => ctrl.stream);
      addTearDown(ctrl.close);

      final cubit = build();
      ctrl.add(45);
      await Future<void>.delayed(Duration.zero);
      final timer = lastTimer!;

      await cubit.close();

      expect(timer.cancelled, isTrue);
      // A late push after close must not throw (subscription cancelled).
      expect(() => ctrl.add(99), returnsNormally);
      await Future<void>.delayed(Duration.zero);
    });

    test(
        'same-day resume is a no-op: does not re-subscribe or blank the '
        'headline', () async {
      now = june1Morning;
      final ctrl = StreamController<int>.broadcast();
      when(() => repo.watchTodayTotal(june1Morning))
          .thenAnswer((_) => ctrl.stream);
      addTearDown(ctrl.close);

      final cubit = build();
      ctrl.add(45);
      await Future<void>.delayed(Duration.zero);

      // Resume on the SAME civil day — should not re-subscribe.
      cubit.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await Future<void>.delayed(Duration.zero);

      verify(() => repo.watchTodayTotal(june1Morning)).called(1);
      expect((cubit.state as TodayTotalLoaded).total, 45);

      await cubit.close();
    });
  });
}
