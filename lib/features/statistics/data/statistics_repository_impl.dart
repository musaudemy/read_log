import '../../../core/database/app_database.dart' show GoalRow;
import '../../../core/database/daos/book_dao.dart';
import '../../../core/database/daos/goal_dao.dart';
import '../../../core/database/daos/reading_entry_dao.dart';
import '../../../core/progress/progress_engine.dart';
import '../../../core/utils/date_range.dart';
import '../../../core/utils/date_x.dart';
import '../../../core/utils/failures.dart';
import '../../../core/utils/result.dart';
import '../../../core/utils/zero_fill.dart';
import '../domain/goal.dart';
import '../domain/goal_engine.dart';
import '../domain/statistics_repository.dart';

/// Drift-backed [StatisticsRepository].
///
/// Keeps SQL aggregation in [ReadingEntryDao] and pure math
/// (`pagesReadForDay`, `currentStreak`) in `ProgressEngine`. Here we only map
/// ISO date strings ↔ civil dates, zero-fill the series via the shared
/// [zeroFillByDate] helper (the single `sparse rows → byDate → daysIn`
/// skeleton), and join per-book sums to titles. The reading **goal** methods
/// (schema v8) wrap [GoalDao] and reuse the same zero-fill + `GoalEngine.isMet`
/// for the calendar's per-day marks.
class StatisticsRepositoryImpl implements StatisticsRepository {
  StatisticsRepositoryImpl(
    this._bookDao,
    this._entryDao,
    this._goalDao, {
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final BookDao _bookDao;
  final ReadingEntryDao _entryDao;
  final GoalDao _goalDao;

  /// Injected "now" for the goal write timestamps (parent contract: no hidden
  /// `DateTime.now()` in logic). Production defaults to the wall clock.
  final DateTime Function() _clock;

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
  Future<List<BookDayPages>> seriesByBookForPeriod(
    Period period, {
    required DateTime anchor,
  }) async {
    final range = DateRange.forPeriod(period, anchor: anchor);
    final rows = await _entryDao.sumByBookAndDateInRange(
      civilDate(range.start),
      civilDate(range.endInclusive),
    );
    // Resolve each distinct book's title once (not per row).
    final titles = <int, String>{};
    final result = <BookDayPages>[];
    for (final row in rows) {
      if (!titles.containsKey(row.bookId)) {
        titles[row.bookId] = (await _bookDao.getById(row.bookId))?.title ?? '';
      }
      result.add(
        BookDayPages(
          row.bookId,
          titles[row.bookId]!,
          parseCivilDate(row.date),
          row.pages,
        ),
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

  // ---- Reading goal (schema v8 — goals-and-analytics) -----------------------

  @override
  Stream<Goal?> watchDailyGoal() =>
      _goalDao.watchGoalForPeriod(GoalDao.dailyPeriod).map(_toGoal);

  @override
  Future<Result<void>> setDailyGoal(int targetPages) async {
    // `targetPages >= 1` is a repo/form rule (mirrors `Habit.isValidShape`),
    // NOT a DB CHECK (Eng S5). A failing target writes NOTHING.
    if (targetPages < 1) {
      return const Result.failure(
        ValidationFailure(
          'Daily goal must be at least 1 page.',
          field: 'targetPages',
        ),
      );
    }
    try {
      await _goalDao.setGoalForPeriod(
        period: GoalDao.dailyPeriod,
        targetPages: targetPages,
        now: _clock(),
      );
      return const Result.success(null);
    } catch (error) {
      return Result.failure(DatabaseFailure.from(error));
    }
  }

  @override
  Future<Result<void>> clearDailyGoal() async {
    try {
      await _goalDao.deleteGoalForPeriod(GoalDao.dailyPeriod);
      return const Result.success(null);
    } catch (error) {
      return Result.failure(DatabaseFailure.from(error));
    }
  }

  @override
  Future<List<GoalDayMark>> goalMetByDate(
    Period period, {
    required DateTime anchor,
  }) async {
    final range = DateRange.forPeriod(period, anchor: anchor);
    final rows = await _entryDao.sumByDateInRange(
      civilDate(range.start),
      civilDate(range.endInclusive),
    );
    // Zero-fill every civil day in the range (the shared skeleton) so the
    // calendar axis is continuous.
    final series = zeroFillByDate(rows, range);
    final goal = await _goalDao.getGoalForPeriod(GoalDao.dailyPeriod);
    // No goal ⇒ every day's `met` is null (counts present, no marks); else the
    // single `GoalEngine.isMet` rule decides each day.
    return [
      for (final point in series)
        GoalDayMark(
          point.date,
          point.pages,
          goal == null ? null : GoalEngine.isMet(goal.targetPages, point.pages),
        ),
    ];
  }

  /// Maps a Drift [GoalRow] to the framework-free [Goal] (`null` passthrough).
  Goal? _toGoal(GoalRow? row) => row == null
      ? null
      : Goal(
          period: row.period,
          targetPages: row.targetPages,
          createdAt: row.createdAt,
          updatedAt: row.updatedAt,
        );
}
