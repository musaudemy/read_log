import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/utils/date_range.dart';
import '../../../../core/utils/date_x.dart';

/// The **Day** view's body: a weekday-aligned month calendar (Monday-first,
/// matching [kFirstDayOfWeek]). Each real day cell shows its day-of-month + the
/// pages read that day (the count is the prominent figure — bigger, bold, and
/// accent-colored when there was reading). [today] is marked with a distinct
/// ring, and **future** days render blank (no `0` ahead of today). With a goal
/// set (via [metByDate]) each past/today cell also carries a tri-state mark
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
    this.today,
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
  final Map<String, bool?>? metByDate;

  /// "Today" — its cell is ringed distinctly and every day strictly **after** it
  /// renders blank (no `0` for days that haven't happened). `null` ⇒ no
  /// today-marking / no future-blanking (e.g. a standalone test).
  final DateTime? today;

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
    final todayStart =
        today == null ? null : DateTime(today!.year, today!.month, today!.day);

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
                  isToday: todayStart != null && cell.date! == todayStart,
                  isFuture:
                      todayStart != null && cell.date!.isAfter(todayStart),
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

/// One real day cell: a small day-of-month label above the prominent **pages
/// count** (bigger, bold, accent-colored when > 0), or — with a goal set — a
/// tri-state goal mark in place of the count:
///  * **met** (`met == true`) → a ✓ in the success family;
///  * **today, not yet** (`hasGoal && met == null`) → neutral, no mark;
///  * **past miss** (`met == false`) → a muted ✗.
///
/// [isToday] rings the cell distinctly; [isFuture] renders the cell blank below
/// the day number (no `0` for a day that hasn't happened).
class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.pages,
    required this.met,
    required this.hasGoal,
    required this.isToday,
    required this.isFuture,
    super.key,
  });

  final DateTime date;
  final int pages;

  /// Tri-state goal-met for this day, or `null` when no goal is set OR the day
  /// is today-not-yet (neutral). [hasGoal] disambiguates the two `null` cases.
  final bool? met;

  /// Whether a goal is set (drives whether any mark / status word renders).
  final bool hasGoal;

  /// Whether this cell is "today" (a distinct ring + accented day number).
  final bool isToday;

  /// Whether this day is strictly after today (renders blank — no `0`).
  final bool isFuture;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final semantic = context.semanticColors;
    final pageWord = pages == 1 ? 'page' : 'pages';

    Color background;
    Color dayColor;
    Border? border;
    IconData? markIcon;
    String? statusWord;

    if (isFuture) {
      // A day that hasn't happened — neutral, no count, no mark.
      background = colorScheme.surfaceContainerHighest;
      dayColor = colorScheme.onSurfaceVariant;
      border = null;
      markIcon = null;
      statusWord = null;
    } else if (!hasGoal) {
      background = colorScheme.surfaceContainerHighest;
      dayColor = colorScheme.onSurfaceVariant;
      border = null;
      markIcon = null;
      statusWord = null;
    } else if (met == true) {
      background = semantic.successContainer;
      dayColor = semantic.onSuccessContainer;
      border = null;
      markIcon = Icons.check;
      statusWord = 'met';
    } else if (met == null) {
      // Today, not yet met → neutral, never ✗ (the today ring is added below).
      background = colorScheme.surfaceContainerHighest;
      dayColor = colorScheme.onSurfaceVariant;
      border = null;
      markIcon = null;
      statusWord = 'today, not yet';
    } else {
      // Past miss → muted ✗, low emphasis.
      background = colorScheme.surfaceContainerHighest;
      dayColor = colorScheme.onSurfaceVariant;
      border = null;
      markIcon = Icons.close;
      statusWord = 'not met';
    }

    // The today ring takes visual precedence over a goal-state border.
    if (isToday) {
      border = Border.all(color: colorScheme.primary, width: 1.5);
      dayColor = colorScheme.primary;
    }

    // The prominent count color: the accent when there was reading, muted at 0.
    final countColor =
        pages > 0 ? colorScheme.primary : colorScheme.onSurfaceVariant;

    final semanticsLabel = isFuture
        ? '${civilDate(date)}: upcoming'
        : statusWord == null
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
          padding: const EdgeInsets.symmetric(
            vertical: AppSpacing.xs,
            horizontal: AppSpacing.xxs,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                '${date.day}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: dayColor,
                  fontWeight: isToday ? FontWeight.w700 : null,
                ),
              ),
              const SizedBox(height: AppSpacing.xxs),
              if (isFuture)
                // No count for a day that hasn't happened.
                const SizedBox.shrink()
              else if (markIcon != null)
                Icon(markIcon, size: AppSpacing.md, color: dayColor)
              else
                Text(
                  '$pages',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: countColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
