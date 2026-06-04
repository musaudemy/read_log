import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/not_found_page.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../domain/habit.dart';
import '../../domain/habit_repository.dart';
import '../cubit/habit_detail_cubit.dart';
import '../widgets/habit_history_grid.dart';

/// The habit-detail screen: a header (name + type/target), the expandable
/// **3-week** ✓/✗ [HabitHistoryGrid], the current streak (via [StreakChip]) and
/// best streak (via [StatTile]), and edit / archive / un-archive / delete.
///
/// It resolves the [Habit] by id once (`repo.getHabit`); an unknown id falls to
/// [NotFoundPage] (TC-HWID-ROUTE-002) instead of crashing. The loaded habit
/// seeds a [HabitDetailCubit] that watches the habit + history + streaks live.
class HabitDetailPage extends StatelessWidget {
  const HabitDetailPage({required this.habitId, super.key});

  /// The id of the habit to show.
  final int habitId;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Habit?>(
      future: getIt<HabitRepository>().getHabit(habitId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final habit = snapshot.data;
        if (habit == null) return const NotFoundPage();
        return BlocProvider<HabitDetailCubit>(
          create: (_) => getIt<HabitDetailCubit>(param1: habit),
          child: const HabitDetailView(),
        );
      },
    );
  }
}

/// Confirms then deletes the habit; the detail stream emits null →
/// [HabitDetailGone] pops the screen, so nothing more is needed here.
Future<void> _confirmDeleteHabit(BuildContext context, Habit habit) async {
  final cubit = context.read<HabitDetailCubit>();
  final ok = await confirmDestructive(
    context,
    title: 'Delete “${habit.name}”?',
    message: 'This removes the habit and its history. This cannot be undone.',
  );
  if (!ok) return;
  await cubit.delete();
}

/// The detail body (assumes a [HabitDetailCubit] above it). Split out for tests.
class HabitDetailView extends StatelessWidget {
  const HabitDetailView({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<HabitDetailCubit, HabitDetailState>(
      listenWhen: (a, b) => b is HabitDetailGone,
      listener: (context, state) {
        // Deleted while open → leave the screen.
        if (state is HabitDetailGone) Navigator.of(context).maybePop();
      },
      builder: (context, state) {
        return switch (state) {
          HabitDetailLoading() => const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            ),
          HabitDetailGone() => const Scaffold(
              body: Center(child: Text('This habit is no longer available.')),
            ),
          HabitDetailLoaded() => _DetailScaffold(state: state),
        };
      },
    );
  }
}

class _DetailScaffold extends StatelessWidget {
  const _DetailScaffold({required this.state});

  final HabitDetailLoaded state;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<HabitDetailCubit>();
    final habit = state.habit;

    return Scaffold(
      appBar: AppBar(
        title: Text(habit.name, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            key: const Key('habit_edit_action'),
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => context.push('/habit/${habit.id}/edit'),
          ),
          IconButton(
            key: Key(
              habit.isArchived
                  ? 'habit_unarchive_action'
                  : 'habit_archive_action',
            ),
            tooltip: habit.isArchived ? 'Un-archive' : 'Archive',
            icon: Icon(
              habit.isArchived
                  ? Icons.unarchive_outlined
                  : Icons.archive_outlined,
            ),
            onPressed: () =>
                habit.isArchived ? cubit.unarchive() : cubit.archive(),
          ),
          IconButton(
            key: const Key('habit_delete_action'),
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _confirmDeleteHabit(context, habit),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          _Header(habit: habit),
          const SizedBox(height: AppSpacing.xl),
          _Streaks(state: state),
          const SizedBox(height: AppSpacing.xl),
          _RangeSelector(range: state.range, onChanged: cubit.setRange),
          const SizedBox(height: AppSpacing.lg),
          HabitHistoryGrid(days: state.grid),
        ],
      ),
    );
  }
}

/// Header: type/target line + an "Archived" chip when applicable.
class _Header extends StatelessWidget {
  const _Header({required this.habit});

  final Habit habit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final typeLabel = habit.isCount
        ? 'Count · ${habit.targetPages} pages a day'
        : 'Yes/No · read anything';
    return Row(
      children: [
        Expanded(
          child: Text(
            typeLabel,
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        if (habit.isArchived)
          const Chip(
            key: Key('habit_archived_chip'),
            avatar: Icon(Icons.archive_outlined, size: 18),
            label: Text('Archived'),
          ),
      ],
    );
  }
}

/// Current streak (chip, shown even at 0 here — `hideWhenZero:false` — so a new
/// habit reads "0 days" intentionally) + best streak (StatTile, detail only).
class _Streaks extends StatelessWidget {
  const _Streaks({required this.state});

  final HabitDetailLoaded state;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        StreakChip(
          key: const Key('habit_current_streak'),
          count: state.currentStreak,
          hideWhenZero: false,
        ),
        const Spacer(),
        StatTile(
          key: const Key('habit_best_streak'),
          value: '${state.bestStreak}',
          label: 'best streak',
          alignment: CrossAxisAlignment.end,
        ),
      ],
    );
  }
}

/// The 3w / 6w / 12w segmented control driving the grid window.
class _RangeSelector extends StatelessWidget {
  const _RangeSelector({required this.range, required this.onChanged});

  final HabitRange range;
  final ValueChanged<HabitRange> onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<HabitRange>(
      key: const Key('habit_range_selector'),
      segments: const [
        ButtonSegment(value: HabitRange.threeWeeks, label: Text('3w')),
        ButtonSegment(value: HabitRange.sixWeeks, label: Text('6w')),
        ButtonSegment(value: HabitRange.twelveWeeks, label: Text('12w')),
      ],
      selected: {range},
      onSelectionChanged: (sel) => onChanged(sel.first),
    );
  }
}
