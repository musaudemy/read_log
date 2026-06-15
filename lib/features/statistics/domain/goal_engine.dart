/// The pure, framework-free "goal met" rule (schema v8 — goals-and-analytics).
///
/// This is the **single** definition of "a reading goal was met on a day"
/// (AC-G3) — it replaces the deleted habit "count" rule (the goal rule carries
/// no habit-type and no nullable target — that surface is gone with the old
/// habits feature). Kept as a named static even though trivial: it is grep-gated
/// to exactly one definition (`goal_engine_grep_test.dart`), so inlining a bare
/// `>=` in the repository would defeat the single-source rule (Eng A1).
///
/// Pure: no Flutter/Drift import and no wall-clock read — trivially testable and
/// auto-covered by the `statistics/domain` purity gate.
abstract final class GoalEngine {
  const GoalEngine._();

  /// Whether a day with [dayTotal] pages read meets the goal of [targetPages].
  ///
  /// The rule is `dayTotal >= targetPages` (the `>=`, not `>`: a day reaching
  /// exactly the target is met). `targetPages >= 1` is guaranteed by the
  /// repo/form validation, so a degenerate `targetPages == 0` never reaches here
  /// in production (where `0 >= 0 == true` would be vacuously met).
  static bool isMet(int targetPages, int dayTotal) => dayTotal >= targetPages;
}
