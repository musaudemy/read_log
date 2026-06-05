import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// A small "▲ N today" pill marking pages read today for a book (design-spec
/// A.2). Promoted from `BookTile`'s private `_ReadTodayChip` to a public atom so
/// the cover card (and any future tile) reuse one visual (sp-r5's call).
///
/// Tokens-only: `successContainer` fill, `onSuccessContainer` label,
/// `labelSmall` w600, `AppRadius.pill` corners, `AppSpacing` padding.
class ReadTodayChip extends StatelessWidget {
  const ReadTodayChip({required this.pages, super.key});

  /// Pages read today; the caller shows the chip only when this is > 0.
  final int pages;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: semantic.successContainer,
        borderRadius: const BorderRadius.all(Radius.circular(AppRadius.pill)),
      ),
      child: Text(
        '▲ $pages today',
        style: textTheme.labelSmall?.copyWith(
          color: semantic.onSuccessContainer,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
