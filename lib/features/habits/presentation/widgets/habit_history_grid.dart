import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/utils/date_range.dart';
import '../../domain/habit_day.dart';
import 'habit_day_cell.dart';

/// A weekday-aligned ✓/✗ calendar of a habit's history, used on the detail page
/// (CEO P-4). Columns are the seven weekdays (Monday-first, matching
/// `kFirstDayOfWeek`); each [HabitDay] sits in its weekday column, with leading
/// blanks so the first day aligns under the right weekday.
///
/// Rendering is fully delegated to [HabitDayCell], so the tri-state today rule
/// (met / today-not-yet-neutral / past-miss) and the per-cell `Semantics`
/// labels are identical to the tile's run (ACH-14 / TC-HWID-GRID-002/003). The
/// grid is **read-only** — no tap toggles a day; completion comes from logging.
class HabitHistoryGrid extends StatelessWidget {
  const HabitHistoryGrid({required this.days, super.key});

  /// The ✓/✗ days to render, ascending (the cubit's zero-filled grid).
  final List<HabitDay> days;

  /// Mon…Sun column headers (Monday-first to match `kFirstDayOfWeek`).
  static const List<String> _weekdayLabels = [
    'M',
    'T',
    'W',
    'T',
    'F',
    'S',
    'S',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Leading blanks so the first day lands under its weekday. weekday: Mon=1…
    // Sun=7; with a Monday-first axis the offset is (weekday - Monday).
    final leadingBlanks =
        days.isEmpty ? 0 : (days.first.date.weekday - kFirstDayOfWeek);

    final cells = <Widget>[
      for (var i = 0; i < leadingBlanks; i++) const SizedBox.shrink(),
      for (final day in days)
        HabitDayCell(
          key: Key('grid_cell_${day.date.toIso8601String()}'),
          day: day,
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (final label in _weekdayLabels)
              Expanded(
                child: Center(
                  child: Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        GridView.count(
          key: const Key('habit_history_grid'),
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: AppSpacing.xs,
          crossAxisSpacing: AppSpacing.xs,
          children: cells,
        ),
      ],
    );
  }
}
