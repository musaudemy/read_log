import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/utils/date_range.dart';
import '../../../../core/utils/date_x.dart';

/// The **Day** view's body: a weekday-aligned month calendar (Monday-first,
/// matching [kFirstDayOfWeek]). Each real day cell shows its day-of-month + the
/// pages read that day; blank padding cells render nothing. With a goal set
/// (via [metByDate]) each past/today cell also carries a tri-state mark
/// (✓ met / today-neutral / past-✗) — the same rule the old `HabitHistoryGrid`
/// used (D-GOAL-MET).
///
/// **Always renders (D-EMPTY):** a zero-reading month still shows the real
/// all-zero calendar — the calendar is meaningful at zero, which is *why* the
/// app swapped the bar chart for it. Do **not** replace it with an
/// `EmptyState.stats()` placeholder.
///
/// Pure presentation: page counts come from [pagesByDate] (looked up from the
/// cubit's zero-filled `series`), goal marks from [metByDate]; no business math
/// here. Read-only — no cell is tappable (completion comes from reading, like
/// the old grid).
class MonthCalendarView extends StatelessWidget {
  const MonthCalendarView({
    required this.grid,
    required this.pagesByDate,
    this.monthLabel,
    this.monthTotal,
    this.metByDate,
    super.key,
  });

  /// The Mon-first month grid (one cell per slot, incl. leading/trailing
  /// blanks) from `DateRange.monthGridDays` / the cubit's `monthGrid`.
  final List<MonthGridCell> grid;

  /// Pages read per civil day (ISO `yyyy-MM-dd` → pages). Days absent from the
  /// map render `0`. Built from the cubit's zero-filled per-day series.
  final Map<String, int> pagesByDate;

  /// Header label for the anchored month (e.g. `June 2026`). Optional so the
  /// view renders standalone in tests; omitted ⇒ no header row.
  final String? monthLabel;

  /// The month's total pages, shown beside [monthLabel] in the header.
  final int? monthTotal;

  /// Optional goal-met lookup (ISO `yyyy-MM-dd` → tri-state):
  ///  * `null` map (the default) ⇒ **no goal** → counts only, no marks;
  ///  * a present map ⇒ per-day `true` (met) / `false` (missed) / `null`
  ///    (today-not-yet → neutral, never ✗).
  ///
  /// Stage 3 wires the real goal-met data; this step passes `null`.
  final Map<String, bool?>? metByDate;

  /// Mon…Sun column headers (Monday-first to match [kFirstDayOfWeek]).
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (monthLabel != null) ...[
          _Header(label: monthLabel!, total: monthTotal ?? 0),
          const SizedBox(height: AppSpacing.md),
        ],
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
          key: const Key('month_calendar_grid'),
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: AppSpacing.xs,
          crossAxisSpacing: AppSpacing.xs,
          children: [
            for (final cell in grid)
              if (cell.isBlank)
                const SizedBox.shrink()
              else
                _DayCell(
                  key: Key('day_cell_${civilDate(cell.date!)}'),
                  date: cell.date!,
                  pages: pagesByDate[civilDate(cell.date!)] ?? 0,
                  met: metByDate?[civilDate(cell.date!)],
                  hasGoal: metByDate != null,
                ),
          ],
        ),
      ],
    );
  }
}

/// The month + month-total header above the grid.
class _Header extends StatelessWidget {
  const _Header({required this.label, required this.total});

  final String label;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pageWord = total == 1 ? 'page' : 'pages';
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          '$total $pageWord',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// One real day cell: day-of-month + pages, plus an optional tri-state goal
/// mark. The tri-state matches the old `HabitDayCell`:
///  * **met** (`met == true`) → a ✓ in the success family;
///  * **today, not yet** (`hasGoal && met == null`) → neutral outline, no mark;
///  * **past miss** (`met == false`) → a muted ✗.
///
/// With no goal ([hasGoal] false) there is no mark and no Semantics status word.
class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.pages,
    required this.met,
    required this.hasGoal,
    super.key,
  });

  final DateTime date;
  final int pages;

  /// Tri-state goal-met for this day, or `null` when no goal is set OR the day
  /// is today-not-yet (neutral). [hasGoal] disambiguates the two `null` cases.
  final bool? met;

  /// Whether a goal is set (drives whether any mark / status word renders).
  final bool hasGoal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final semantic = context.semanticColors;
    final pageWord = pages == 1 ? 'page' : 'pages';

    final Color background;
    final Color foreground;
    final Border? border;
    final IconData? markIcon;
    final String? statusWord;

    if (!hasGoal) {
      // No goal → counts only, no mark.
      background = colorScheme.surfaceContainerHighest;
      foreground = colorScheme.onSurface;
      border = null;
      markIcon = null;
      statusWord = null;
    } else if (met == true) {
      background = semantic.successContainer;
      foreground = semantic.onSuccessContainer;
      border = null;
      markIcon = Icons.check;
      statusWord = 'met';
    } else if (met == null) {
      // Today, not yet met → neutral outline, never ✗.
      background = Colors.transparent;
      foreground = colorScheme.onSurfaceVariant;
      border = Border.all(color: colorScheme.outline);
      markIcon = null;
      statusWord = 'today, not yet';
    } else {
      // Past miss → muted ✗, low emphasis.
      background = colorScheme.surfaceContainerHighest;
      foreground = colorScheme.onSurfaceVariant;
      border = null;
      markIcon = Icons.close;
      statusWord = 'not met';
    }

    final semanticsLabel = statusWord == null
        ? '${civilDate(date)}: $pages $pageWord'
        : '${civilDate(date)}: $pages $pageWord, $statusWord';

    return Semantics(
      label: semanticsLabel,
      container: true,
      // The visible text already conveys day/count; expose one combined node so
      // a screen reader announces the whole cell as a unit (like the old grid).
      child: ExcludeSemantics(
        child: Container(
          decoration: BoxDecoration(
            color: background,
            border: border,
            borderRadius: BorderRadius.circular(AppRadius.small),
          ),
          padding: const EdgeInsets.all(AppSpacing.xs),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                '${date.day}',
                style: theme.textTheme.labelSmall?.copyWith(color: foreground),
              ),
              if (markIcon != null)
                Icon(markIcon, size: AppSpacing.md, color: foreground)
              else
                Text(
                  '$pages',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
