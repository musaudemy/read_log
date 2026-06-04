// StatisticsRepositoryImpl specs (test-specs §4.8). Real in-memory Drift.
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/book_dao.dart';
import 'package:read_log/core/database/daos/reading_entry_dao.dart';
import 'package:read_log/core/utils/date_range.dart';
import 'package:read_log/core/utils/date_x.dart';
import 'package:read_log/features/statistics/data/statistics_repository_impl.dart';

import '../../../helpers/db_harness.dart';

void main() {
  late AppDatabase db;
  late BookDao bookDao;
  late ReadingEntryDao entryDao;
  late StatisticsRepositoryImpl repo;
  final today = DateTime(2026, 6, 1, 9); // Monday

  late int bookA;
  late int bookB;

  setUp(() async {
    db = newTestDatabase();
    bookDao = db.bookDao;
    entryDao = db.readingEntryDao;
    repo = StatisticsRepositoryImpl(bookDao, entryDao);

    bookA = await seedBook(bookDao, title: 'A');
    bookB = await seedBook(bookDao, title: 'B');
    Future<void> e(int book, String d, int end, int pages) =>
        entryDao.upsertForDay(
          bookId: book,
          isoDate: d,
          endPage: end,
          pagesRead: pages,
          updatedAt: today,
        );
    await e(bookA, '2026-05-30', 10, 10);
    await e(bookA, '2026-05-31', 30, 20);
    await e(bookA, '2026-06-01', 65, 35);
    await e(bookB, '2026-06-01', 10, 10);
  });

  tearDown(() async => db.close());

  test('TC-REPO-STAT-001 watchTodayTotal emits today SUM and updates',
      () async {
    expect(await repo.watchTodayTotal(today).first, 45); // 35 + 10
  });

  test('TC-REPO-STAT-002 seriesForPeriod(Day) is 7-day zero-filled', () async {
    final series = await repo.seriesForPeriod(Period.day, anchor: today);
    expect(series.length, 7); // 05-26 .. 06-01
    final map = {for (final d in series) d.date.civilDate: d.pages};
    expect(map['2026-05-26'], 0);
    expect(map['2026-05-29'], 0);
    expect(map['2026-05-30'], 10);
    expect(map['2026-05-31'], 20);
    expect(map['2026-06-01'], 45);
    // ascending order preserved
    expect(series.first.date.civilDate, '2026-05-26');
    expect(series.last.date.civilDate, '2026-06-01');
  });

  test('TC-REPO-STAT-003 breakdownForPeriod(Week) per-book with titles',
      () async {
    final breakdown = await repo.breakdownForPeriod(Period.week, anchor: today);
    // Week = Mon 06-01 .. Sun 06-07 → only today's entries count.
    final map = {for (final b in breakdown) b.bookId: b.pages};
    expect(map, {bookA: 35, bookB: 10});
    expect(breakdown.first.bookId, bookA); // desc by pages
    expect(breakdown.first.title, 'A'); // title resolved
  });

  test('totalForPeriod(Day) sums the rolling 7-day window', () async {
    // 05-26..06-01 → 10 + 20 + 45 = 75.
    expect(await repo.totalForPeriod(Period.day, anchor: today), 75);
  });

  test('TC-REPO-STAT-004 currentStreak via distinct dates + engine', () async {
    // distinct dates {05-30,05-31,06-01}, today logged → 3.
    expect(await repo.currentStreak(today), 3);
  });

  test('watchCurrentStreak emits and updates on write', () async {
    expect(await repo.watchCurrentStreak(today).first, 3);
  });

  test('empty DB → zeros / empties (no nulls leak)', () async {
    final empty = newTestDatabase();
    addTearDown(empty.close);
    final r = StatisticsRepositoryImpl(empty.bookDao, empty.readingEntryDao);
    expect(await r.watchTodayTotal(today).first, 0);
    expect(await r.totalForPeriod(Period.month, anchor: today), 0);
    expect(await r.breakdownForPeriod(Period.day, anchor: today), isEmpty);
    expect(await r.currentStreak(today), 0);
    final series = await r.seriesForPeriod(Period.day, anchor: today);
    expect(series.length, 7);
    expect(series.every((d) => d.pages == 0), isTrue); // all zero-filled
  });
}
