import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../domain/statistics_repository.dart';

/// A thin wrapper around fl_chart's [BarChart] that renders a [DayPages] series
/// as one bar per civil day (AC-10).
///
/// This is the **only** widget that touches the fl_chart API, so its surface is
/// isolated here (SP-06). Contract:
///
///  * One bar per entry in [series] — zero-pages days render as flat/zero bars
///    so the axis stays continuous (TC-WID-CHART-001).
///  * An **all-zero** series (no reading in the period) shows a friendly empty
///    message instead of an empty plot (TC-WID-CHART-002).
///  * The bar matching [highlightDate] (the inclusive end / "today" in the Day
///    view) is drawn in the primary color; the rest use a muted tone.
///
/// All colors come from the active [ColorScheme] (SP-02 — no raw hex).
class PeriodBarChart extends StatelessWidget {
  const PeriodBarChart({
    required this.series,
    this.highlightDate,
    this.height = 200,
    super.key,
  });

  /// The zero-filled per-day series (ascending) from the cubit.
  final List<DayPages> series;

  /// The civil date to emphasize (e.g. today in the Day view). Compared by
  /// year/month/day; `null` highlights nothing.
  final DateTime? highlightDate;

  /// Fixed plot height so the chart sits predictably in the scroll view.
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final maxPages = series.fold<int>(0, (m, d) => d.pages > m ? d.pages : m);

    // All-zero (or genuinely empty) → friendly message, never a bare plot.
    if (series.isEmpty || maxPages == 0) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(
            'No pages logged in this period yet.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: height,
      child: BarChart(
        BarChartData(
          alignment: BarChartAlignment.spaceBetween,
          // Headroom above the tallest bar so labels/rounded caps aren't clipped.
          maxY: maxPages * 1.2,
          minY: 0,
          barTouchData: BarTouchData(enabled: false),
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            show: true,
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: const AxisTitles(),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 28,
                getTitlesWidget: (value, meta) =>
                    _bottomLabel(context, value.toInt()),
              ),
            ),
          ),
          barGroups: [
            for (var i = 0; i < series.length; i++)
              BarChartGroupData(
                x: i,
                barRods: [
                  BarChartRodData(
                    toY: series[i].pages.toDouble(),
                    color: _isHighlighted(series[i].date)
                        ? colorScheme.primary
                        : colorScheme.primary.withValues(alpha: 0.35),
                    width: 14,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(AppRadius.small),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  bool _isHighlighted(DateTime date) {
    final h = highlightDate;
    return h != null &&
        date.year == h.year &&
        date.month == h.month &&
        date.day == h.day;
  }

  /// A compact axis label under each bar. Day-of-month keeps long ranges
  /// (a 30-day month) legible without overlapping; the [meta] guard drops
  /// out-of-range ticks fl_chart may probe.
  Widget _bottomLabel(BuildContext context, int index) {
    if (index < 0 || index >= series.length) return const SizedBox.shrink();
    final theme = Theme.of(context);
    // Thin out labels on dense ranges so they don't collide.
    final everyN = series.length > 14 ? 5 : 1;
    final isLast = index == series.length - 1;
    if (index % everyN != 0 && !isLast) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Text(
        '${series[index].date.day}',
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
