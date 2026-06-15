import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'goal_dao.g.dart';

/// Data-access object for the period-keyed [Goals] table (schema v8 — the
/// goals-and-analytics refactor that replaced Habits).
///
/// Holds only persistence concerns: a period-keyed UPSERT, the reactive watch,
/// one-shot reads, delete, and a backup/one-shot `getAllGoals`. The single
/// "met" rule (`GoalEngine.isMet`) and the `targetPages >= 1` validation live
/// in the domain engine / `StatisticsRepository`; this DAO derives nothing and
/// validates nothing — it stores whatever it is given.
@DriftAccessor(tables: [Goals])
class GoalDao extends DatabaseAccessor<AppDatabase> with _$GoalDaoMixin {
  GoalDao(super.db);

  /// The stable token for the (only-for-now) daily goal period.
  static const String dailyPeriod = 'daily';

  /// Reactive single goal for [period] (`null` until one is set; re-emits on
  /// every [setGoalForPeriod]/[deleteGoalForPeriod]). The statistics repo watches
  /// the daily row.
  Stream<GoalRow?> watchGoalForPeriod(String period) =>
      (select(goals)..where((g) => g.period.equals(period)))
          .watchSingleOrNull();

  /// One-shot read of the goal for [period], or `null` if none is set.
  Future<GoalRow?> getGoalForPeriod(String period) =>
      (select(goals)..where((g) => g.period.equals(period))).getSingleOrNull();

  /// Inserts or overwrites the single goal row for [period] (UPSERT keyed on the
  /// UNIQUE `period`). Idempotent — re-setting keeps exactly one row per period
  /// (conflict-targets the unique `period` column), so a second `'daily'` row is
  /// never created. [createdAt] is preserved across updates: the `DoUpdate` only
  /// writes `targetPages`/`updatedAt`.
  Future<void> setGoalForPeriod({
    required String period,
    required int targetPages,
    required DateTime now,
  }) =>
      into(goals).insert(
        GoalsCompanion.insert(
          period: period,
          targetPages: targetPages,
          createdAt: now,
          updatedAt: now,
        ),
        onConflict: DoUpdate(
          (_) => GoalsCompanion(
            targetPages: Value(targetPages),
            updatedAt: Value(now),
          ),
          target: [goals.period],
        ),
      );

  /// Deletes the goal row for [period] (clears the goal). Idempotent — deleting
  /// a non-existent period is a no-op. Returns the number of rows removed.
  Future<int> deleteGoalForPeriod(String period) =>
      (delete(goals)..where((g) => g.period.equals(period))).go();

  /// One-shot read of every goal row, ordered by id ascending. Used by the
  /// backup export / any one-shot caller.
  Future<List<GoalRow>> getAllGoals() =>
      (select(goals)..orderBy([(g) => OrderingTerm.asc(g.id)])).get();
}
