import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/widgets/settings_action.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/theme/theme.dart';
import '../../../../core/utils/date_range.dart';
import '../../../../core/utils/date_x.dart';
import '../../../../core/widgets/widgets.dart';
import '../../domain/statistics_repository.dart';
import '../cubit/statistics_cubit.dart';
import '../cubit/today_total_cubit.dart';
import '../widgets/goal_edit_sheet.dart';
import '../widgets/month_calendar_view.dart';
import '../widgets/monthly_totals_view.dart';
import '../widgets/period_labels.dart';
import '../widgets/period_navigator.dart';
import '../widgets/period_selector.dart';
import '../widgets/per_book_breakdown.dart';
import '../widgets/weekly_totals_view.dart';

/// The Statistics / Tracking tab: the headline today-total + streak, a
/// Day/Week/Month selector, a navigable analytics window (month calendar for
/// Day, weekly totals for Week, monthly totals for Month), and the per-book
/// breakdown (AC-G4/G5/G6/G7, AC-20). The legacy per-period bar chart was
/// removed (AC-G7).
///
/// Screen entry point. It provides the per-route [StatisticsCubit] from DI; the
/// app-wide [TodayTotalCubit] (a lazy singleton) is expected from an ancestor
/// `BlocProvider.value` wired by the app shell in SP-07. To stay runnable
/// standalone (and in widget tests via [StatisticsView]) it falls back to
/// resolving the singleton from DI if no ancestor provides it.
///
/// [onOpenBooksTab] is the lightweight tab-switch the home shell hands in so a
/// future "X pages to go today" nudge can flip to the Books tab (a switch, not
/// a pushed route — D-NUDGE). Optional and currently unused.
class StatisticsPage extends StatelessWidget {
  const StatisticsPage({this.onOpenBooksTab, super.key});

  /// Switches the host shell to the Books tab (a future nudge target).
  final VoidCallback? onOpenBooksTab;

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
        title: const Text('Tracking'),
        actions: [
          // The discoverable goal setup entry point (AC-G2): opens the daily
          // goal edit sheet over a fresh GoalCubit.
          IconButton(
            key: const Key('open_goal_sheet'),
            icon: const Icon(Icons.flag_outlined),
            tooltip: 'Daily goal',
            onPressed: () => showGoalEditSheet(context),
          ),
          const SettingsAction(),
        ],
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
    final cubit = context.read<StatisticsCubit>();
    final anchor = state.anchor ?? DateTime.now();

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        // Headline: today's total (app-wide cubit) + the streak chip.
        const _TodayHeadline(),
        const SizedBox(height: AppSpacing.xl),

        PeriodSelector(
          selected: state.period,
          onChanged: cubit.setPeriod,
        ),
        const SizedBox(height: AppSpacing.lg),

        // The navigable window: ◂ label ▸ (next clamped at the present —
        // D-FUTURE). The label depends on the active period (month / 3-mo / yr).
        PeriodNavigator(
          label: PeriodLabels.windowLabel(state.period, anchor),
          total: state.total,
          canGoNext: state.canGoNext,
          onPrev: cubit.prev,
          onNext: cubit.next,
        ),
        const SizedBox(height: AppSpacing.lg),

        // The main body switches by period. The Day calendar ALWAYS renders,
        // even with zero reading (D-EMPTY) — a calendar is meaningful at zero.
        _PeriodBody(state: state, anchor: anchor),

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
    );
  }
}

/// The period-specific analytics body: the month calendar (Day), weekly totals
/// (Week), or monthly totals (Month). Replaces the removed per-period bar chart
/// (AC-G7). The Day branch never short-circuits to an empty placeholder
/// (D-EMPTY); Week/Month always render their (zero-inclusive) rows.
class _PeriodBody extends StatelessWidget {
  const _PeriodBody({required this.state, required this.anchor});

  final StatisticsLoaded state;
  final DateTime anchor;

  @override
  Widget build(BuildContext context) {
    switch (state.period) {
      case Period.day:
        return MonthCalendarView(
          grid: state.monthGrid,
          pagesByDate: _pagesByDate(state.series),
          monthLabel: PeriodLabels.monthYear(anchor),
          monthTotal: state.total,
          // The real goal-met marks flow straight from cubit state (the cubit
          // owns the `GoalEngine.isMet` + today-neutral derivation; the widget
          // does NO business math). `null` ⇒ no goal set → counts only, no marks.
          metByDate: state.metByDate,
          // "Today" (marked distinctly; future days render blank, no `0`).
          today: state.today ?? anchor,
        );
      case Period.week:
        return WeeklyTotalsView(weeks: state.weekStacks);
      case Period.month:
        return MonthlyTotalsView(months: state.monthRows);
    }
  }

  /// Indexes the zero-filled per-day [series] by ISO civil date for the
  /// calendar's O(1) per-cell page lookup.
  static Map<String, int> _pagesByDate(List<DayPages> series) =>
      {for (final d in series) civilDate(d.date): d.pages};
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
