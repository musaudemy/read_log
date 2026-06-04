import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'habit_dao.g.dart';

/// Data-access object for the [Habits] table.
///
/// Holds only persistence concerns — CRUD, soft-archive, sort ordering and the
/// reactive watch streams that drive the Habits list. All business rules
/// (the "met" rule, streak/grid derivation, validation) live in the domain
/// engine and `HabitRepositoryImpl`; this DAO never derives ✓/✗ itself.
@DriftAccessor(tables: [Habits])
class HabitDao extends DatabaseAccessor<AppDatabase> with _$HabitDaoMixin {
  HabitDao(super.db);

  /// Reactive stream of **active** (un-archived) habits, ordered by
  /// `sortOrder` ascending (stable list order — ACH-03).
  Stream<List<HabitRow>> watchActiveHabits() => (select(habits)
        ..where((h) => h.archivedAt.isNull())
        ..orderBy([(h) => OrderingTerm.asc(h.sortOrder)]))
      .watch();

  /// Reactive stream of every habit (active + archived), ordered by
  /// `sortOrder` ascending. Powers the backup export / archived views.
  Stream<List<HabitRow>> watchAllHabits() =>
      (select(habits)..orderBy([(h) => OrderingTerm.asc(h.sortOrder)])).watch();

  /// One-shot read of every habit row, ordered by id ascending. Used by the
  /// backup export to serialize all habits (SP-H5).
  Future<List<HabitRow>> getAllHabits() =>
      (select(habits)..orderBy([(h) => OrderingTerm.asc(h.id)])).get();

  /// One-shot read of a habit by id, or `null`.
  Future<HabitRow?> getById(int id) =>
      (select(habits)..where((h) => h.id.equals(id))).getSingleOrNull();

  /// Reactive stream of a single habit, or `null` if it no longer exists.
  Stream<HabitRow?> watchById(int id) =>
      (select(habits)..where((h) => h.id.equals(id))).watchSingleOrNull();

  /// Inserts a new habit; returns the assigned id.
  Future<int> insertHabit(HabitsCompanion habit) => into(habits).insert(habit);

  /// Applies a partial update to the habit with [id]. Returns the number of
  /// rows affected. Used for edits and (un)archiving by id.
  Future<int> updateHabit(int id, HabitsCompanion changes) =>
      (update(habits)..where((h) => h.id.equals(id))).write(changes);

  /// Soft-archives the habit with [id] at instant [at] (keeps its history but
  /// hides it from the active list). Returns rows affected.
  Future<int> archive(int id, DateTime at) =>
      updateHabit(id, HabitsCompanion(archivedAt: Value(at)));

  /// Restores an archived habit (clears `archivedAt`). Returns rows affected.
  Future<int> unarchive(int id) =>
      updateHabit(id, const HabitsCompanion(archivedAt: Value(null)));

  /// Deletes the habit with [id]. Returns the number of rows removed.
  Future<int> deleteHabit(int id) =>
      (delete(habits)..where((h) => h.id.equals(id))).go();

  /// Deletes every habit row. Used by the transactional replace-import to wipe
  /// before reinserting (SP-H5).
  Future<int> deleteAllHabits() => delete(habits).go();

  /// The next `sortOrder` to assign (max existing + 1, or 0 for an empty
  /// table) so new habits append to the end of the list (ACH-03).
  Future<int> nextSortOrder() async {
    final maxOrder = habits.sortOrder.max();
    final query = selectOnly(habits)..addColumns([maxOrder]);
    final current = await query.map((row) => row.read(maxOrder)).getSingle();
    return current == null ? 0 : current + 1;
  }
}
