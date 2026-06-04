import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../domain/statistics_repository.dart';

/// The per-book breakdown for the selected period (AC-11): one row per book
/// with its title, its pages in the period, and a share bar sized to its
/// fraction of the largest book's pages.
///
/// Rows arrive **already sorted descending** by pages from the cubit (the repo
/// orders them), so this widget only renders. An empty [items] list renders a
/// short empty line (TC-WID-BRK-001).
///
/// This widget doubles as the chart's **textual / screen-reader fallback**
/// (SP-06 a11y): every bar's underlying value is reachable here as real text,
/// which a screen reader can announce even though the bar chart itself is a
/// custom painter.
class PerBookBreakdown extends StatelessWidget {
  const PerBookBreakdown({required this.items, super.key});

  /// Per-book pages in the period, descending. May be empty.
  final List<BookPages> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (items.isEmpty) {
      return Text(
        'No per-book reading in this period yet.',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }

    // Share is relative to the top book so the leader's bar fills the row.
    final maxPages = items.first.pages;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: _BreakdownRow(
              item: item,
              share: maxPages == 0 ? 0 : item.pages / maxPages,
            ),
          ),
      ],
    );
  }
}

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({required this.item, required this.share});

  final BookPages item;
  final double share;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final pageWord = item.pages == 1 ? 'page' : 'pages';

    return Semantics(
      label: '${item.title}: ${item.pages} $pageWord',
      // The visible text already conveys the value; expose one combined node.
      container: true,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.title,
                    style: theme.textTheme.bodyMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  '${item.pages} $pageWord',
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
