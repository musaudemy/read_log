import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../domain/book.dart';
import '../../domain/book_reading_entry.dart';
import '../../domain/book_repository.dart';
import '../cubit/progress_update_cubit.dart';
import '../widgets/progress_editor.dart';
import '../widgets/reminder_field.dart';

/// The book-detail screen: a header, big progress, the [ProgressEditor], the
/// book's recent reading entries, and edit / delete actions.
///
/// It watches the book reactively (`repo.watchBook`) so an edit or a page
/// update reflects live (AC-09); when the book stream yields null (deleted) it
/// pops. Saving a page shows the transient "▲ N pages today" snackbar and, on a
/// finish transition, the reversible "Marked finished — Undo" snackbar
/// (auto-finish + undo — Review-Driven Updates).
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
          // Deleted (or never existed): leave the screen. Navigator.maybePop
          // works both standalone and under a router's Navigator.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            Navigator.of(context).maybePop();
          });
          return const Scaffold(
            body: Center(child: Text('This book is no longer available.')),
          );
        }
        return BlocProvider<ProgressUpdateCubit>(
          create: (_) => getIt<ProgressUpdateCubit>(param1: book),
          child: BookDetailView(book: book),
        );
      },
    );
  }
}

/// The detail body for a loaded [book] (a [ProgressUpdateCubit] is provided
/// above it). Split out so widget tests can seed a mock cubit + fixed book.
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
    // Delete via the repo; the Books list refreshes through its streams (AC-09)
    // and this screen pops back to it.
    await getIt<BookRepository>().deleteBook(book.id);
    if (context.mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ProgressUpdateCubit>();
    // Keep the cubit's validation target in sync with the streamed book.
    cubit.setBook(book);

    return Scaffold(
      appBar: AppBar(
        title: Text(book.title, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            key: const Key('book_edit_action'),
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => context.push('/book/${book.id}/edit'),
          ),
          IconButton(
            key: const Key('book_delete_action'),
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _confirmDelete(context),
          ),
        ],
      ),
      body: BlocListener<ProgressUpdateCubit, ProgressUpdateState>(
        listenWhen: (a, b) => a != b,
        listener: _onStateChanged,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            _Header(book: book),
            const SizedBox(height: AppSpacing.xl),
            BlocBuilder<ProgressUpdateCubit, ProgressUpdateState>(
              builder: (context, state) {
                final isSubmitting = state is ProgressUpdateSubmitting;
                final externalError =
                    state is ProgressUpdateFailure ? state.message : null;
                return ProgressEditor(
                  currentPage: book.currentPage,
                  startPage: book.startPage,
                  totalPages: book.totalPages,
                  isSubmitting: isSubmitting,
                  externalError: externalError,
                  onSave: cubit.setPage,
                );
              },
            ),
            const SizedBox(height: AppSpacing.xl),
            const Divider(),
            ReminderField(book: book),
            const SizedBox(height: AppSpacing.xxl),
            const _RecentEntries(),
          ],
        ),
      ),
    );
  }

  void _onStateChanged(BuildContext context, ProgressUpdateState state) {
    final messenger = ScaffoldMessenger.of(context);
    switch (state) {
      case ProgressUpdateSuccess(
          :final pagesReadToday,
          :final justFinished,
        ):
        messenger.clearSnackBars();
        if (justFinished) {
          // Reversible auto-finish: offer Undo rather than a blocking dialog.
          messenger.showSnackBar(
            SnackBar(
              key: const Key('finish_undo'),
              content: const Text('Marked finished'),
              action: SnackBarAction(
                label: 'Undo',
                onPressed: () => context.read<ProgressUpdateCubit>().undo(),
              ),
            ),
          );
        } else {
          messenger.showSnackBar(
            SnackBar(
              key: const Key('pages_today_snack'),
              content: Text('▲ $pagesReadToday pages today'),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      case ProgressUpdateFailure(:final message):
        messenger
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text(message)));
      case ProgressUpdateValidationError():
      case ProgressUpdateSubmitting():
      case ProgressUpdateIdle():
        break;
    }
  }
}

/// The book header: big progress percent, a wide progress bar, page count and
/// a finished marker.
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
/// repository so a new page update appears immediately (AC-09).
class _RecentEntries extends StatelessWidget {
  const _RecentEntries();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final book = context.read<ProgressUpdateCubit>().book;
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
                  'No reading logged yet — update your page above.',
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
