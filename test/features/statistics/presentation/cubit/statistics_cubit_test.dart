// StatisticsCubit specs — test-specs §5.5 (TC-BLOC-STAT-001..008).
//
// Mocks the StatisticsRepository. total/series/breakdown are one-shot Futures;
// the streak is the reactive trigger (a test-owned StreamController) that also
// makes the whole screen live. Clock injected (anchor 2026-06-01). All states
// are Equatable so identical re-queries don't re-emit.
import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/utils/date_range.dart';
import 'package:read_log/features/statistics/domain/statistics_repository.dart';
import 'package:read_log/features/statistics/presentation/cubit/statistics_cubit.dart';

import '../../../../helpers/mocks.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  // Anchor: Monday 2026-06-01, 09:00.
  final anchor = DateTime(2026, 6, 1, 9);
  DateTime clock() => anchor;

  late MockStatisticsRepository repo;
  late StreamController<int> streakCtrl;

  setUp(() {
    repo = MockStatisticsRepository();
    streakCtrl = StreamController<int>.broadcast();
    when(() => repo.watchCurrentStreak(any()))
        .thenAnswer((_) => streakCtrl.stream);
  });

  tearDown(() async {
    await streakCtrl.close();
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

  /// Stubs the three one-shot queries for [period].
  void stub({
    required Period period,
    required int total,
    required List<DayPages> series,
    List<BookPages> bd = const [],
  }) {
    when(() => repo.totalForPeriod(period, anchor: any(named: 'anchor')))
        .thenAnswer((_) async => total);
    when(() => repo.seriesForPeriod(period, anchor: any(named: 'anchor')))
        .thenAnswer((_) async => series);
    when(() => repo.breakdownForPeriod(period, anchor: any(named: 'anchor')))
        .thenAnswer((_) async => bd);
  }

  StatisticsCubit build({Period initial = Period.day}) =>
      StatisticsCubit(repo, clock: clock, initialPeriod: initial);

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
      expect: () => [
        StatisticsLoaded(
          period: Period.day,
          series: daySeries(),
          total: 45,
          breakdown: breakdown(),
          streak: 3,
        ),
      ],
      verify: (cubit) {
        final s = cubit.state as StatisticsLoaded;
        // Zero-filled: 05-26..05-30 are 0, then 20, then 45.
        expect(s.series.map((d) => d.pages).toList(), [0, 0, 0, 0, 0, 20, 45]);
        expect(s.total, 45);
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
      // Exactly ONE Loaded emission despite two identical streak ticks.
      expect: () => [
        StatisticsLoaded(
          period: Period.day,
          series: daySeries(),
          total: 45,
          breakdown: breakdown(),
          streak: 3,
        ),
      ],
    );
  });
}
