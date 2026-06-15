import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../domain/book.dart';
import 'book_cover_placeholder.dart';

/// A single cover-image card in the 3-shelf library (design-spec A.2).
///
/// Anatomy (top→bottom): a 2:3 cover region (the decoded [coverBytes] image or a
/// [BookCoverPlaceholder]), with overlays — a finished check (Finished shelf), a
/// "▲ N today" pill ([readToday] > 0), a missing-file warning badge
/// ([fileMissing], design-spec E.2) — a slim [ProgressBar] hugging the cover's
/// bottom edge on the **Reading** shelf only, then a 2-line title + 1-line
/// author block beneath.
///
/// Renders only — all progress math comes off the [Book]'s `ProgressEngine`
/// getters (no math in the widget). Tokens-only: every color is a
/// `ColorScheme`/`AppSemanticColors` role, every dimension an `AppSpacing` /
/// `AppRadius` token (the 2:3 ratio + the 22/18 icon sizes are the only
/// spec-sanctioned literals).
class BookCoverCard extends StatelessWidget {
  const BookCoverCard({
    required this.book,
    this.coverBytes,
    this.readToday = 0,
    this.fileMissing = false,
    this.onTap,
    this.onLongPress,
    super.key,
  });

  /// The book to render.
  final Book book;

  /// The cached cover image **bytes** (raw FB2 `<binary>`, JPEG/PNG), or `null`
  /// → render the placeholder. Rendered via [Image.memory] (decode-by-content,
  /// `cacheWidth`-bounded) — the same in-memory decode path the reader's image
  /// nodes use, so a coverless or undecodable cover never blocks (and so the
  /// card is deterministically pumpable in widget tests; `Image.file`'s disk
  /// read never resolves under the fake-async test clock).
  final Uint8List? coverBytes;

  /// Pages read today for this book; the "read today" pill shows only when > 0.
  final int readToday;

  /// Whether the backing `.fb2` is gone from disk (design-spec E.2): the card
  /// gets a warning badge and a "File missing" author line.
  final bool fileMissing;

  /// Tapped to open the reader (or, for a missing file, the recovery dialog).
  final VoidCallback? onTap;

  /// Long-pressed to open the quick-actions menu (AC-6A). Additive — the tap
  /// behaviour is unchanged.
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasAuthor = book.author.trim().isNotEmpty;
    final showProgress = book.isStarted && book.finishedAt == null;

    return Semantics(
      button: true,
      label: '${book.title}'
          '${hasAuthor ? ' by ${book.author}' : ''}, '
          '${book.progressPercent}% read',
      child: ExcludeSemantics(
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: AspectRatio(
                    aspectRatio: 2 / 3,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _cover(),
                        if (showProgress)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: ProgressBar(
                              value: book.progressFraction,
                              height: 4,
                              semanticLabel: '${book.title} progress',
                            ),
                          ),
                        if (book.finishedAt != null)
                          const Positioned(
                            top: AppSpacing.sm,
                            right: AppSpacing.sm,
                            child: _FinishedBadge(),
                          ),
                        if (fileMissing)
                          const Positioned(
                            top: AppSpacing.sm,
                            left: AppSpacing.sm,
                            child: _MissingFileBadge(),
                          ),
                        if (readToday > 0)
                          Positioned(
                            bottom: AppSpacing.sm,
                            left: AppSpacing.sm,
                            child: ReadTodayChip(pages: readToday),
                          ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        book.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (fileMissing) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'File missing',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.error,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ] else if (hasAuthor) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          book.author,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _cover() {
    final bytes = coverBytes;
    if (bytes == null || bytes.isEmpty) {
      return BookCoverPlaceholder(title: book.title);
    }
    return Image.memory(
      bytes,
      fit: BoxFit.cover,
      // Bounded decode (design-spec bounded-memory discipline): cap the decoded
      // width to a generous cover size so a large source image never rasterises
      // full-size off-screen. Decode-by-content (format-agnostic), mirroring the
      // reader's ReaderImageView image path.
      cacheWidth: 360,
      // Degrade to the placeholder if the bytes fail to decode — never a broken
      // image glyph (design-spec E.1).
      errorBuilder: (context, error, stack) =>
          BookCoverPlaceholder(title: book.title),
    );
  }
}

/// The finished check badge (design-spec A.2): a success-tinted circular chip so
/// it reads on a busy cover.
class _FinishedBadge extends StatelessWidget {
  const _FinishedBadge();

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: semantic.successContainer,
        shape: BoxShape.circle,
      ),
      child: Icon(
        Icons.check_circle,
        size: 22,
        color: semantic.success,
        semanticLabel: 'Finished',
      ),
    );
  }
}

/// The missing-file warning badge (design-spec E.2): an error-tinted circular
/// chip so a book whose `.fb2` vanished is obvious at a glance.
class _MissingFileBadge extends StatelessWidget {
  const _MissingFileBadge();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer,
        shape: BoxShape.circle,
      ),
      child: Icon(
        Icons.error_outline,
        size: 18,
        color: colorScheme.onErrorContainer,
        semanticLabel: 'File missing',
      ),
    );
  }
}
