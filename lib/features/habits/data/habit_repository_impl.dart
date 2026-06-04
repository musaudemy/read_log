import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/daos/habit_dao.dart';
import '../../../core/database/daos/reading_entry_dao.dart';
import '../../../core/progress/progress_engine.dart';
import '../../../core/utils/date_range.dart';
import '../../../core/utils/date_x.dart';
import '../../../core/utils/failures.dart';
import '../../../core/utils/result.dart';
import '../../../core/utils/zero_fill.dart';
import '../domain/habit.dart';
import '../domain/habit_day.dart';
import '../domain/habit_engine.dart';
import '../domain/habit_repository.dart';

/// Drift-backed [HabitRepository] — both the CRUD/list surface (SP-H1) and the
/// derived ✓/✗ grid + streak read-paths (SP-H2).
///
/// CRUD wraps [HabitDao] and maps `HabitRow` ↔ [Habit] via the single
/// `HabitType.fromStorage` / `.toStorage` mapping (Eng Q-4), validating the
/// `(type, target)` shape before any write so no raw Drift exception reaches
/// the UI.
///
/// The read-paths orchestrate **existing** pieces, adding no new math:
/// `ReadingEntryDao.watchSumByDateInRange` → the shared [zeroFillByDate] helper
/// → `HabitEngine.isMet` per day → `HabitDay`. The current streak reuses
/// `ProgressEngine.currentStreak` over the grid's **met-days** (NOT the raw
/// entry dates — the documented anti-pattern that would over-count a `count`
/// habit, ACH-13/NF2); the best streak reuses `HabitEngine.bestStreak`.
/// Everything anchors on the injected [_clock] (the same app-wide "now" seam
/// `TodayTotalCubit` uses) — no hidden `DateTime.now()`.
class HabitRepositoryImpl implements HabitRepository {
  HabitRepositoryImpl(
    this._dao,
    this._entryDao, {
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final HabitDao _dao;
  final ReadingEntryDao _entryDao;
  final DateTime Function() _clock;

  // ---- Reads (reactive) -----------------------------------------------------

  @override
  Stream<List<Habit>> watchActiveHabits() =>
      _dao.watchActiveHabits().map((rows) => rows.map(_toDomain).toList());

  @override
  Stream<List<Habit>> watchAllHabits() =>
      _dao.watchAllHabits().map((rows) => rows.map(_toDomain).toList());

  @override
  Future<Habit?> getHabit(int id) async {
    final row = await _dao.getById(id);
    return row == null ? null : _toDomain(row);
  }

  @override
  Stream<Habit?> watchHabit(int id) =>
      _dao.watchById(id).map((row) => row == null ? null : _toDomain(row));

  // ---- Writes (Result-returning) -------------------------------------------

  @override
  Future<Result<int>> addHabit({
    required String name,
    required HabitType type,
    int? targetPages,
    required DateTime now,
  }) async {
    // For yes/no a target is meaningless; normalize to null before validating.
    final target = type == HabitType.count ? targetPages : null;
    final invalid = _validateShape(name: name, type: type, targetPages: target);
    if (invalid != null) return Result.failure(invalid);

    try {
      final sortOrder = await _dao.nextSortOrder();
      final id = await _dao.insertHabit(
        HabitsCompanion.insert(
          name: name,
          type: type.toStorage(),
          targetPages: Value(target),
          createdAt: now,
          sortOrder: Value(sortOrder),
        ),
      );
      return Result.success(id);
    } catch (error) {
      return Result.failure(DatabaseFailure.from(error));
    }
  }

  @override
  Future<Result<void>> updateHabit(Habit habit) async {
    final target = habit.type == HabitType.count ? habit.targetPages : null;
    final invalid = _validateShape(
      name: habit.name,
      type: habit.type,
      targetPages: target,
    );
    if (invalid != null) return Result.failure(invalid);

    try {
      await _dao.updateHabit(
        habit.id,
        HabitsCompanion(
          name: Value(habit.name),
          type: Value(habit.type.toStorage()),
          // Always assign so switching count → yes/no clears a stale target.
          targetPages: Value(target),
          categoryId: Value(habit.categoryId),
        ),
      );
      return const Result.success(null);
    } catch (error) {
      return Result.failure(DatabaseFailure.from(error));
    }
  }

  @override
  Future<Result<void>> archiveHabit(int id, {required DateTime at}) async {
    try {
      await _dao.archive(id, at);
      return const Result.success(null);
    } catch (error) {
      return Result.failure(DatabaseFailure.from(error));
    }
  }

  @override
  Future<Result<void>> unarchiveHabit(int id) async {
    try {
      await _dao.unarchive(id);
      return const Result.success(null);
    } catch (error) {
      return Result.failure(DatabaseFailure.from(error));
    }
  }

  @override
  Future<Result<void>> deleteHabit(int id) async {
    try {
      await _dao.deleteHabit(id);
      return const Result.success(null);
    } catch (error) {
      return Result.failure(DatabaseFailure.from(error));
    }
  }

  // ---- Derived read-paths (SP-H2) ------------------------------------------

  @override
  Stream<List<HabitDay>> watchHistory(
    Habit habit,
    DateRange range, {
    int? categoryId,
  }) {
    // categoryId is an inert forward hook this iteration: null ⇒ global SUM, so
    // it does not touch the query. (Future: filter ReadingEntries→Books.)
    final effectiveRange = _boundedRange(habit, range);
    final todayIso = civilDate(_clock());
    return _entryDao
        .watchSumByDateInRange(
          civilDate(effectiveRange.start),
          civilDate(effectiveRange.endInclusive),
        )
        .map((rows) => _gridFrom(habit, effectiveRange, rows, todayIso));
  }

  @override
  Stream<int> watchCurrentStreak(Habit habit, {int? categoryId}) {
    final today = DateRange.startOfDay(_clock());
    // Derive the streak from the SAME met-days the grid shows: build the grid,
    // keep only met days, and reuse ProgressEngine.currentStreak. Feeding raw
    // entry dates here is the anti-pattern that fails TC-HREPO-013.
    return watchHistory(habit, _streakRange(habit), categoryId: categoryId).map(
      (grid) => ProgressEngine.currentStreak(_metDates(grid), today: today),
    );
  }

  @override
  Future<int> bestStreak(Habit habit, {int? categoryId}) async {
    final range = _boundedRange(habit, _streakRange(habit));
    final rows = await _entryDao.sumByDateInRange(
      civilDate(range.start),
      civilDate(range.endInclusive),
    );
    final grid = _gridFrom(habit, range, rows, civilDate(_clock()));
    return HabitEngine.bestStreak(_metDates(grid));
  }

  // ---- Read-path helpers ----------------------------------------------------

  /// Maps the sparse per-day SUM [rows] to a zero-filled ✓/✗ grid for [habit]
  /// over [range]: the shared [zeroFillByDate] skeleton → `HabitEngine.isMet`
  /// per day → [HabitDay], flagging the [todayIso] cell as `isToday` so a
  /// not-yet-met today renders neutral (tri-state, ACH-14). The single place
  /// the grid is built, so the streak and the cells can never disagree.
  List<HabitDay> _gridFrom(
    Habit habit,
    DateRange range,
    List<DatePagesRow> rows,
    String todayIso,
  ) =>
      [
        for (final point in zeroFillByDate(rows, range))
          HabitDay(
            point.date,
            met: HabitEngine.isMet(habit.type, habit.targetPages, point.pages),
            isToday: civilDate(point.date) == todayIso,
          ),
      ];

  /// The civil dates of the grid's **met** cells — the input both streak
  /// computations consume (NOT the raw entry dates).
  Iterable<DateTime> _metDates(Iterable<HabitDay> grid) =>
      grid.where((d) => d.met).map((d) => d.date);

  /// The window streaks are computed over. A streak can only be as long as the
  /// habit's history; bounding from `createdAt` keeps the scan finite while
  /// always covering every possible met-day up to today. (`createdAt`'s civil
  /// day is the earliest a habit can have a streak; reading before it still
  /// counts toward retroactive history, so we start a generous margin earlier —
  /// here the habit's creation day, which precedes any logged reading in
  /// practice; callers needing a fixed view pass an explicit range to
  /// [watchHistory].)
  DateRange _streakRange(Habit habit) {
    final today = DateRange.startOfDay(_clock());
    final created = DateRange.startOfDay(habit.createdAt);
    // Guard against a future-dated createdAt (clock skew): never invert.
    final start = created.isAfter(today) ? today : created;
    return DateRange(start, today);
  }

  /// Clamps [range] so it never extends past the habit's `archivedAt` civil day
  /// (an archived habit shows no days after it was archived, ACH-02 /
  /// TC-HREPO-033). Active habits pass [range] through unchanged.
  DateRange _boundedRange(Habit habit, DateRange range) {
    final archivedAt = habit.archivedAt;
    if (archivedAt == null) return range;
    final bound = DateRange.startOfDay(archivedAt);
    if (!range.endInclusive.isAfter(bound)) return range;
    // If the whole range is after the archive day, collapse to the start day so
    // `daysIn` still yields a valid (possibly single-day) ascending axis.
    final end = bound.isBefore(range.start) ? range.start : bound;
    return DateRange(range.start, end);
  }

  // ---- Validation -----------------------------------------------------------

  /// Returns a [ValidationFailure] if the draft is invalid, else `null`. Reuses
  /// the single shape rule on [Habit]; no bespoke error strings beyond the
  /// field-attached message (Eng Q-3).
  ValidationFailure? _validateShape({
    required String name,
    required HabitType type,
    required int? targetPages,
  }) {
    if (name.trim().isEmpty) {
      return const ValidationFailure('Name is required.', field: 'name');
    }
    if (!Habit.isValidShape(type, targetPages)) {
      return const ValidationFailure(
        'Enter a daily page target of at least 1.',
        field: 'targetPages',
      );
    }
    return null;
  }

  // ---- Mapping --------------------------------------------------------------

  Habit _toDomain(HabitRow row) => Habit(
        id: row.id,
        name: row.name,
        type: HabitType.fromStorage(row.type),
        targetPages: row.targetPages,
        createdAt: row.createdAt,
        archivedAt: row.archivedAt,
        sortOrder: row.sortOrder,
        categoryId: row.categoryId,
      );
}
