import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../domain/stacked_bucket.dart';
import 'period_labels.dart';
import 'stacked_bucket_row.dart';

/// The **Week** view's body: the 3-month window folded into whole-week buckets,
/// one row per week — its start-date label + total pages + a **per-book stacked**
/// bar (owner request 2026-06-16). Each book paints a stable color (its rank in
/// the window's breakdown), and a legend above maps those colors to titles. Rows
/// are chronological (the order the cubit's `weekStacks` already produces); a
/// zero-page week still renders a flat row so the week axis has no gaps.
///
/// Pure presentation: it reads the cubit-produced [weeks]; bar lengths scale by
/// the window's busiest week and each bar's segments split by per-book pages.
class WeeklyTotalsView extends StatelessWidget {
  const WeeklyTotalsView({required this.weeks, super.key});

  /// Per-book stacked week buckets for the window (`StatisticsLoaded.weekStacks`).
  final List<StackedBucket> weeks;

  @override
  Widget build(BuildContext context) {
    final maxPages = weeks.fold<int>(0, (m, b) => b.total > m ? b.total : m);

    // The legend = the window's distinct books, in stable color order (one
    // representative segment per book, picked from whichever week it appears in).
    final byBook = <int, StackSegment>{};
    for (final week in weeks) {
      for (final seg in week.segments) {
        byBook.putIfAbsent(seg.bookId, () => seg);
      }
    }
    final legend = byBook.values.toList()
      ..sort((a, b) => a.colorIndex.compareTo(b.colorIndex));

    return Column(
      key: const Key('weekly_totals_view'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (legend.isNotEmpty) ...[
          BookBarLegend(items: legend),
          const SizedBox(height: AppSpacing.md),
        ],
        for (final week in weeks)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: StackedBucketRow(
              label: PeriodLabels.weekStart(week.range),
              bucket: week,
              maxTotal: maxPages,
            ),
          ),
      ],
    );
  }
}
