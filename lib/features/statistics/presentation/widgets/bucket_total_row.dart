import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';

/// One row of a totals list (a week or a month): a [label], its total [pages],
/// and a proportional [share] bar (width ∝ pages / window max). Shared by
/// [WeeklyTotalsView] and [MonthlyTotalsView] so the two read identically.
///
/// Pure presentation — [share] is computed by the parent (already clamped to a
/// non-zero divisor). A zero-page bucket still renders (a flat bar + `0`) so the
/// axis stays continuous. Tokens-only styling; mirrors the per-book breakdown's
/// row.
class BucketTotalRow extends StatelessWidget {
  const BucketTotalRow({
    required this.label,
    required this.pages,
    required this.share,
    super.key,
  });

  /// The bucket's label (a week span or a month name).
  final String label;

  /// The bucket's total pages.
  final int pages;

  /// The bar fill fraction in `[0, 1]` (pages / window max).
  final double share;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final pageWord = pages == 1 ? 'page' : 'pages';

    return Semantics(
      label: '$label: $pages $pageWord',
      container: true,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.bodyMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  '$pages $pageWord',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            ClipRRect(
              borderRadius:
                  const BorderRadius.all(Radius.circular(AppRadius.pill)),
              child: LinearProgressIndicator(
                value: share.clamp(0.0, 1.0),
                minHeight: 6,
                backgroundColor: colorScheme.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation<Color>(colorScheme.primary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
