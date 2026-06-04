import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// A single reading metric: a large [value] over a small, muted [label].
///
/// Reused for the prominent app-bar "today's total" (AC-08) and the statistics
/// summary. The value uses [AppTypography.statHeadline] so it reads as one
/// confident figure; the label uses [AppTypography.statLabel] in a muted
/// on-surface-variant color.
///
/// Accessibility:
///  * The whole tile is exposed as a single semantic node with a combined
///    label (e.g. *"45 pages today"*) so a screen reader announces it as one
///    unit (SP-06 a11y).
///  * The value **survives `textScaleFactor: 2.0` without overflow** — it sits
///    in a [FittedBox] that scales the glyphs down to fit the available width
///    rather than throwing a `RenderFlex` overflow (TC-WID-STAT-002).
///
/// ```dart
/// StatTile(value: '45', label: 'pages today')
/// ```
class StatTile extends StatelessWidget {
  const StatTile({
    required this.value,
    required this.label,
    this.alignment = CrossAxisAlignment.start,
    this.semanticLabel,
    super.key,
  });

  /// The big headline figure (already formatted, e.g. "45").
  final String value;

  /// The small caption beneath the value (e.g. "pages today").
  final String label;

  /// Horizontal alignment of the value/label column.
  final CrossAxisAlignment alignment;

  /// Optional override for the combined screen-reader announcement. Defaults
  /// to `"<value> <label>"`.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isCentered = alignment == CrossAxisAlignment.center;

    return Semantics(
      label: semanticLabel ?? '$value $label',
      container: true,
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: alignment,
          children: [
            // FittedBox guarantees the headline scales to fit rather than
            // overflowing at large text scales (TC-WID-STAT-002).
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: isCentered ? Alignment.center : Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                style: context.statHeadline,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              label,
              textAlign: isCentered ? TextAlign.center : TextAlign.start,
              style: context.statLabel.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
