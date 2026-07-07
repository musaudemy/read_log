import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/widgets/today_total_app_bar.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../statistics/presentation/cubit/today_total_cubit.dart';
import '../../data/book_file_store.dart';
import '../../domain/book.dart';
import '../../domain/book_repository.dart';
import '../cubit/bookshelf_cubit.dart';
import '../cubit/import_cubit.dart';
import '../widgets/book_cover_card.dart';
import '../widgets/book_quick_actions_sheet.dart';
import '../widgets/missing_metadata_sheet.dart';

/// The Books tab: the 3-shelf cover-card **library** (design-spec Part A /
/// AC-R4/R5). Replaces the old text-row list.
///
/// Provides a fresh [BookshelfCubit] (3-shelf split from one stream) and an
/// [ImportCubit] (the FB2 import funnel — the only way to add a book, AC-R6).
/// Standalone it works as the `/` route; in the home shell it is the Books tab
/// body. The app-wide [TodayTotalCubit] is provided by the shell (or fallen back
/// to the singleton here).
class BookshelfPage extends StatelessWidget {
  const BookshelfPage({super.key});

  @override
  Widget build(BuildContext context) {
    final providers = MultiBlocProvider(
      providers: [
        BlocProvider<BookshelfCubit>(create: (_) => getIt<BookshelfCubit>()),
        BlocProvider<ImportCubit>(create: (_) => getIt<ImportCubit>()),
      ],
      child: const BookshelfView(),
    );

    final hasTodayTotal = context
            .findAncestorWidgetOfExactType<BlocProvider<TodayTotalCubit>>() !=
        null;
    if (hasTodayTotal) return providers;
    return BlocProvider<TodayTotalCubit>.value(
      value: getIt<TodayTotalCubit>(),
      child: providers,
    );
  }
}

/// The library body (assumes a [BookshelfCubit] + [ImportCubit] above it). Split
/// out so widget tests can seed cubits directly.
class BookshelfView extends StatefulWidget {
  const BookshelfView({super.key});

  @override
  State<BookshelfView> createState() => _BookshelfViewState();
}

class _BookshelfViewState extends State<BookshelfView> {
  Shelf _shelf = Shelf.reading;

  /// Opens [book] in the reader. reader-polish-4 Fix A / AC-R1/R2: the bookshelf
  /// does NOT touch the system UI here — it just navigates. (polish-3 applied
  /// immersive *before* the push, which only moved the "bump" onto the bookshelf
  /// — the bars collapsed here, before navigating; reverted.) Hiding the bars is
  /// now deferred to the reader itself, which applies immersive only AFTER its
  /// open transition completes (`_ReaderScreenState._applyImmersiveOnce`), so the
  /// bars stay visible — no jump — through the slide-in. The reader's `dispose`
  /// restores `edgeToEdge`, so backing out returns the app to normal UI.
  void _openReader(BuildContext context, Book book) {
    context.push('/reader/${book.id}');
  }

  void _openDetail(BuildContext context, Book book) =>
      context.push('/book/${book.id}');

  // ---- Import funnel (design-spec A.5/A.7) ---------------------------------

  Future<void> _startImport(BuildContext context) =>
      context.read<ImportCubit>().pickAndImport();

  void _onImportState(BuildContext context, ImportState state) {
    final messenger = ScaffoldMessenger.of(context);
    switch (state) {
      case ImportInProgress():
        messenger
          ..clearSnackBars()
          ..showSnackBar(
            const SnackBar(
              key: Key('importing_snack'),
              content: Text('Importing…'),
              duration: Duration(seconds: 30),
            ),
          );
      case ImportPromptMissing(:final preview):
        messenger.clearSnackBars();
        _promptMissing(context, preview);
      case ImportDuplicate(:final duplicateBookId):
        messenger
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              content: const Text('You already have this book.'),
              action: SnackBarAction(
                label: 'Open',
                onPressed: () => context.push('/book/$duplicateBookId'),
              ),
            ),
          );
      case ImportDone():
        messenger.clearSnackBars();
      case ImportFailed(:final message):
        messenger
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text(message)));
      case ImportIdle():
        messenger.clearSnackBars();
    }
  }

  Future<void> _promptMissing(BuildContext context, preview) async {
    final cubit = context.read<ImportCubit>();
    final submission = await showMissingMetadataSheet(context, preview);
    if (submission == null) {
      // Dismissed without saving — back to idle (no half-import).
      cubit.reset();
      return;
    }
    await cubit.submitMetadata(
      title: submission.title,
      author: submission.author,
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<ImportCubit, ImportState>(
      listener: _onImportState,
      child: Scaffold(
        appBar: const TodayTotalAppBar(),
        floatingActionButton: BlocBuilder<BookshelfCubit, BookshelfState>(
          builder: (context, state) {
            // The import FAB is hidden on the completely-empty library (the
            // rich empty state carries its own CTA — design-spec A.6); shown on
            // every non-empty shelf so a 2nd/3rd book can be added.
            final empty = state is BookshelfLoaded && state.isCompletelyEmpty;
            if (empty) return const SizedBox.shrink();
            return FloatingActionButton.extended(
              key: const Key('import_book_fab'),
              onPressed: () => _startImport(context),
              icon: const Icon(Icons.file_upload_outlined),
              label: const Text('Import'),
            );
          },
        ),
        body: BlocBuilder<BookshelfCubit, BookshelfState>(
          builder: (context, state) {
            return switch (state) {
              BookshelfLoading() =>
                const Center(child: CircularProgressIndicator()),
              BookshelfError(:final message) => _ErrorView(message: message),
              BookshelfLoaded() => state.isCompletelyEmpty
                  ? _FirstRunEmptyState(onImport: () => _startImport(context))
                  : _LibraryBody(
                      state: state,
                      shelf: _shelf,
                      onShelfChanged: (s) => setState(() => _shelf = s),
                      onTapBook: (book) {
                        if (book.isFb2) {
                          _openReader(context, book);
                        } else {
                          // Legacy (no FB2 file) → read-only detail, not reader.
                          _openDetail(context, book);
                        }
                      },
                    ),
            };
          },
        ),
      ),
    );
  }
}

/// The populated library: the shelf selector + the selected shelf's grid (or its
/// per-shelf empty state).
class _LibraryBody extends StatelessWidget {
  const _LibraryBody({
    required this.state,
    required this.shelf,
    required this.onShelfChanged,
    required this.onTapBook,
  });

  final BookshelfLoaded state;
  final Shelf shelf;
  final ValueChanged<Shelf> onShelfChanged;
  final ValueChanged<Book> onTapBook;

  @override
  Widget build(BuildContext context) {
    final books = state.booksFor(shelf);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
          ),
          child: _ShelfSelector(
            shelf: shelf,
            readingCount: state.reading.length,
            notStartedCount: state.notStarted.length,
            finishedCount: state.finished.length,
            onChanged: onShelfChanged,
          ),
        ),
        Expanded(
          child: books.isEmpty
              ? _ShelfEmptyState(shelf: shelf)
              : _CoverGrid(books: books, shelf: shelf, onTapBook: onTapBook),
        ),
      ],
    );
  }
}

/// The `SegmentedButton<Shelf>` shelf selector (design-spec A.1) with per-shelf
/// counts when > 0.
class _ShelfSelector extends StatelessWidget {
  const _ShelfSelector({
    required this.shelf,
    required this.readingCount,
    required this.notStartedCount,
    required this.finishedCount,
    required this.onChanged,
  });

  final Shelf shelf;
  final int readingCount;
  final int notStartedCount;
  final int finishedCount;
  final ValueChanged<Shelf> onChanged;

  String _label(String base, int count) => count > 0 ? '$base $count' : base;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<Shelf>(
        key: const Key('shelf_selector'),
        segments: [
          ButtonSegment(
            value: Shelf.reading,
            label: Text(_label('Reading', readingCount)),
          ),
          ButtonSegment(
            value: Shelf.notStarted,
            label: Text(_label('Not started', notStartedCount)),
          ),
          ButtonSegment(
            value: Shelf.finished,
            label: Text(_label('Finished', finishedCount)),
          ),
        ],
        selected: {shelf},
        showSelectedIcon: false,
        onSelectionChanged: (selection) => onChanged(selection.first),
      ),
    );
  }
}

/// The 3-column cover-card grid (denser tiles — 2026-06-16 owner request).
class _CoverGrid extends StatelessWidget {
  const _CoverGrid({
    required this.books,
    required this.shelf,
    required this.onTapBook,
  });

  final List<Book> books;
  final Shelf shelf;
  final ValueChanged<Book> onTapBook;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        // Clear the extended FAB at the bottom.
        AppSpacing.xxl * 2,
      ),
      // Exactly 3 tiles per row (a fixed count, not a max-extent — so a wider
      // phone never spills to 4). The denser tiles drop the author line; the
      // aspect ratio is tuned so the 2:3 cover keeps its shape at the narrower
      // width with the 2-line title beneath.
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: AppSpacing.md,
        mainAxisSpacing: AppSpacing.lg,
        childAspectRatio: 0.50,
      ),
      itemCount: books.length,
      itemBuilder: (context, index) {
        final book = books[index];
        return _CoverCardLoader(
          key: Key('cover_card_${book.id}'),
          book: book,
          onTap: () => onTapBook(book),
        );
      },
    );
  }
}

/// Resolves a book's cached cover path + its file-present state, then renders the
/// [BookCoverCard]. Cover/missing-file resolution is async (off the build), so a
/// card renders the placeholder until the cover resolves — never blocking.
class _CoverCardLoader extends StatelessWidget {
  const _CoverCardLoader({required this.book, required this.onTap, super.key});

  final Book book;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final repo = getIt<BookRepository>();
    return FutureBuilder<_CardData>(
      future: _resolve(repo),
      builder: (context, snapshot) {
        final data = snapshot.data;
        return BookCoverCard(
          book: book,
          coverBytes: data?.coverBytes,
          fileMissing: data?.fileMissing ?? false,
          onTap: () {
            if (data?.fileMissing ?? false) {
              _showMissingFileDialog(context);
            } else {
              onTap();
            }
          },
          // Long-press → quick-actions menu (AC-6A). This context sits under the
          // BookshelfCubit provider (same as the missing-file dialog's
          // deleteBook) and stays mounted while the menu/follow-ups are open, so
          // it is the safe host for the confirm dialogs + edit sheets.
          onLongPress: () => showBookQuickActions(
            context,
            book,
            context.read<BookshelfCubit>(),
          ),
        );
      },
    );
  }

  Future<_CardData> _resolve(BookRepository repo) async {
    final path = await repo.coverPath(book.id);
    // Read the (small, already-extracted) cover bytes off the resolved path and
    // hand them to the card for an Image.memory decode — the disk read stays off
    // the build, and Image.memory's in-memory decode is the deterministic path
    // (Image.file's load never resolves under the widget-test clock — see
    // BookCoverCard.coverBytes). A read failure degrades to the placeholder.
    Uint8List? coverBytes;
    if (path != null) {
      try {
        coverBytes = await File(path).readAsBytes();
      } on FileSystemException {
        coverBytes = null;
      }
    }
    var fileMissing = false;
    final rel = book.filePath;
    if (book.isFb2 && rel != null) {
      // A legacy book has no file (not "missing"); an FB2 book whose file
      // vanished is flagged (design-spec E.2). getIt has the store.
      fileMissing = !await getIt<BookFileStore>().exists(rel);
    }
    return _CardData(coverBytes: coverBytes, fileMissing: fileMissing);
  }

  Future<void> _showMissingFileDialog(BuildContext context) async {
    final action = await showDialog<_MissingFileAction>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Can't find this book"),
        content: Text(
          'The file for “${book.title}” is no longer on this device. You can '
          'remove it from your library, or re-import the same .fb2.',
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.of(context).pop(_MissingFileAction.cancel),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(context).pop(_MissingFileAction.reimport),
            child: const Text('Re-import'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () =>
                Navigator.of(context).pop(_MissingFileAction.remove),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (!context.mounted || action == null) return;
    switch (action) {
      case _MissingFileAction.cancel:
        break;
      case _MissingFileAction.reimport:
        await context.read<ImportCubit>().pickAndImport();
      case _MissingFileAction.remove:
        final ok = await confirmDestructive(
          context,
          title: 'Remove “${book.title}”?',
          message: 'This removes the book and all its reading history. '
              'This cannot be undone.',
        );
        if (ok && context.mounted) {
          await context.read<BookshelfCubit>().deleteBook(book.id);
        }
    }
  }
}

enum _MissingFileAction { cancel, reimport, remove }

/// The async-resolved card inputs (cover bytes + missing-file flag).
class _CardData {
  const _CardData({required this.coverBytes, required this.fileMissing});
  final Uint8List? coverBytes;
  final bool fileMissing;
}

/// Per-shelf zero state (design-spec A.4) — copy is final and shipped verbatim.
class _ShelfEmptyState extends StatelessWidget {
  const _ShelfEmptyState({required this.shelf});

  final Shelf shelf;

  @override
  Widget build(BuildContext context) {
    return switch (shelf) {
      Shelf.reading => const EmptyState(
          icon: Icons.auto_stories_outlined,
          title: 'Nothing on the go',
          subtitle: 'Open a book from Not started, or import a new one.',
        ),
      Shelf.notStarted => const EmptyState(
          icon: Icons.bookmark_added_outlined,
          title: 'No unread books',
          subtitle: 'Imported books waiting to be opened show up here.',
        ),
      Shelf.finished => const EmptyState(
          icon: Icons.emoji_events_outlined,
          title: 'No finished books yet',
          subtitle:
              "Books you complete land here — a record of everything you've read.",
        ),
    };
  }
}

/// The first-run "how to add a book" empty state (design-spec A.6 / CEO R-4):
/// the rich import guidance shown whenever the entire library is empty.
class _FirstRunEmptyState extends StatelessWidget {
  const _FirstRunEmptyState({required this.onImport});

  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.auto_stories_outlined,
              size: 56,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Import a book to start reading',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'ReadLog reads .fb2 e-books. Import one and your pages-read fills '
              'in automatically as you read.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            FilledButton.icon(
              key: const Key('import_book_fab'),
              onPressed: onImport,
              icon: const Icon(Icons.file_upload_outlined),
              label: const Text('Import .fb2'),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'No .fb2 files? Many free books are at public-domain sites.',
              textAlign: TextAlign.center,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A friendly error body shown when the library stream fails (no crash).
class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.error_outline,
      title: 'Something went wrong',
      subtitle: message,
    );
  }
}
