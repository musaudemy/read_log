import '../../../core/utils/date_range.dart';
import '../../../core/utils/result.dart';
import 'habit.dart';
import 'habit_day.dart';

/// The habits data contract consumed by the presentation layer.
///
/// Two surfaces:
///  * **CRUD + list** (SP-H1) — create/edit/archive/delete + the active/all
///    watch streams.
///  * **Derived read-paths** (SP-H2) — the ✓/✗ history grid and current/best
///    streak, computed over `ReadingEntryDao` + `HabitEngine` (there is no
///    stored per-day check-in; everything derives from the reading data).
///
/// Read paths expose reactive `Stream`s (Drift `.watch()`), so the UI updates
/// live on any write. Write paths return a [Result] so failures arrive as
/// named [Failure]s, never raw Drift exceptions.
abstract interface class HabitRepository {
  /// Active (un-archived) habits, ordered by `sortOrder`; emits on every
  /// write (ACH-03).
  Stream<List<Habit>> watchActiveHabits();

  /// Every habit (active + archived), ordered by `sortOrder`.
  Stream<List<Habit>> watchAllHabits();

  /// One-shot read of a habit, or `null` if it no longer exists.
  Future<Habit?> getHabit(int id);

  /// A single habit by id (or `null` if deleted), reactively.
  Stream<Habit?> watchHabit(int id);

  /// Creates a new habit (appended at the end via `sortOrder`); on success
  /// returns the assigned id (ACH-01).
  Future<Result<int>> addHabit({
    required String name,
    required HabitType type,
    int? targetPages,
    required DateTime now,
  });

  /// Updates an existing habit's editable fields (name/type/target). Validates
  /// the `(type, target)` shape before writing (ACH-01/02).
  Future<Result<void>> updateHabit(Habit habit);

  /// Soft-archives the habit (keeps history, hides from the active list); [at]
  /// is the archive instant (ACH-02).
  Future<Result<void>> archiveHabit(int id, {required DateTime at});

  /// Restores an archived habit to the active list (ACH-02).
  Future<Result<void>> unarchiveHabit(int id);

  /// Permanently deletes a habit (ACH-02).
  Future<Result<void>> deleteHabit(int id);

  // ---- Derived read-paths (SP-H2) ------------------------------------------

  /// Reactive ✓/✗ history grid for [habit] over [range]: one [HabitDay] per
  /// civil day (zero-filled, ascending), `met` derived by `HabitEngine.isMet`
  /// from that day's **total** pages read across all books. The day equal to
  /// the injected clock's civil date is flagged `isToday` so the UI can render
  /// the today cell **neutral** when not-yet-met (tri-state, ACH-14). An
  /// archived habit's grid is bounded at `archivedAt` (no later days).
  ///
  /// [categoryId] is a forward-compatible hook — **always `null` this
  /// iteration**, in which case the day total is the global SUM. Re-emits on
  /// every relevant page write (ACH-12).
  Stream<List<HabitDay>> watchHistory(
    Habit habit,
    DateRange range, {
    int? categoryId,
  });

  /// Reactive **current** streak for [habit]: consecutive met-days ending today
  /// (if today is met) else yesterday. Computed as
  /// `ProgressEngine.currentStreak(metDates, today)` where `metDates` are the
  /// grid days with `met == true` — **never** the raw entry dates (a
  /// `count` habit read under target must NOT count, ACH-13/NF2). Re-emits live.
  Stream<int> watchCurrentStreak(Habit habit, {int? categoryId});

  /// The habit's **best** (longest) streak over its history — the longest run
  /// of consecutive met-days, via `HabitEngine.bestStreak(metDates)`.
  Future<int> bestStreak(Habit habit, {int? categoryId});
}
