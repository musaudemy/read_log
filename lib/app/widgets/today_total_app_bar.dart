import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/theme/theme.dart';
import '../../features/statistics/presentation/cubit/today_total_cubit.dart';
import 'settings_action.dart';

/// The home (Books tab) app bar: a **prominent, non-interactive** today-total
/// headline on the left and a Settings action on the right (AC-08 / SP-07
/// Review-Driven Updates).
///
/// The headline reads the app-wide [TodayTotalCubit] (a get_it lazy singleton
/// the shell exposes above both tabs via `BlocProvider.value`), so it shows one
/// shared figure and updates live as pages are logged (AC-09). It is rendered
/// as a label — *not* a button — with a "pages today" subtitle so a value of
/// `0` reads as intentional on first run rather than as a tappable control
/// (Review-Driven Updates: "non-interactive label").
///
/// The whole figure is wrapped in a single `Semantics(label: "Today: N pages")`
/// node so a screen reader announces it as one unit (TC-WID-CHART-003 / AC-08).
///
/// This is the prominent headline surface (the home screen); the Stats tab
/// shows today's total within its own body header (SP-06) under a plain
/// "Statistics" app bar.
class TodayTotalAppBar extends StatelessWidget implements PreferredSizeWidget {
  const TodayTotalAppBar({super.key});

  /// Taller than a default app bar so the two-line headline (figure + caption)
  /// breathes.
  static const double _height = 76;

  @override
  Size get preferredSize => const Size.fromHeight(_height);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      toolbarHeight: _height,
      titleSpacing: AppSpacing.lg,
      // The headline is the title so it reads as the screen's anchor.
      title: const _TodayTotalHeadline(),
      actions: const [
        SettingsAction(),
        SizedBox(width: AppSpacing.xs),
      ],
    );
  }
}

/// The non-interactive "N / pages today" headline fed by [TodayTotalCubit].
///
/// Intentionally a plain label (no `InkWell`/`onTap`): Stats is one tap away on
/// the nav bar, so making this tappable would add label-vs-button ambiguity
/// (Review-Driven Updates). [Equatable] state means an identical re-emit of the
/// same total does not rebuild it.
class _TodayTotalHeadline extends StatelessWidget {
  const _TodayTotalHeadline();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return BlocBuilder<TodayTotalCubit, TodayTotalState>(
      builder: (context, state) {
        final total = switch (state) {
          TodayTotalLoaded(:final total) => total,
          TodayTotalLoading() => 0,
        };
        final pageWord = total == 1 ? 'page' : 'pages';

        return Semantics(
          key: const Key('app_bar_today_total'),
          label: 'Today: $total $pageWord',
          container: true,
          // The figure + caption are decorative once the combined label above
          // is announced, so exclude them from the a11y tree to avoid a
          // double read-out.
          child: ExcludeSemantics(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // FittedBox keeps the big numeral from overflowing the app bar
                // at large text scales (mirrors StatTile — TC-WID-STAT-002).
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '$total',
                      maxLines: 1,
                      style: context.statHeadline.copyWith(
                        color: colorScheme.onSurface,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  '$pageWord\ntoday',
                  style: context.statLabel.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
