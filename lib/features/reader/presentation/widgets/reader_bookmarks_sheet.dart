import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/fb2/synthetic_pages.dart';
import '../../../../core/theme/theme.dart';
import '../../domain/highlight.dart';
import '../../domain/user_bookmark.dart';
import '../cubit/reader_cubit.dart';

/// Opens the **bookmarks sheet** (Epic C) over the [cubit]. Mirrors
/// [showReaderTocSheet]: a scroll-controlled modal bottom sheet with a drag
/// handle + rounded top, tokens-only.
///
/// The sheet hosts a top "➕ Bookmark this page" action (the owner's
/// single-bar-icon decision puts *create* in the sheet, not on the bar), then
/// two labelled **sections** in one scrollable: **Bookmarks** (page + selection
/// marks) and **Highlights** (colored spans — C-S4). Each highlight row shows a
/// leading color **dot** ([HighlightPalette.paletteColor] for the active,
/// day/night-aware palette) + the ellipsized snippet.
///
/// The body is a [BlocBuilder] over [ReaderCubit] so the lists stay **live**:
/// creating a bookmark/highlight (the watch stream re-emits) shows it without
/// re-opening, and a swipe/trailing-delete drops it. Tapping a row closes the
/// sheet and jumps the canvas to the item's offset — a bookmark's `charOffset`
/// (via [ReaderCubit.jumpToBookmark]) or a highlight's **start** offset (via
/// [ReaderCubit.jumpToHighlight]). Both reuse the `jumpToOffset` seam
/// (`isJump: true`), so a jump NEVER advances confirmed progress (AC-C7). Rows
/// are rendered in the order the repo provides (bookmarks by char offset,
/// highlights by start offset).
///
/// **Combined empty-state (AC-C6):** when BOTH lists are empty, one friendly
/// "No bookmarks or highlights yet" card is shown (never two stacked empty
/// blocks). The **Highlights** header is rendered only when there ARE highlights
/// — a populated bookmarks list never shows a lone "no highlights" block.
Future<void> showReaderBookmarksSheet(
  BuildContext context,
  ReaderCubit cubit,
  ReaderLoaded state,
) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
    ),
    builder: (sheetContext) => BlocProvider<ReaderCubit>.value(
      value: cubit,
      child: const _BookmarksSheet(),
    ),
  );
}

class _BookmarksSheet extends StatelessWidget {
  const _BookmarksSheet();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.95,
      builder: (context, scrollController) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Text(
                'Bookmarks',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            // The "➕ Bookmark this page" action lives in the sheet (the bar has
            // a single bookmarks icon — owner decision). Adding keeps the sheet
            // open so the new bookmark appears in the live list below.
            _CreateBookmarkAction(
              onCreate: () => _createBookmark(context),
            ),
            const Divider(height: 1),
            Expanded(
              child: BlocBuilder<ReaderCubit, ReaderState>(
                builder: (context, state) {
                  final bookmarks = state is ReaderLoaded
                      ? state.bookmarks
                      : const <UserBookmark>[];
                  final highlights = state is ReaderLoaded
                      ? state.highlights
                      : const <Highlight>[];
                  final totalChars =
                      state is ReaderLoaded ? state.book.totalChars : 0;
                  // The day/night-aware palette for the color dots — the SAME
                  // source the render path uses (C-S3), so the dot matches the
                  // on-page color.
                  final palette = state is ReaderLoaded
                      ? state.settings.palette
                      : ReadingPalette.paper;

                  // Combined empty-state (AC-C6): one card when BOTH lists are
                  // empty — never two stacked "nothing here" blocks.
                  if (bookmarks.isEmpty && highlights.isEmpty) {
                    return _EmptyState(scrollController: scrollController);
                  }

                  // One scrollable holding both sections. Bookmark rows first
                  // (in repo offset order), then — only when there ARE
                  // highlights — a "Highlights" header + the highlight rows.
                  return ListView(
                    controller: scrollController,
                    children: [
                      for (final b in bookmarks)
                        _BookmarkRow(
                          key: ValueKey('bookmark_${b.id}'),
                          bookmark: b,
                          totalChars: totalChars,
                          onTap: () {
                            Navigator.of(context).pop();
                            context.read<ReaderCubit>().jumpToBookmark(b);
                          },
                          onDelete: () =>
                              context.read<ReaderCubit>().deleteBookmark(b.id),
                        ),
                      if (highlights.isNotEmpty) ...[
                        const _SectionHeader(label: 'Highlights'),
                        for (final h in highlights)
                          _HighlightRow(
                            key: ValueKey('highlight_${h.id}'),
                            highlight: h,
                            palette: palette,
                            onTap: () {
                              Navigator.of(context).pop();
                              context.read<ReaderCubit>().jumpToHighlight(h);
                            },
                            onDelete: () => context
                                .read<ReaderCubit>()
                                .deleteHighlight(h.id),
                          ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _createBookmark(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    await context.read<ReaderCubit>().bookmarkCurrentPage();
    // A brief, non-disruptive confirmation; the sheet stays open so the new
    // bookmark shows in the list (via the live watch re-emit).
    messenger?.showSnackBar(
      const SnackBar(
        content: Text('Bookmark saved'),
        duration: Duration(milliseconds: 1200),
      ),
    );
  }
}

/// The top "➕ Bookmark this page" row — a full-width tappable action keyed
/// `bookmark_create`.
class _CreateBookmarkAction extends StatelessWidget {
  const _CreateBookmarkAction({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      key: const Key('bookmark_create'),
      leading: Icon(Icons.add, color: theme.colorScheme.primary),
      title: Text(
        'Bookmark this page',
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
      onTap: onCreate,
    );
  }
}

class _BookmarkRow extends StatelessWidget {
  const _BookmarkRow({
    required this.bookmark,
    required this.totalChars,
    required this.onTap,
    required this.onDelete,
    super.key,
  });

  final UserBookmark bookmark;
  final int totalChars;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    // A subtle "page N" position line (1-based — the same number the badge
    // shows), derived from the bookmark's char offset. `pageForOffset` already
    // clamps to the last page, so a simple `+ 1` gives the display page.
    final page = SyntheticPages.pageForOffset(
          bookmark.charOffset,
          totalChars: totalChars,
        ) +
        1;

    return Dismissible(
      key: ValueKey('dismiss_bookmark_${bookmark.id}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDelete(),
      background: Container(
        alignment: Alignment.centerRight,
        color: colorScheme.errorContainer,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        child: Icon(Icons.delete_outline, color: colorScheme.onErrorContainer),
      ),
      child: ListTile(
        leading: Icon(
          Icons.bookmark_outline,
          color: colorScheme.onSurfaceVariant,
        ),
        title: Text(
          bookmark.title.isEmpty ? 'Bookmark' : bookmark.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall,
        ),
        subtitle: Text(
          'Page $page',
          style: theme.textTheme.bodySmall
              ?.copyWith(color: colorScheme.onSurfaceVariant),
        ),
        trailing: IconButton(
          key: ValueKey('delete_bookmark_${bookmark.id}'),
          icon: Icon(Icons.delete_outline, color: colorScheme.onSurfaceVariant),
          tooltip: 'Delete bookmark',
          onPressed: onDelete,
        ),
        onTap: onTap,
      ),
    );
  }
}

/// A slim labelled section header (matches the top "Bookmarks" title styling)
/// — used for the **Highlights** section so the two lists read as distinct
/// groups. Rendered only when its section is non-empty.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: Text(
        label,
        style:
            theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// One highlight row: a leading **color dot** (the day/night-aware
/// [HighlightPalette.paletteColor] for [palette] — the single color source the
/// render path also uses), the ellipsized [Highlight.snippet] as the title, a
/// trailing delete button, and an `endToStart` swipe-to-delete. Tapping the row
/// closes the sheet + jumps to the highlight's start offset.
class _HighlightRow extends StatelessWidget {
  const _HighlightRow({
    required this.highlight,
    required this.palette,
    required this.onTap,
    required this.onDelete,
    super.key,
  });

  final Highlight highlight;
  final ReadingPalette palette;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final dotColor = HighlightPalette.paletteColor(highlight.colorId, palette);

    return Dismissible(
      key: ValueKey('dismiss_highlight_${highlight.id}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDelete(),
      background: Container(
        alignment: Alignment.centerRight,
        color: colorScheme.errorContainer,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        child: Icon(Icons.delete_outline, color: colorScheme.onErrorContainer),
      ),
      child: ListTile(
        leading: Container(
          key: ValueKey('highlight_dot_${highlight.id}'),
          width: ReadingTokens.highlightSwatchSize,
          height: ReadingTokens.highlightSwatchSize,
          decoration: BoxDecoration(
            color: dotColor,
            shape: BoxShape.circle,
            border: Border.all(color: colorScheme.outlineVariant),
          ),
        ),
        title: Text(
          highlight.snippet.isEmpty ? 'Highlight' : highlight.snippet,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall,
        ),
        trailing: IconButton(
          key: ValueKey('delete_highlight_${highlight.id}'),
          icon: Icon(Icons.delete_outline, color: colorScheme.onSurfaceVariant),
          tooltip: 'Delete highlight',
          onPressed: onDelete,
        ),
        onTap: onTap,
      ),
    );
  }
}

/// The combined empty state (AC-C6) — shown only when there are NO bookmarks
/// AND no highlights, so the sheet never stacks two "nothing here" blocks.
class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.scrollController});

  final ScrollController scrollController;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // A ListView (not a bare Padding) so the drag-to-dismiss gesture still has
    // a scrollable to attach the sheet's scroll controller to.
    return ListView(
      controller: scrollController,
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            key: const Key('bookmarks_empty'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.bookmarks_outlined,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'No bookmarks or highlights yet',
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Tap “Bookmark this page” above, or select text while reading '
                'to highlight it.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
