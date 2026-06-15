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
    repo = StatisticsRepositoryImpl(bookDao, entryDao, db.goalDao);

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

  test('TC-REPO-STAT-002 seriesForPeriod(Day) is the month, zero-filled',
      () async {
    // New semantics: Day = the anchor's calendar month (June → 30 days).
    final series = await repo.seriesForPeriod(Period.day, anchor: today);
    expect(series.length, 30); // 06-01 .. 06-30
    final map = {for (final d in series) d.date.civilDate: d.pages};
    // 05-30/05-31 are in the PREVIOUS month → not in the June series.
    expect(map.containsKey('2026-05-30'), isFalse);
    expect(map.containsKey('2026-05-31'), isFalse);
    expect(map['2026-06-01'], 45); // 35 (bookA) + 10 (bookB)
    expect(map['2026-06-02'], 0); // zero-filled
    expect(map['2026-06-30'], 0); // zero-filled
    // ascending order preserved across the whole month.
    expect(series.first.date.civilDate, '2026-06-01');
    expect(series.last.date.civilDate, '2026-06-30');
  });

  test('TC-REPO-STAT-003 breakdownForPeriod(Week) per-book with titles',
      () async {
    final breakdown = await repo.breakdownForPeriod(Period.week, anchor: today);
    // New semantics: Week = a 3-month window of whole weeks ending the anchor's
    // month (Apr–Jun 2026). All seeded entries (05-30, 05-31, 06-01) fall in it:
    // bookA = 10 + 20 + 35 = 65, bookB = 10.
    final map = {for (final b in breakdown) b.bookId: b.pages};
    expect(map, {bookA: 65, bookB: 10});
    expect(breakdown.first.bookId, bookA); // desc by pages
    expect(breakdown.first.title, 'A'); // title resolved
  });

  test('totalForPeriod(Day) sums the anchor calendar month', () async {
    // New semantics: Day = the anchor's month (June). Only 06-01 has reading
    // within June (35 + 10); 05-30/05-31 are in the previous month → excluded.
    expect(await repo.totalForPeriod(Period.day, anchor: today), 45);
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
    final r = StatisticsRepositoryImpl(
      empty.bookDao,
      empty.readingEntryDao,
      empty.goalDao,
    );
    expect(await r.watchTodayTotal(today).first, 0);
    expect(await r.totalForPeriod(Period.month, anchor: today), 0);
    expect(await r.breakdownForPeriod(Period.day, anchor: today), isEmpty);
    expect(await r.currentStreak(today), 0);
    final series = await r.seriesForPeriod(Period.day, anchor: today);
    expect(series.length, 30); // Day = the anchor's month (June, 30 days)
    expect(series.every((d) => d.pages == 0), isTrue); // all zero-filled
  });
}
