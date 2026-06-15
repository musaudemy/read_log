import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';

/// A synthetic-**page-break delimiter** rendered between two reading nodes that
/// straddle a [SyntheticPages] page boundary (Task 3 / AC-3): a thin
/// [ReadingThemeColors.readingDivider] rule with a subtle centred "Page N"
/// label, so the continuous-scroll reader still surfaces where one synthetic
/// page ends and the next begins.
///
/// **Tokens-only** — the rule color is the reading-divider token, the label
/// color/size come from the reading type scale ([ReadingTextStyles] caption +
/// [ReadingThemeColors.readingTextSecondary]); no raw color/size literal.
///
/// **R-F (the 1:1 invariant Task 2 relies on):** this widget is **prepended
/// INSIDE the boundary node's list item** (a `Column[break, nodeView]`), NEVER
/// added as its own list item — so the reader list keeps `itemCount ==
/// nodes.length` and the position listener's `nodes[index]` addressing stays
/// valid. See `reader_page.dart`'s item builder.
class ReaderPageBreak extends StatelessWidget {
  const ReaderPageBreak({
    required this.page,
    required this.colors,
    super.key,
  });

  /// The **0-based** synthetic page this break introduces. The label is 1-based
  /// for display (`page + 1`), matching the reader's `p.X / N` convention.
  final int page;

  /// The active reading-canvas palette (for the divider + label color tokens).
  final ReadingThemeColors colors;

  @override
  Widget build(BuildContext context) {
    final labelStyle = ReadingTextStyles.resolve(
      family: ReadingFontFamily.sans,
      step: ReadingTokens.defaultStep,
      role: ReadingTextRole.caption,
    ).copyWith(color: colors.readingTextSecondary);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Row(
        children: [
          Expanded(child: Divider(color: colors.readingDivider, height: 1)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            child: Text(
              'Page ${page + 1}',
              key: const Key('reader_page_break_label'),
              style: labelStyle,
            ),
          ),
          Expanded(child: Divider(color: colors.readingDivider, height: 1)),
        ],
      ),
    );
  }
}
