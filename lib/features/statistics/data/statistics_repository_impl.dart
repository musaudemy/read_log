import '../../../core/database/daos/book_dao.dart';
import '../../../core/database/daos/reading_entry_dao.dart';
import '../../../core/progress/progress_engine.dart';
import '../../../core/utils/date_range.dart';
import '../../../core/utils/date_x.dart';
import '../../../core/utils/zero_fill.dart';
import '../domain/statistics_repository.dart';

/// Drift-backed [StatisticsRepository].
///
/// Keeps SQL aggregation in [ReadingEntryDao] and pure math
/// (`pagesReadForDay`, `currentStreak`) in `ProgressEngine`. Here we only map
/// ISO date strings ↔ civil dates, zero-fill the series via the shared
/// [zeroFillByDate] helper (the single `sparse rows → byDate → daysIn` skeleton,
/// also used by `HabitRepositoryImpl.watchHistory`), and join per-book sums to
/// titles.
class StatisticsRepositoryImpl implements StatisticsRepository {
  StatisticsRepositoryImpl(this._bookDao, this._entryDao);

  final BookDao _bookDao;
  final ReadingEntryDao _entryDao;

  @override
  Stream<int> watchTodayTotal(DateTime now) {
    final iso = civilDate(now);
    return _entryDao.watchSumPagesInRange(iso, iso);
  }

  @override
  Future<int> totalForPeriod(Period period, {required DateTime anchor}) {
    final range = DateRange.forPeriod(period, anchor: anchor);
    return _entryDao.sumPagesInRange(
      civilDate(range.start),
      civilDate(range.endInclusive),
    );
  }

  @override
  Future<List<DayPages>> seriesForPeriod(
    Period period, {
    required DateTime anchor,
  }) async {
    final range = DateRange.forPeriod(period, anchor: anchor);
    final rows = await _entryDao.sumByDateInRange(
      civilDate(range.start),
      civilDate(range.endInclusive),
    );
    // Zero-fill every civil day in the range (shared skeleton) so the chart
    // axis is continuous, then map to the statistics domain type.
    return [
      for (final point in zeroFillByDate(rows, range))
        DayPages(point.date, point.pages),
    ];
  }

  @override
  Future<List<BookPages>> breakdownForPeriod(
    Period period, {
    required DateTime anchor,
  }) async {
    final range = DateRange.forPeriod(period, anchor: anchor);
    final rows = await _entryDao.sumByBookInRange(
      civilDate(range.start),
      civilDate(range.endInclusive),
    );
    final result = <BookPages>[];
    for (final row in rows) {
      final book = await _bookDao.getById(row.bookId);
      result.add(
        BookPages(row.bookId, book?.title ?? '', row.pages),
      );
    }
    return result;
  }

  @override
  Future<int> currentStreak(DateTime now) async {
    final isoDates = await _entryDao.distinctEntryDates();
    return ProgressEngine.currentStreak(
      isoDates.map(parseCivilDate),
      today: now,
    );
  }

  @override
  Stream<int> watchCurrentStreak(DateTime now) =>
      _entryDao.watchDistinctEntryDates().map(
            (isoDates) => ProgressEngine.currentStreak(
              isoDates.map(parseCivilDate),
              today: now,
            ),
          );
}
