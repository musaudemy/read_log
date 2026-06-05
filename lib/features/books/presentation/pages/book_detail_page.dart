import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../domain/book.dart';
import '../../domain/book_reading_entry.dart';
import '../../domain/book_repository.dart';
import '../widgets/reminder_field.dart';

/// The **read-only**, FB2-derived book-detail screen (sp-r5 / AC-R6).
///
/// There is no manual page editor here anymore — progress comes from *reading*
/// (sp-r6/r7). The actions are: **Open** (the reader), **Reset reading
/// progress** (a deliberate re-read — AC-R15), and **Delete**. The existing
/// per-book reminder field stays (out of scope to change). It watches the book
/// reactively so a reader-committed update reflects live; on `null` (deleted) it
/// pops.
class BookDetailPage extends StatelessWidget {
  const BookDetailPage({required this.bookId, super.key});

  /// The id of the book to show.
  final int bookId;

  @override
  Widget build(BuildContext context) {
    final repo = getIt<BookRepository>();
    return StreamBuilder<Book?>(
      stream: repo.watchBook(bookId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final book = snapshot.data;
        if (book == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            Navigator.of(context).maybePop();
          });
          return const Scaffold(
            body: Center(child: Text('This book is no longer available.')),
          );
        }
        return BookDetailView(book: book);
      },
    );
  }
}

/// The read-only detail body for a loaded [book]. Split out so widget tests can
/// seed a fixed book.
class BookDetailView extends StatelessWidget {
  const BookDetailView({required this.book, super.key});

  /// The current book snapshot (refreshed by the parent's stream).
  final Book book;

  Future<void> _confirmDelete(BuildContext context) async {
    final ok = await confirmDestructive(
      context,
      title: 'Delete “${book.title}”?',
      message: 'This removes the book and all its reading history. '
          'This cannot be undone.',
    );
    if (!ok || !context.mounted) return;
    await getIt<BookRepository>().deleteBook(book.id);
    if (context.mounted) Navigator.of(context).maybePop();
  }

  Future<void> _confirmReset(BuildContext context) async {
    final ok = await confirmDestructive(
      context,
      title: 'Reset reading progress?',
      message: 'This clears all reading history for “${book.title}” and its '
          'past contribution to your stats and streak. You\'ll start this book '
          'from the beginning. This can\'t be undone.',
      confirmLabel: 'Reset',
    );
    if (!ok || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final result = await getIt<BookRepository>().resetReadingProgress(book.id);
    if (!context.mounted) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            result.isSuccess
                ? 'Reading progress reset.'
                : 'Could not reset progress.',
          ),
        ),
      );
  }

  void _openReader(BuildContext context) => context.push('/reader/${book.id}');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(book.title, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            key: const Key('book_delete_action'),
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _confirmDelete(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          _Header(book: book),
          const SizedBox(height: AppSpacing.xl),
          if (book.isFb2)
            FilledButton.icon(
              key: const Key('open_reader_action'),
              onPressed: () => _openReader(context),
              icon: const Icon(Icons.menu_book_outlined),
              label: const Text('Open'),
            ),
          const SizedBox(height: AppSpacing.md),
          OutlinedButton.icon(
            key: const Key('reset_progress_action'),
            onPressed: () => _confirmReset(context),
            icon: const Icon(Icons.restart_alt),
            label: const Text('Reset reading progress'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          const Divider(),
          ReminderField(book: book),
          const SizedBox(height: AppSpacing.xxl),
          _RecentEntries(book: book),
        ],
      ),
    );
  }
}

/// The book header: author, big progress percent, a wide progress bar, page
/// count and a finished marker.
class _Header extends StatelessWidget {
  const _Header({required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasAuthor = book.author.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasAuthor)
          Text(
            book.author,
            style: theme.textTheme.titleMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        const SizedBox(height: AppSpacing.lg),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            StatTile(
              value: '${book.progressPercent}%',
              label: '${book.currentPage} of ${book.totalPages} pages',
            ),
            const Spacer(),
            if (book.isFinished)
              Chip(
                key: const Key('detail_finished_chip'),
                avatar: Icon(
                  Icons.check_circle,
                  color: context.semanticColors.success,
                  size: 18,
                ),
                label: const Text('Finished'),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        ProgressBar(
          value: book.progressFraction,
          height: 10,
          semanticLabel: 'Reading progress',
        ),
      ],
    );
  }
}

/// The book's recent reading entries (most recent first), fed reactively by the
/// repository so a reader-committed update appears immediately (AC-09).
class _RecentEntries extends StatelessWidget {
  const _RecentEntries({required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final repo = getIt<BookRepository>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Recent reading',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        StreamBuilder<List<BookReadingEntry>>(
          stream: repo.watchRecentEntries(book.id),
          builder: (context, snapshot) {
            final entries = snapshot.data ?? const <BookReadingEntry>[];
            if (entries.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                child: Text(
                  'No reading logged yet — open the book to start reading.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              );
            }
            return Column(
              children: [
                for (final entry in entries) _EntryRow(entry: entry),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// One recent-entry row: the date, pages read that day, and the page reached.
class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry});

  final BookReadingEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final d = entry.date;
    final label = '${d.year}-${_two(d.month)}-${_two(d.day)}';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(label, style: theme.textTheme.bodyMedium),
      subtitle: Text('Reached page ${entry.endPage}'),
      trailing: Text(
        '+${entry.pagesRead}',
        style: theme.textTheme.titleSmall?.copyWith(
          color: context.semanticColors.success,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  String _two(int n) => n.toString().padLeft(2, '0');
}
