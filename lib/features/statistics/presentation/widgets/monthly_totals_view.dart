import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/utils/date_range.dart';
import 'bucket_total_row.dart';
import 'period_labels.dart';

/// The **Month** view's body: the anchor's **calendar year** as month buckets
/// ([PeriodBucket]s), one row per month Jan → Dec — its month name (e.g. `June`)
/// + total pages + a proportional bar (AC-G6). Rows are chronological (the 12
/// buckets the cubit's `monthRows` produces, January → December). A zero-total
/// month still renders a row, so the year always reads Jan → Dec.
///
/// Pure presentation: it reads the cubit-produced [months]; bar widths scale by
/// the window's busiest month.
class MonthlyTotalsView extends StatelessWidget {
  const MonthlyTotalsView({required this.months, super.key});

  /// Calendar-month buckets for the window, chronological (`StatisticsLoaded.monthRows`).
  final List<PeriodBucket> months;

  @override
  Widget build(BuildContext context) {
    final maxPages = months.fold<int>(0, (m, b) => b.pages > m ? b.pages : m);

    return Column(
      key: const Key('monthly_totals_view'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final month in months)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: BucketTotalRow(
              label: PeriodLabels.monthBucket(month.range),
              pages: month.pages,
              share: maxPages == 0 ? 0 : month.pages / maxPages,
            ),
          ),
      ],
    );
  }
}
