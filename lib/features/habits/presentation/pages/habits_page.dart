import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/widgets/today_total_app_bar.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../statistics/presentation/cubit/today_total_cubit.dart';
import '../cubit/habits_cubit.dart';
import '../widgets/habit_tile.dart';

/// The **Habits tab**: the list of active habits (each a [HabitTile] with its
/// recent ✓/✗ run + streak), a FAB to add a habit, and a first-run empty state.
///
/// Screen entry point — it provides a fresh [HabitsCubit] from DI. Like the
/// other tabs it keeps the shared [TodayTotalAppBar] (no habit status is added
/// to the app bar — the headline stays "pages today", user pick), falling back
/// to the app-wide [TodayTotalCubit] singleton when no ancestor provides one so
/// the page is runnable standalone.
///
/// [onOpenBooksTab] is the **tab switch** a tile's "pages to go today" nudge
/// uses — wired by the home shell to flip to the Books tab (a switch, not a
/// pushed route). Standalone (no shell) it falls back to pushing `/`.
class HabitsPage extends StatelessWidget {
  const HabitsPage({this.onOpenBooksTab, super.key});

  /// Switches the host shell to the Books tab (the nudge target).
  final VoidCallback? onOpenBooksTab;

  @override
  Widget build(BuildContext context) {
    final provider = BlocProvider<HabitsCubit>(
      create: (_) => getIt<HabitsCubit>(),
      child: HabitsView(onOpenBooksTab: onOpenBooksTab),
    );

    final hasTodayTotal = context
            .findAncestorWidgetOfExactType<BlocProvider<TodayTotalCubit>>() !=
        null;
    if (hasTodayTotal) return provider;
    return BlocProvider<TodayTotalCubit>.value(
      value: getIt<TodayTotalCubit>(),
      child: provider,
    );
  }
}

/// The Habits body (assumes a [HabitsCubit] above it). Split out so widget tests
/// can seed a mock cubit directly.
class HabitsView extends StatelessWidget {
  const HabitsView({this.onOpenBooksTab, super.key});

  /// See [HabitsPage.onOpenBooksTab].
  final VoidCallback? onOpenBooksTab;

  void _openNew(BuildContext context) => context.push('/habit/new');

  void _openDetail(BuildContext context, int id) => context.push('/habit/$id');

  void _openBooks(BuildContext context) {
    final switchTab = onOpenBooksTab;
    if (switchTab != null) {
      switchTab();
    } else {
      // Standalone fallback (no shell to switch): go to the Books root.
      context.go('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const TodayTotalAppBar(),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('add_habit_fab'),
        // Distinct hero tag so it never collides with the Books tab's FAB while
        // both tabs are alive in the shell's IndexedStack (default tags clash).
        heroTag: 'add_habit_fab',
        onPressed: () => _openNew(context),
        icon: const Icon(Icons.add),
        label: const Text('Add habit'),
      ),
      body: BlocBuilder<HabitsCubit, HabitsState>(
        builder: (context, state) {
          return switch (state) {
            HabitsLoading() => const Center(child: CircularProgressIndicator()),
            HabitsError(:final message) => EmptyState(
                icon: Icons.error_outline,
                title: 'Something went wrong',
                subtitle: message,
              ),
            HabitsLoaded(:final items) => items.isEmpty
                ? const _HabitsEmpty()
                : ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.lg,
                      AppSpacing.lg,
                      AppSpacing.xxl * 2,
                    ),
                    children: [
                      for (final item in items)
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.md),
                          child: HabitTile(
                            key: Key('habit_tile_${item.habit.id}'),
                            item: item,
                            onTap: () => _openDetail(context, item.habit.id),
                            onNudge: () => _openBooks(context),
                          ),
                        ),
                    ],
                  ),
          };
        },
      ),
    );
  }
}

/// The first-run empty state: the approved copy + the "auto-tracked" subtitle
/// (so a brand-new user immediately understands habits track themselves).
class _HabitsEmpty extends StatelessWidget {
  const _HabitsEmpty();

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.task_alt,
      title: 'Add your first reading habit',
      subtitle: 'Auto-tracked from your reading',
      actionLabel: 'Add habit',
      onAction: () => context.push('/habit/new'),
    );
  }
}
