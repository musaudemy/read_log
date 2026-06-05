import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';

/// The calm, typographic no-cover placeholder for a book whose FB2 ships no
/// `<binary>` cover (or it failed to decode) — design-spec A.3. **Never** a
/// broken-image glyph.
///
/// Renders a muted `surfaceContainerHighest` fill, a faint
/// `menu_book_outlined` glyph in the upper third, and the book [title] centred
/// inside the cover region so a coverless shelf still scans by title. Built as
/// its own widget so the missing-file card (Part E.2) reuses it with an added
/// warning badge.
///
/// Tokens-only: every color is a `ColorScheme` role, every size an
/// `AppSpacing`/explicit icon size sanctioned by the spec (40dp glyph).
class BookCoverPlaceholder extends StatelessWidget {
  const BookCoverPlaceholder({required this.title, super.key});

  /// The book title shown inside the cover region (3 lines max, centred).
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return ColoredBox(
      color: colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.menu_book_outlined,
              size: 40,
              color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
            const SizedBox(height: AppSpacing.sm),
            Flexible(
              child: Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
