import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/widgets/settings_action.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../cubit/statistics_cubit.dart';
import '../cubit/today_total_cubit.dart';
import '../widgets/period_bar_chart.dart';
import '../widgets/period_selector.dart';
import '../widgets/per_book_breakdown.dart';

/// The Statistics tab: the headline today-total + streak, a Day/Week/Month
/// selector, the per-period bar chart, and the per-book breakdown (AC-08/10/11,
/// AC-20).
///
/// Screen entry point. It provides the per-route [StatisticsCubit] from DI; the
/// app-wide [TodayTotalCubit] (a lazy singleton) is expected from an ancestor
/// `BlocProvider.value` wired by the app shell in SP-07. To stay runnable
/// standalone (and in widget tests via [StatisticsView]) it falls back to
/// resolving the singleton from DI if no ancestor provides it.
class StatisticsPage extends StatelessWidget {
  const StatisticsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final hasTodayTotal = context
            .findAncestorWidgetOfExactType<BlocProvider<TodayTotalCubit>>() !=
        null;

    final statsProvider = BlocProvider<StatisticsCubit>(
      create: (_) => getIt<StatisticsCubit>(),
      child: const StatisticsView(),
    );

    // The shell (SP-07) provides TodayTotalCubit above this route; if it's
    // absent (standalone route / a test that didn't seed one) provide the
    // singleton here so the headline still resolves.
    if (hasTodayTotal) return statsProvider;
    return BlocProvider<TodayTotalCubit>.value(
      value: getIt<TodayTotalCubit>(),
      child: statsProvider,
    );
  }
}

/// The Statistics body (assumes both cubits are provided above it). Split out so
/// widget tests can seed mock cubits directly.
class StatisticsView extends StatelessWidget {
  const StatisticsView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Statistics'),
        actions: const [SettingsAction()],
      ),
      body: BlocBuilder<StatisticsCubit, StatisticsState>(
        builder: (context, state) {
          return switch (state) {
            StatisticsLoading() =>
              const Center(child: CircularProgressIndicator()),
            StatisticsError(:final message) => EmptyState(
                icon: Icons.error_outline,
                title: 'Something went wrong',
                subtitle: message,
              ),
            StatisticsLoaded() => _StatisticsBody(state: state),
          };
        },
      ),
    );
  }
}

class _StatisticsBody extends StatelessWidget {
  const _StatisticsBody({required this.state});

  final StatisticsLoaded state;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        // Headline: today's total (app-wide cubit) + the streak chip.
        const _TodayHeadline(),
        const SizedBox(height: AppSpacing.xl),

        PeriodSelector(
          selected: state.period,
          onChanged: (period) =>
              context.read<StatisticsCubit>().setPeriod(period),
        ),
        const SizedBox(height: AppSpacing.lg),

        if (state.isEmpty)
          // No reading at all in this period → the friendly stats zero state.
          // (The today headline above still shows, intentionally, as 0.)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
            child: EmptyState.stats(),
          )
        else ...[
          PeriodBarChart(
            series: state.series,
            // Highlight today in the Day view (the inclusive end of the range).
            highlightDate: state.series.isEmpty ? null : state.series.last.date,
          ),
          const SizedBox(height: AppSpacing.xl),
          Text(
            'By book',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: AppSpacing.md),
          PerBookBreakdown(items: state.breakdown),
        ],
      ],
    );
  }
}

/// The prominent "today's total" figure + streak chip, fed by the app-wide
/// [TodayTotalCubit]. The whole figure is wrapped in a single
/// `Semantics(label: "Today: N pages")` node so a screen reader announces it as
/// one unit (SP-06 a11y / TC-WID-CHART-003).
class _TodayHeadline extends StatelessWidget {
  const _TodayHeadline();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<TodayTotalCubit, TodayTotalState>(
      builder: (context, state) {
        final total = switch (state) {
          TodayTotalLoaded(:final total) => total,
          TodayTotalLoading() => 0,
        };
        final pageWord = total == 1 ? 'page' : 'pages';

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Semantics(
                label: 'Today: $total $pageWord',
                container: true,
                child: StatTile(
                  key: const Key('today_total'),
                  value: '$total',
                  label: 'pages today',
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            BlocBuilder<StatisticsCubit, StatisticsState>(
              buildWhen: (a, b) => _streakOf(a) != _streakOf(b),
              builder: (context, statsState) =>
                  StreakChip(count: _streakOf(statsState)),
            ),
          ],
        );
      },
    );
  }

  int _streakOf(StatisticsState state) =>
      state is StatisticsLoaded ? state.streak : 0;
}
