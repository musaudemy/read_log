// StatisticsCubit specs — test-specs §5.5 (TC-BLOC-STAT-001..008).
//
// Mocks the StatisticsRepository. total/series/breakdown are one-shot Futures;
// the streak is the reactive trigger (a test-owned StreamController) that also
// makes the whole screen live. Clock injected (anchor 2026-06-01). All states
// are Equatable so identical re-queries don't re-emit.
import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/utils/date_range.dart';
import 'package:read_log/features/statistics/domain/goal.dart';
import 'package:read_log/features/statistics/domain/statistics_repository.dart';
import 'package:read_log/features/statistics/presentation/cubit/statistics_cubit.dart';
import 'package:read_log/features/statistics/presentation/cubit/today_total_cubit.dart';

import '../../../../helpers/fake_midnight_timer.dart';
import '../../../../helpers/mocks.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  // Anchor: Monday 2026-06-01, 09:00.
  final anchor = DateTime(2026, 6, 1, 9);
  DateTime clock() => anchor;

  late MockStatisticsRepository repo;
  late StreamController<int> streakCtrl;
  late StreamController<Goal?> goalCtrl;

  setUp(() {
    repo = MockStatisticsRepository();
    streakCtrl = StreamController<int>.broadcast();
    goalCtrl = StreamController<Goal?>.broadcast();
    when(() => repo.watchCurrentStreak(any()))
        .thenAnswer((_) => streakCtrl.stream);
    // The cubit now also watches the daily goal (Stage 3). Default: no goal set
    // (a single null emission) so the existing day/week/month tests are
    // unaffected (no calendar marks). Specs that exercise marks push their own.
    when(() => repo.watchDailyGoal()).thenAnswer((_) => goalCtrl.stream);
  });

  tearDown(() async {
    await streakCtrl.close();
    await goalCtrl.close();
  });

  // The Day view's 7-day zero-filled series with 05-31=20, 06-01=45.
  List<DayPages> daySeries() => [
        DayPages(DateTime(2026, 5, 26), 0),
        DayPages(DateTime(2026, 5, 27), 0),
        DayPages(DateTime(2026, 5, 28), 0),
        DayPages(DateTime(2026, 5, 29), 0),
        DayPages(DateTime(2026, 5, 30), 0),
        DayPages(DateTime(2026, 5, 31), 20),
        DayPages(DateTime(2026, 6, 1), 45),
      ];

  List<BookPages> breakdown() => const [
        BookPages(1, 'Dune', 35),
        BookPages(2, 'Sapiens', 10),
      ];

  /// Stubs the one-shot queries for [period] (total / series / breakdown /
  /// per-book series — the latter feeds the Week view's stacked bars).
  void stub({
    required Period period,
    required int total,
    required List<DayPages> series,
    List<BookPages> bd = const [],
    List<BookDayPages> byBook = const [],
  }) {
    when(() => repo.totalForPeriod(period, anchor: any(named: 'anchor')))
        .thenAnswer((_) async => total);
    when(() => repo.seriesForPeriod(period, anchor: any(named: 'anchor')))
        .thenAnswer((_) async => series);
    when(() => repo.breakdownForPeriod(period, anchor: any(named: 'anchor')))
        .thenAnswer((_) async => bd);
    when(() => repo.seriesByBookForPeriod(period, anchor: any(named: 'anchor')))
        .thenAnswer((_) async => byBook);
  }

  // The most recently armed fake midnight timer (captured by the fake
  // scheduler) — the rollover specs drive it explicitly; the others ignore it.
  FakeMidnightTimer? lastTimer;
  TimerHandle scheduler(DateTime when, VoidCallback cb) =>
      lastTimer = FakeMidnightTimer(when, cb);

  StatisticsCubit build({Period initial = Period.day}) => StatisticsCubit(
        repo,
        clock: clock,
        initialPeriod: initial,
        // No real Timer / WidgetsBinding in plain unit tests (mirror
        // TodayTotalCubit's test seam).
        scheduler: scheduler,
        observeLifecycle: false,
      );

  group('StatisticsCubit — Day (default)', () {
    blocTest<StatisticsCubit, StatisticsState>(
      'TC-BLOC-STAT-001: 7-day zero-filled series; today total 45',
      setUp: () => stub(
        period: Period.day,
        total: 45,
        series: daySeries(),
        bd: breakdown(),
      ),
      build: build,
      act: (_) => streakCtrl.add(3),
      // Exactly ONE Loaded emission (the contents — anchor + folded month-grid /
      // week / month views — are asserted in `verify`; the two-axis model now
      // populates a non-null anchor + folds, so the precise state is checked
      // there rather than via a brittle full-state literal).
      expect: () => [isA<StatisticsLoaded>()],
      verify: (cubit) {
        final s = cubit.state as StatisticsLoaded;
        // Day view defaults to the current month (anchor = injected clock).
        expect(s.period, Period.day);
        expect(s.anchor, anchor);
        // The stubbed (zero-filled) series is carried through unchanged:
        // 05-26..05-30 are 0, then 20, then 45.
        expect(s.series.map((d) => d.pages).toList(), [0, 0, 0, 0, 0, 20, 45]);
        expect(s.total, 45);
        expect(s.streak, 3);
        expect(s.breakdown, breakdown());
        // The folded views are produced into state alongside the legacy series.
        expect(s.monthGrid, isNotEmpty); // June month grid
        expect(s.monthGrid.length % 7, 0); // whole Mon–Sun rows
        expect(s.weekRows, isNotEmpty);
        expect(s.monthRows, isNotEmpty);
      },
    );

    blocTest<StatisticsCubit, StatisticsState>(
      'TC-BLOC-STAT-004 (breakdown): sorted desc [Dune:35, Sapiens:10]',
      setUp: () => stub(
        period: Period.day,
        total: 45,
        series: daySeries(),
        bd: breakdown(),
      ),
      build: build,
      act: (_) => streakCtrl.add(3),
      verify: (cubit) {
        final s = cubit.state as StatisticsLoaded;
        expect(s.breakdown.map((b) => b.title).toList(), ['Dune', 'Sapiens']);
        expect(s.breakdown.map((b) => b.pages).toList(), [35, 10]);
      },
    );

    blocTest<StatisticsCubit, StatisticsState>(
      'TC-BLOC-STAT-006 (streak): streakDates {05-30,05-31,06-01} ⇒ streak 3',
      setUp: () => stub(
        period: Period.day,
        total: 45,
        series: daySeries(),
        bd: breakdown(),
      ),
      build: build,
      act: (_) => streakCtrl.add(3),
      verify: (cubit) {
        expect((cubit.state as StatisticsLoaded).streak, 3);
      },
    );

    blocTest<StatisticsCubit, StatisticsState>(
      'TC-BLOC-STAT-005 (no negative): a corrected book contributes 0, never '
      'a negative bar/total',
      setUp: () => stub(
        period: Period.day,
        total: 10,
        series: [
          DayPages(DateTime(2026, 5, 31), 0),
          DayPages(DateTime(2026, 6, 1), 10),
        ],
        bd: const [BookPages(1, 'Dune', 0), BookPages(2, 'Sapiens', 10)],
      ),
      build: build,
      act: (_) => streakCtrl.add(1),
      verify: (cubit) {
        final s = cubit.state as StatisticsLoaded;
        expect(s.total, greaterThanOrEqualTo(0));
        expect(s.series.every((d) => d.pages >= 0), isTrue);
        expect(s.breakdown.every((b) => b.pages >= 0), isTrue);
      },
    );

    blocTest<StatisticsCubit, StatisticsState>(
      'TC-BLOC-STAT-008 (empty): all queries empty ⇒ total 0, isEmpty true',
      setUp: () => stub(
        period: Period.day,
        total: 0,
        series: [
          for (var d = 26; d <= 31; d++) DayPages(DateTime(2026, 5, d), 0),
          DayPages(DateTime(2026, 6, 1), 0),
        ],
      ),
      build: build,
      act: (_) => streakCtrl.add(0),
      verify: (cubit) {
        final s = cubit.state as StatisticsLoaded;
        expect(s.total, 0);
        expect(s.isEmpty, isTrue);
        expect(s.breakdown, isEmpty);
      },
    );
  });

  group('StatisticsCubit — period switching', () {
    blocTest<StatisticsCubit, StatisticsState>(
      'TC-BLOC-STAT-002 (switch Week): re-queries; period=Week, total=65',
      setUp: () {
        stub(
          period: Period.day,
          total: 45,
          series: daySeries(),
          bd: breakdown(),
        );
        stub(
          period: Period.week,
          total: 65,
          series: [
            for (var d = 1; d <= 7; d++) DayPages(DateTime(2026, 6, d), 0),
          ],
        );
      },
      build: build,
      act: (cubit) async {
        streakCtrl.add(3);
        await Future<void>.delayed(Duration.zero);
        cubit.setPeriod(Period.week);
      },
      verify: (cubit) {
        final s = cubit.state as StatisticsLoaded;
        expect(s.period, Period.week);
        expect(s.total, 65);
        // Week view: Mon..Sun = 7 days.
        expect(s.series.length, 7);
        verify(
          () => repo.totalForPeriod(Period.week, anchor: any(named: 'anchor')),
        ).called(1);
      },
    );

    blocTest<StatisticsCubit, StatisticsState>(
      'TC-BLOC-STAT-003 (switch Month): re-queries month bucketing',
      setUp: () {
        stub(
          period: Period.day,
          total: 45,
          series: daySeries(),
          bd: breakdown(),
        );
        stub(
          period: Period.month,
          total: 120,
          series: [
            for (var d = 1; d <= 30; d++) DayPages(DateTime(2026, 6, d), 0),
          ],
        );
      },
      build: build,
      act: (cubit) async {
        streakCtrl.add(3);
        await Future<void>.delayed(Duration.zero);
        cubit.setPeriod(Period.month);
      },
      verify: (cubit) {
        final s = cubit.state as StatisticsLoaded;
        expect(s.period, Period.month);
        expect(s.total, 120);
        // June has 30 days.
        expect(s.series.length, 30);
      },
    );

    test('setPeriod to the SAME period is a no-op (no extra query)', () async {
      stub(period: Period.day, total: 45, series: daySeries(), bd: breakdown());
      final cubit = build();
      streakCtrl.add(3);
      await Future<void>.delayed(Duration.zero);

      cubit.setPeriod(Period.day); // unchanged
      await Future<void>.delayed(Duration.zero);

      // Only the initial subscribe queried Day (once).
      verify(
        () => repo.totalForPeriod(Period.day, anchor: any(named: 'anchor')),
      ).called(1);
      await cubit.close();
    });
  });

  group('StatisticsCubit — liveness + equality', () {
    blocTest<StatisticsCubit, StatisticsState>(
      'TC-BLOC-STAT-007 (live): a new entry (streak stream re-emits) re-queries '
      'series/total',
      setUp: () => stub(
        period: Period.day,
        total: 45,
        series: daySeries(),
        bd: breakdown(),
      ),
      build: build,
      act: (cubit) async {
        // First streak tick → query returns total 45.
        streakCtrl.add(3);
        await Future<void>.delayed(Duration.zero);
        // Simulate a write: the total now reads 50, and the streak stream emits
        // again (as the real reactive source would) → the cubit re-queries.
        stub(
          period: Period.day,
          total: 50,
          series: daySeries(),
          bd: breakdown(),
        );
        streakCtrl.add(4);
      },
      verify: (cubit) {
        expect((cubit.state as StatisticsLoaded).total, 50);
      },
    );

    blocTest<StatisticsCubit, StatisticsState>(
      'identical re-query does NOT re-emit (Equatable de-dupes)',
      setUp: () => stub(
        period: Period.day,
        total: 45,
        series: daySeries(),
        bd: breakdown(),
      ),
      build: build,
      act: (_) async {
        streakCtrl.add(3);
        await Future<void>.delayed(Duration.zero);
        // Same streak + same stubbed data ⇒ an identical StatisticsLoaded.
        streakCtrl.add(3);
      },
      // Exactly ONE Loaded emission despite two identical streak ticks — the
      // Equatable de-dupe (the same anchor/series/folds/streak produce an equal
      // state) suppresses the second. (One matcher ⇒ exactly one emission.)
      expect: () => [isA<StatisticsLoaded>()],
    );
  });

  // ---------------------------------------------------------------------------
  // Two-axis navigation (goals-and-analytics Stage 2a, §2a.2 TC-G-CUBIT-*):
  // the navigable `anchor` moves by `prev()`/`next()`; `_generation` bumps on
  // BOTH axes so rapid navigation discards stale folds; `next()` is clamped at
  // the present period (D-FUTURE); a write to a non-current visible month still
  // re-queries the currently anchored window.
  // ---------------------------------------------------------------------------
  group('StatisticsCubit — navigable anchor', () {
    /// June anchor (current month) data; the empty-series helper keeps the test
    /// focused on the anchor wiring rather than series content.
    List<DayPages> monthSeries(int year, int month) => [
          for (var day = 1; day <= 28; day++)
            DayPages(DateTime(year, month, day), 0),
        ];

    test('TC-G-CUBIT-006/007 next() is clamped at the present month (D-FUTURE)',
        () async {
      stub(period: Period.day, total: 45, series: daySeries(), bd: breakdown());
      final cubit = build();
      streakCtrl.add(3);
      await Future<void>.delayed(Duration.zero);

      // On the current month (anchor == clock) → next is clamped.
      expect(cubit.canGoNext, isFalse);
      final beforeAnchor = cubit.anchor;
      cubit.next(); // no-op
      await Future<void>.delayed(Duration.zero);
      expect(
        cubit.anchor,
        beforeAnchor,
        reason: 'next() is a no-op at present',
      );

      // Page back to May → now next IS allowed, and returns to June.
      cubit.prev();
      await Future<void>.delayed(Duration.zero);
      expect(cubit.anchor.month, 5, reason: 'prev() moved to May');
      expect(cubit.canGoNext, isTrue);
      cubit.next();
      await Future<void>.delayed(Duration.zero);
      expect(cubit.anchor.month, 6, reason: 'next() returned to June');
      // A second next() clamps (no July).
      expect(cubit.canGoNext, isFalse);
      cubit.next();
      await Future<void>.delayed(Duration.zero);
      expect(cubit.anchor.month, 6);

      await cubit.close();
    });

    test(
        'TC-G-CUBIT-004/008 prev() re-queries the new anchor; a non-current '
        'month write live-updates THAT month', () async {
      // Per-anchor totals: June (current) = 45, May (paged-back) = 99.
      when(() => repo.totalForPeriod(Period.day, anchor: any(named: 'anchor')))
          .thenAnswer((invocation) async {
        final a = invocation.namedArguments[#anchor] as DateTime;
        return a.month == 5 ? 99 : 45;
      });
      when(() => repo.seriesForPeriod(Period.day, anchor: any(named: 'anchor')))
          .thenAnswer((invocation) async {
        final a = invocation.namedArguments[#anchor] as DateTime;
        return a.month == 5 ? monthSeries(2026, 5) : daySeries();
      });
      when(
        () => repo.breakdownForPeriod(
          Period.day,
          anchor: any(named: 'anchor'),
        ),
      ).thenAnswer((_) async => breakdown());
      when(
        () => repo.seriesByBookForPeriod(
          Period.day,
          anchor: any(named: 'anchor'),
        ),
      ).thenAnswer((_) async => const <BookDayPages>[]);

      final cubit = build();
      streakCtrl.add(3);
      await Future<void>.delayed(Duration.zero);
      expect((cubit.state as StatisticsLoaded).total, 45); // June

      // Page back to May → re-query fires for the NEW anchor.
      cubit.prev();
      await Future<void>.delayed(Duration.zero);
      final may = cubit.state as StatisticsLoaded;
      expect(may.anchor!.month, 5);
      expect(may.total, 99, reason: 'queried the May anchor, not June');

      // A data write while viewing May: the reactive streak stream re-emits and
      // the cubit re-queries the CURRENTLY anchored month (May), not "today".
      streakCtrl.add(7);
      await Future<void>.delayed(Duration.zero);
      final mayAfterWrite = cubit.state as StatisticsLoaded;
      expect(mayAfterWrite.anchor!.month, 5, reason: 'still anchored on May');
      expect(mayAfterWrite.streak, 7);
      expect(mayAfterWrite.total, 99, reason: 're-queried May, not June');

      await cubit.close();
    });

    test('TC-G-CUBIT-005 rapid prev()×3 discards ALL stale folds (generation)',
        () async {
      // Each anchor returns a controllable completer so we can resolve them out
      // of order and prove only the latest generation reaches the state.
      final completers = <int, Completer<int>>{};
      when(() => repo.totalForPeriod(Period.day, anchor: any(named: 'anchor')))
          .thenAnswer((invocation) {
        final a = invocation.namedArguments[#anchor] as DateTime;
        final c = Completer<int>();
        completers[a.month] = c;
        return c.future;
      });
      when(() => repo.seriesForPeriod(Period.day, anchor: any(named: 'anchor')))
          .thenAnswer((invocation) async {
        final a = invocation.namedArguments[#anchor] as DateTime;
        return monthSeries(a.year, a.month);
      });
      when(
        () => repo.breakdownForPeriod(
          Period.day,
          anchor: any(named: 'anchor'),
        ),
      ).thenAnswer((_) async => const <BookPages>[]);
      when(
        () => repo.seriesByBookForPeriod(
          Period.day,
          anchor: any(named: 'anchor'),
        ),
      ).thenAnswer((_) async => const <BookDayPages>[]);

      final cubit = build();
      streakCtrl.add(1); // generation 1 → June query (completer[6])
      await Future<void>.delayed(Duration.zero);

      // Rapidly page back three months: June→May→Apr→Mar. Each prev() bumps
      // _generation; only the LAST (March) result must win.
      cubit.prev(); // May  (gen 2, completer[5])
      cubit.prev(); // Apr  (gen 3, completer[4])
      cubit.prev(); // Mar  (gen 4, completer[3])
      await Future<void>.delayed(Duration.zero);
      expect(cubit.anchor.month, 3);

      // Resolve the STALE ones first (out of order) — they must be discarded.
      completers[6]?.complete(45);
      completers[5]?.complete(50);
      completers[4]?.complete(60);
      await Future<void>.delayed(Duration.zero);
      // No stale value clobbered the state: it is still Loading or March-only.
      final s = cubit.state;
      if (s is StatisticsLoaded) {
        expect(s.anchor!.month, 3, reason: 'stale month never reached state');
      }

      // Now resolve the latest (March) → it wins.
      completers[3]?.complete(70);
      await Future<void>.delayed(Duration.zero);
      final latest = cubit.state as StatisticsLoaded;
      expect(latest.anchor!.month, 3);
      expect(latest.total, 70, reason: 'only the current generation emits');

      await cubit.close();
    });
  });

  // ---------------------------------------------------------------------------
  // Goal-met into the calendar marks (Stage 3 / TC-G-MARK-001/002, TC-G-CAL-003
  // tri-state with real data): the cubit watches watchDailyGoal() and produces
  // StatisticsLoaded.metByDate (the widget does NO isMet itself). Today is
  // tri-state — never ✗ — when not-yet-met. Clock anchored 2026-06-01.
  // ---------------------------------------------------------------------------
  group('StatisticsCubit — goal marks (metByDate)', () {
    Goal goal(int target) => Goal(
          period: Goal.dailyPeriod,
          targetPages: target,
          createdAt: DateTime(2026, 6, 1),
          updatedAt: DateTime(2026, 6, 1),
        );

    test('TC-G-MARK-002: no goal set ⇒ metByDate is null (no marks)', () async {
      stub(period: Period.day, total: 45, series: daySeries(), bd: breakdown());
      final cubit = build();
      streakCtrl.add(3);
      await Future<void>.delayed(Duration.zero);

      final s = cubit.state as StatisticsLoaded;
      expect(s.metByDate, isNull, reason: 'no goal → no marks');
      await cubit.close();
    });

    test(
        'TC-G-MARK-001 + tri-state: a goal makes marks appear; past-miss=false, '
        'today-not-yet=null (never ✗)', () async {
      // 05-31 = 20 (a PAST day, < 50 → miss=false); 06-01 = 45 (TODAY, < 50 →
      // neutral null, never ✗). The earlier zero days are past misses (false).
      stub(period: Period.day, total: 45, series: daySeries(), bd: breakdown());
      final cubit = build();
      streakCtrl.add(3);
      await Future<void>.delayed(Duration.zero);
      // Initially no goal → no marks.
      expect((cubit.state as StatisticsLoaded).metByDate, isNull);

      // Set a goal of 50 → the stream emits → marks appear.
      goalCtrl.add(goal(50));
      await Future<void>.delayed(Duration.zero);

      final marks = (cubit.state as StatisticsLoaded).metByDate!;
      expect(marks['2026-05-31'], isFalse, reason: 'past 20 < 50 → ✗');
      expect(
        marks['2026-06-01'],
        isNull,
        reason: 'today 45 < 50 → neutral, never ✗',
      );
      // An earlier zero past day is a miss.
      expect(marks['2026-05-30'], isFalse);
      await cubit.close();
    });

    test('tri-state: a met past day is true; today met is true', () async {
      // 05-31 = 20 (past, >= 10 → met=true); 06-01 = 45 (today, >= 10 → true).
      stub(period: Period.day, total: 45, series: daySeries(), bd: breakdown());
      final cubit = build();
      streakCtrl.add(3);
      await Future<void>.delayed(Duration.zero);
      goalCtrl.add(goal(10));
      await Future<void>.delayed(Duration.zero);

      final marks = (cubit.state as StatisticsLoaded).metByDate!;
      expect(marks['2026-05-31'], isTrue, reason: 'past 20 >= 10 → ✓');
      expect(marks['2026-06-01'], isTrue, reason: 'today 45 >= 10 → ✓');
      expect(marks['2026-05-30'], isFalse, reason: 'past 0 < 10 → ✗');
      await cubit.close();
    });

    test('TC-G-MARK-002: clearing the goal removes the marks (metByDate→null)',
        () async {
      stub(period: Period.day, total: 45, series: daySeries(), bd: breakdown());
      final cubit = build();
      streakCtrl.add(3);
      await Future<void>.delayed(Duration.zero);

      goalCtrl.add(goal(50));
      await Future<void>.delayed(Duration.zero);
      expect((cubit.state as StatisticsLoaded).metByDate, isNotNull);

      // Clear → the stream emits null → marks gone, counts retained.
      goalCtrl.add(null);
      await Future<void>.delayed(Duration.zero);
      final s = cubit.state as StatisticsLoaded;
      expect(s.metByDate, isNull, reason: 'cleared goal → no marks');
      expect(s.series, daySeries(), reason: 'counts unchanged');
      await cubit.close();
    });

    test('a future day of the current month is neutral (null), never ✗',
        () async {
      // June month series with a future day (06-02) at 0 pages; clock = 06-01.
      stub(
        period: Period.day,
        total: 0,
        series: [
          DayPages(DateTime(2026, 6, 1), 0),
          DayPages(DateTime(2026, 6, 2), 0), // future
        ],
      );
      final cubit = build();
      streakCtrl.add(0);
      await Future<void>.delayed(Duration.zero);
      goalCtrl.add(goal(50));
      await Future<void>.delayed(Duration.zero);

      final marks = (cubit.state as StatisticsLoaded).metByDate!;
      expect(marks['2026-06-02'], isNull, reason: 'future day → neutral, no ✗');
      await cubit.close();
    });
  });

  // ---------------------------------------------------------------------------
  // Midnight rollover (Stage 3 / AC-G8 / TC-G-ROLL-001): the marks + streak
  // re-anchor "today" at local midnight via the SHARED MidnightScheduler seam
  // (no bespoke Timer). The fake scheduler captures the armed timer; the test
  // fires it after advancing the (mutable) clock.
  // ---------------------------------------------------------------------------
  group('StatisticsCubit — midnight rollover (AC-G8)', () {
    // A mutable clock for the rollover specs (the module-level `clock()` is
    // fixed at the June-1 anchor; here we advance across midnight).
    late DateTime now;
    DateTime rollClock() => now;

    StatisticsCubit buildRoll() => StatisticsCubit(
          repo,
          clock: rollClock,
          scheduler: scheduler,
          observeLifecycle: false,
        );

    test(
        'TC-G-ROLL-001a/c: arms next-LOCAL-midnight via the injected scheduler '
        '(no bespoke Timer); firing it re-anchors "today" and re-arms',
        () async {
      now = DateTime(2026, 6, 15, 23, 59); // late on 06-15
      stub(
        period: Period.day,
        total: 10,
        series: [
          DayPages(DateTime(2026, 6, 15), 10),
          DayPages(DateTime(2026, 6, 16), 0),
        ],
      );
      final cubit = buildRoll();
      streakCtrl.add(1);
      goalCtrl.add(
        Goal(
          period: Goal.dailyPeriod,
          targetPages: 50,
          createdAt: DateTime(2026, 6, 1),
          updatedAt: DateTime(2026, 6, 1),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      // The timer is armed for the START of 06-16 (next local midnight), via
      // the shared seam — not a bespoke Timer.
      final firstTimer = lastTimer!;
      expect(firstTimer.scheduledFor, DateTime(2026, 6, 16));

      // While "today" = 06-15, 06-15 (10 < 50) is today-not-yet → neutral; the
      // future 06-16 is also neutral.
      var marks = (cubit.state as StatisticsLoaded).metByDate!;
      expect(
        marks['2026-06-15'],
        isNull,
        reason: 'today 06-15 not-yet → ✗-free',
      );

      // Cross midnight (foreground) and fire the armed timer.
      now = DateTime(2026, 6, 16, 0, 0, 30);
      firstTimer.fire();
      await Future<void>.delayed(Duration.zero);

      // 06-15 is now a PAST day → it resolves to a definite miss (10 < 50 → ✗);
      // 06-16 is the new "today" → neutral.
      marks = (cubit.state as StatisticsLoaded).metByDate!;
      expect(
        marks['2026-06-15'],
        isFalse,
        reason: '06-15 is now past → definite miss',
      );
      expect(
        marks['2026-06-16'],
        isNull,
        reason: '06-16 is the new today → neutral',
      );

      // A NEW timer was armed for 06-17 and the old one cancelled.
      expect(firstTimer.cancelled, isTrue);
      expect(lastTimer, isNot(same(firstTimer)));
      expect(lastTimer!.scheduledFor, DateTime(2026, 6, 17));

      await cubit.close();
    });

    test('TC-G-ROLL-001b: same-day timer fire is a no-op (today unchanged)',
        () async {
      now = DateTime(2026, 6, 15, 10);
      stub(
        period: Period.day,
        total: 10,
        series: [DayPages(DateTime(2026, 6, 15), 10)],
      );
      final cubit = buildRoll();
      streakCtrl.add(1);
      await Future<void>.delayed(Duration.zero);

      // Fire the timer WITHOUT advancing the clock past midnight — a no-op
      // (the civil day did not change), so no extra re-subscribe.
      lastTimer!.fire();
      await Future<void>.delayed(Duration.zero);

      // Only the initial subscribe queried (the same-day fire didn't re-query).
      verify(
        () => repo.totalForPeriod(Period.day, anchor: any(named: 'anchor')),
      ).called(1);
      await cubit.close();
    });
  });
}
