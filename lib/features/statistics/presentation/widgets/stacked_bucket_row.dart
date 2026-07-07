import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../domain/stacked_bucket.dart';
import 'book_bar_palette.dart';

/// One Week-view row: a [label], its week [bucket] total, and a **stacked** bar
/// split into one colored segment per book (segment width ∝ that book's pages),
/// the whole filled length scaled by the window's busiest week ([maxTotal]). A
/// zero-reading week renders a flat empty bar so the week axis stays continuous.
///
/// Pure presentation — colors come from [BookBarPalette] (keyed by each segment's
/// stable `colorIndex`); the empty remainder uses the surface token. Mirrors
/// [BucketTotalRow]'s label/total header.
class StackedBucketRow extends StatelessWidget {
  const StackedBucketRow({
    required this.label,
    required this.bucket,
    required this.maxTotal,
    super.key,
  });

  /// The week's label (its start date).
  final String label;

  /// The week's per-book breakdown + total.
  final StackedBucket bucket;

  /// The busiest week's total in the window — the bar's full-length reference
  /// (so the rows are comparable). `0` ⇒ no reading anywhere → flat bars.
  final int maxTotal;

  static const double _barHeight = 8;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final pages = bucket.total;
    final pageWord = pages == 1 ? 'page' : 'pages';
    // The unread remainder of the bar (its width ∝ how far below the busiest
    // week this one is). Clamped ≥ 0 (pages can never exceed the window max).
    final remainder = (maxTotal - pages).clamp(0, maxTotal);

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
              child: SizedBox(
                height: _barHeight,
                child: maxTotal == 0
                    ? ColoredBox(color: colorScheme.surfaceContainerHighest)
                    : Row(
                        children: [
                          // One colored slice per book (flex ∝ its pages — every
                          // segment has pages ≥ 1 by construction).
                          for (final seg in bucket.segments)
                            Expanded(
                              flex: seg.pages,
                              child: ColoredBox(
                                color: BookBarPalette.color(seg.colorIndex),
                              ),
                            ),
                          // The unread remainder (only when below the window max).
                          if (remainder > 0)
                            Expanded(
                              flex: remainder,
                              child: ColoredBox(
                                color: colorScheme.surfaceContainerHighest,
                              ),
                            ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A compact legend mapping each book's [BookBarPalette] color to its title —
/// rendered above the Week view's stacked bars so the colors are decodable.
/// [items] are the window's books in stable color order (one per book).
class BookBarLegend extends StatelessWidget {
  const BookBarLegend({required this.items, super.key});

  final List<StackSegment> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.xs,
      children: [
        for (final item in items)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: BookBarPalette.color(item.colorIndex),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 160),
                child: Text(
                  item.title.isEmpty ? 'Untitled' : item.title,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
      ],
    );
  }
}
