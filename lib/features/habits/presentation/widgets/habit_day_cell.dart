import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/utils/date_x.dart';
import '../../domain/habit_day.dart';

/// The single source of truth for how one ✓/✗/neutral [HabitDay] cell looks and
/// announces itself — reused by both the tile's flat run and the detail grid so
/// the tri-state rendering (ACH-14) can never drift between the two.
///
/// Tri-state (read straight off [HabitDay], never re-derived here):
///  * **met** → a ✓ in the success family;
///  * **today, not yet met** (`isToday && !met`) → a **neutral** outline (the
///    day hasn't passed — never a red ✗);
///  * **past miss** (`!isToday && !met`) → a **muted** ✗ (not alarming).
///
/// Read-only: there is no `onTap` — completion comes from the logging pages, not
/// from tapping the grid (CEO P-1 / D-1). A `Semantics` label like
/// "2026-06-13: met" makes every cell screen-reader reachable (TC-HWID-GRID-003).
class HabitDayCell extends StatelessWidget {
  const HabitDayCell({required this.day, this.size = 28, super.key});

  /// The day to render (carries `met` + `isToday`).
  final HabitDay day;

  /// Edge length of the square cell.
  final double size;

  /// The accessibility status word for [day]'s tri-state.
  static String statusWord(HabitDay day) {
    if (day.met) return 'met';
    if (day.isToday) return 'today, not yet';
    return 'not met';
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final semantic = context.semanticColors;
    final isTodayPending = day.isToday && !day.met;

    final Color background;
    final Color foreground;
    final Border? border;
    final IconData? icon;

    if (day.met) {
      background = semantic.successContainer;
      foreground = semantic.onSuccessContainer;
      border = null;
      icon = Icons.check;
    } else if (isTodayPending) {
      // Neutral: the day is still open. An outlined, empty cell — never ✗.
      background = Colors.transparent;
      foreground = colorScheme.onSurfaceVariant;
      border = Border.all(color: colorScheme.outline);
      icon = null;
    } else {
      // Past miss — muted, low-emphasis so a gap doesn't read as alarming.
      background = colorScheme.surfaceContainerHighest;
      foreground = colorScheme.onSurfaceVariant;
      border = null;
      icon = Icons.close;
    }

    return Semantics(
      label: '${civilDate(day.date)}: ${statusWord(day)}',
      container: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: background,
          border: border,
          borderRadius: BorderRadius.circular(AppRadius.small),
        ),
        alignment: Alignment.center,
        child: icon == null
            ? null
            : Icon(icon, size: size * 0.6, color: foreground),
      ),
    );
  }
}
