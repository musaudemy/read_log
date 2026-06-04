import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../domain/habit.dart';
import '../cubit/habits_cubit.dart';
import 'habit_day_cell.dart';

/// One row of the Habits tab.
///
/// Shows the habit [HabitListItem.habit] name, the **"Auto-tracked from your
/// reading"** subtitle (the signature discoverability cue — completion comes
/// from logging, not from this grid; CEO P-1 / D-1), a **flat newest→oldest**
/// run of ✓/✗ cells (today first, today never ✗ — neutral when not yet met),
/// and the existing [StreakChip] (no new streak ring — CEO P-3).
///
/// When today is **unmet** it also shows a nudge — *"N pages to go today"* for a
/// count habit, *"Read anything today"* for yes/no — that **switches to the
/// Books tab** via [onNudge] (a tab switch, *not* a pushed route), so the user
/// is taken to where reading is actually logged. Tapping the row body opens the
/// habit detail via [onTap]. No business math here: every value is read off the
/// [item] the cubit computed.
class HabitTile extends StatelessWidget {
  const HabitTile({
    required this.item,
    required this.onTap,
    required this.onNudge,
    super.key,
  });

  /// The pre-computed row data (habit + recent run + streak + nudge).
  final HabitListItem item;

  /// Opens the habit detail.
  final VoidCallback onTap;

  /// Switches to the Books tab (the nudge target).
  final VoidCallback onNudge;

  Habit get _habit => item.habit;

  /// The nudge copy when today is unmet (null when already met today).
  String? get _nudgeLabel {
    if (item.todayMet) return null;
    if (_habit.isCount) {
      final n = item.pagesToGoToday;
      final word = n == 1 ? 'page' : 'pages';
      return '$n $word to go today';
    }
    return 'Read anything today';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final nudge = _nudgeLabel;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _habit.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Auto-tracked from your reading',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  // Reuse the existing streak atom (CEO P-3) — no new ring.
                  StreakChip(count: item.streak),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              _RecentRun(item: item),
              if (nudge != null) ...[
                const SizedBox(height: AppSpacing.md),
                ActionChip(
                  key: const Key('habit_tile_nudge'),
                  avatar: const Icon(Icons.menu_book_outlined, size: 18),
                  label: Text(nudge),
                  onPressed: onNudge,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The flat, **newest→oldest** ✓/✗ run (today first). Auto-fits: it lays out as
/// many cells as comfortably fit the available width (no overflow at any
/// constraint — TC-HWID-TILE-004), all delegated to [HabitDayCell] so the
/// tri-state today rule matches the detail grid.
class _RecentRun extends StatelessWidget {
  const _RecentRun({required this.item});

  final HabitListItem item;

  @override
  Widget build(BuildContext context) {
    const cell = 24.0;
    const gap = AppSpacing.xs;
    return LayoutBuilder(
      builder: (context, constraints) {
        // How many (cell + gap) fit; at least one, never more than we have.
        final fit = ((constraints.maxWidth + gap) / (cell + gap))
            .floor()
            .clamp(1, item.recent.length);
        final shown = item.recent.take(fit).toList();
        return Row(
          key: const Key('habit_tile_run'),
          children: [
            for (var i = 0; i < shown.length; i++) ...[
              if (i > 0) const SizedBox(width: gap),
              HabitDayCell(day: shown[i], size: cell),
            ],
          ],
        );
      },
    );
  }
}
