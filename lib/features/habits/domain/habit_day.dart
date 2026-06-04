import 'package:equatable/equatable.dart';

/// One cell of a habit's ✓/✗ history grid: a civil [date] and whether the habit
/// was [met] that day (derived by `HabitEngine.isMet` from the day's total
/// pages — there is no stored check-in).
///
/// The [isToday] flag carries the **tri-state today rule** (ACH-14) into the UI
/// without the widget re-deriving "today": the grid distinguishes
///  * **met** (`met == true`) → ✓,
///  * **today-not-yet-met** (`met == false && isToday`) → **neutral, never ✗**,
///  * **past-miss** (`met == false && !isToday`) → ✗.
///
/// The today cell and the current streak both read the *same* `met(today)`
/// boolean (the repository computes it once), so they can never disagree.
///
/// [Equatable] so an unchanged grid compares equal and suppresses needless
/// rebuilds (mirrors `DayPages`).
class HabitDay extends Equatable {
  const HabitDay(this.date, {required this.met, this.isToday = false});

  /// Civil date of this cell (local midnight).
  final DateTime date;

  /// Whether the habit was met on [date] (`HabitEngine.isMet`).
  final bool met;

  /// Whether [date] is the injected "today". When `true` and [met] is `false`,
  /// the cell renders **neutral** (the day has not passed yet) rather than ✗.
  final bool isToday;

  @override
  List<Object?> get props => [date, met, isToday];
}
