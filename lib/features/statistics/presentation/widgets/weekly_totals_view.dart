import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/utils/date_range.dart';
import 'bucket_total_row.dart';
import 'period_labels.dart';

/// The **Week** view's body: the 3-month window folded into whole-week buckets
/// ([PeriodBucket]s), one row per week — its Mon–Sun date span + total pages +
/// a proportional bar (AC-G5). Rows are chronological (the order the cubit's
/// `weekRows` already produces). A zero-page week still renders a row (`0`), so
/// the week axis has no gaps.
///
/// Pure presentation: it reads the cubit-produced [weeks]; bar widths are scaled
/// by the window's max so the busiest week fills its row.
class WeeklyTotalsView extends StatelessWidget {
  const WeeklyTotalsView({required this.weeks, super.key});

  /// Whole-week buckets for the window, chronological (`StatisticsLoaded.weekRows`).
  final List<PeriodBucket> weeks;

  @override
  Widget build(BuildContext context) {
    final maxPages = weeks.fold<int>(0, (m, b) => b.pages > m ? b.pages : m);

    return Column(
      key: const Key('weekly_totals_view'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final week in weeks)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: BucketTotalRow(
              label: PeriodLabels.weekSpan(week.range),
              pages: week.pages,
              share: maxPages == 0 ? 0 : week.pages / maxPages,
            ),
          ),
      ],
    );
  }
}
