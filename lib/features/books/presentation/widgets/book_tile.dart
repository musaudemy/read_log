import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../domain/book.dart';

/// A single row in the Books list: the book's title and author, a slim
/// [ProgressBar], the "current / total" page label and percent, an optional
/// "read today" chip, and a finished check badge when the book is done.
///
/// It renders only — all progress math comes pre-computed off the [Book]'s
/// `ProgressEngine`-backed getters (no math in the widget). The "read today"
/// chip appears only when [readToday] is greater than zero (AC-04 /
/// TC-WID-TILE-001/002); the finished badge appears for a finished book
/// (AC-12 / TC-WID-TILE-003).
class BookTile extends StatelessWidget {
  const BookTile({
    required this.book,
    this.readToday = 0,
    this.onTap,
    super.key,
  });

  /// The book to render.
  final Book book;

  /// Pages read today for this book; the "read today" chip shows only when > 0.
  final int readToday;

  /// Tapped to open the book detail.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasAuthor = book.author.trim().isNotEmpty;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          book.title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (hasAuthor) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            book.author,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (book.isFinished) ...[
                    const SizedBox(width: AppSpacing.sm),
                    _FinishedBadge(),
                  ],
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              ProgressBar(
                value: book.progressFraction,
                semanticLabel: '${book.title} progress',
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Text(
                    '${book.currentPage} / ${book.totalPages}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    '${book.progressPercent}%',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  if (readToday > 0) _ReadTodayChip(pages: readToday),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small "▲ N today" pill marking pages read today for the book.
class _ReadTodayChip extends StatelessWidget {
  const _ReadTodayChip({required this.pages});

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

/// A check badge marking a finished book (AC-12).
class _FinishedBadge extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    return Icon(
      Icons.check_circle,
      size: 22,
      color: semantic.success,
      semanticLabel: 'Finished',
    );
  }
}
