// StatisticsRepository goal-method specs (TC-G-REPO-001..005). Real in-memory
// Drift (no mocks): the goal round-trip through the repo, the `targetPages >= 1`
// validation, and the per-day goal-met derivation (zero days included, DST-safe).
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/utils/date_range.dart';
import 'package:read_log/core/utils/date_x.dart';
import 'package:read_log/core/utils/failures.dart';
import 'package:read_log/features/statistics/data/statistics_repository_impl.dart';

import '../../../helpers/db_harness.dart';

void main() {
  late StatisticsRepositoryImpl repo;
  late AppDatabase db;

  setUp(() {
    db = newTestDatabase();
    repo = StatisticsRepositoryImpl(
      db.bookDao,
      db.readingEntryDao,
      db.goalDao,
      clock: () => DateTime(2026, 6, 15, 9),
    );
  });
  tearDown(() async => db.close());

  /// Seeds a book + a reading entry of [pages] on [isoDate].
  Future<void> seedEntry(int bookId, String isoDate, int pages) =>
      db.readingEntryDao.upsertForDay(
        bookId: bookId,
        isoDate: isoDate,
        endPage: pages,
        pagesRead: pages,
        updatedAt: DateTime(2026, 6, 15),
      );

  test('TC-G-REPO-001 set/watch/clear daily goal round-trips through the repo',
      () async {
    expect(await repo.watchDailyGoal().first, isNull);

    final setResult = await repo.setDailyGoal(50);
    expect(setResult.isSuccess, isTrue);
    final goal = await repo.watchDailyGoal().first;
    expect(goal, isNotNull);
    expect(goal!.period, 'daily');
    expect(goal.targetPages, 50);

    final clearResult = await repo.clearDailyGoal();
    expect(clearResult.isSuccess, isTrue);
    expect(await repo.watchDailyGoal().first, isNull);
  });

  test('TC-G-REPO-002 per-day goal-met derivation (zero days included)',
      () async {
    final bookId = await seedBook(db.bookDao);
    await seedEntry(bookId, '2026-06-13', 20);
    await seedEntry(bookId, '2026-06-14', 60);
    // 06-15 deliberately has NO entry (zero day).
    await repo.setDailyGoal(50);

    // Anchor at 06-15 so the range (current forPeriod(day) semantics) covers
    // 06-13..06-15, including the zero day 06-15.
    final anchor = DateTime(2026, 6, 15);
    final marks = await repo.goalMetByDate(Period.day, anchor: anchor);
    // Day count == daysIn(range).length.
    final expectedDays =
        DateRange.daysIn(DateRange.forPeriod(Period.day, anchor: anchor))
            .length;
    expect(marks, hasLength(expectedDays));

    final byDate = {for (final m in marks) civilDate(m.date): m.met};
    expect(byDate['2026-06-13'], isFalse); // 20 < 50
    expect(byDate['2026-06-14'], isTrue); // 60 >= 50
    expect(byDate['2026-06-15'], isFalse); // 0 < 50 (zero day present)

    // Page counts present on each day too.
    final pagesByDate = {for (final m in marks) civilDate(m.date): m.pages};
    expect(pagesByDate['2026-06-13'], 20);
    expect(pagesByDate['2026-06-14'], 60);
    expect(pagesByDate['2026-06-15'], 0);
  });

  test('TC-G-REPO-003 setDailyGoal validates targetPages >= 1 (no write)',
      () async {
    for (final bad in [0, -3]) {
      final result = await repo.setDailyGoal(bad);
      expect(result.isFailure, isTrue, reason: 'target $bad rejected');
      expect(result.failureOrNull, isA<ValidationFailure>());
    }
    // No goals row written.
    expect(await repo.watchDailyGoal().first, isNull);
    final count =
        await db.customSelect('SELECT COUNT(*) AS c FROM goals').getSingle();
    expect(count.read<int>('c'), 0);
  });

  test('TC-G-REPO-004 no goal set → derivation yields no marks (met all null)',
      () async {
    final bookId = await seedBook(db.bookDao);
    await seedEntry(bookId, '2026-06-14', 60);
    // No goal set.

    final marks = await repo.goalMetByDate(
      Period.day,
      anchor: DateTime(2026, 6, 14),
    );
    // The day axis is still produced and page counts are present...
    expect(marks, isNotEmpty);
    final byDate = {for (final m in marks) civilDate(m.date): m};
    expect(byDate['2026-06-14']!.pages, 60);
    // ...but every day's `met` is null (no marks).
    expect(marks.every((m) => m.met == null), isTrue);
  });

  test('TC-G-REPO-005 derivation is DST-safe over a spring-forward week',
      () async {
    final bookId = await seedBook(db.bookDao);
    // One entry mid the US spring-forward week (transition is 2026-03-08).
    await seedEntry(bookId, '2026-03-05', 5);
    await repo.setDailyGoal(1);

    // New semantics: Period.week = a 3-month window of whole Mon–Sun weeks
    // ending the anchor's month. Anchoring on 2026-03-08 yields a Jan–Mar window
    // that CONTAINS the spring-forward week (2026-03-02..2026-03-08). The
    // DST-safety contract is that `daysIn` (calendar stepping, not
    // `Duration(days:1)`) emits each civil day of that week exactly once — assert
    // the transition week is present, complete (7 days), and free of skips/dups.
    final marks = await repo.goalMetByDate(
      Period.week,
      anchor: DateTime(2026, 3, 8),
    );
    final allIsoDates = marks.map((m) => civilDate(m.date)).toList();
    // No day in the whole window is skipped or duplicated (DST-safe overall).
    expect(
      allIsoDates.toSet().length,
      allIsoDates.length,
      reason: 'no duplicated civil date across the window',
    );
    // The spring-forward week's 7 civil days are each present exactly once.
    final springWeek = [
      for (var day = 2; day <= 8; day++) '2026-03-0$day',
    ];
    for (final iso in springWeek) {
      expect(
        allIsoDates.where((d) => d == iso).length,
        1,
        reason: 'spring-forward day $iso present exactly once (no skip/dup)',
      );
    }
    // The seeded day is met (5 >= 1); a zero day in the same week is not.
    final metByDate = {for (final m in marks) civilDate(m.date): m.met};
    expect(metByDate['2026-03-05'], isTrue);
    expect(metByDate['2026-03-02'], isFalse);
  });
}
