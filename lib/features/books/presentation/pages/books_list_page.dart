import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/widgets/today_total_app_bar.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../statistics/presentation/cubit/today_total_cubit.dart';
import '../../domain/book.dart';
import '../cubit/books_cubit.dart';
import '../widgets/book_tile.dart';

/// The Books tab: the active reading list with a collapsible "Finished"
/// section, a FAB to add a book, and a first-run empty state.
///
/// This is the screen entry point — it provides a fresh [BooksCubit] from DI so
/// the body can consume it. In SP-07 it is embedded as the Books tab of the
/// home shell; standalone it works as a route at `/`.
class BooksListPage extends StatelessWidget {
  const BooksListPage({super.key});

  @override
  Widget build(BuildContext context) {
    final booksProvider = BlocProvider<BooksCubit>(
      create: (_) => getIt<BooksCubit>(),
      child: const BooksListView(),
    );

    // The home shell (SP-07) provides the app-wide TodayTotalCubit above this
    // page so the shared app bar reads it; standalone (or in a test that didn't
    // seed one) fall back to the singleton so the headline still resolves.
    final hasTodayTotal = context
            .findAncestorWidgetOfExactType<BlocProvider<TodayTotalCubit>>() !=
        null;
    if (hasTodayTotal) return booksProvider;
    return BlocProvider<TodayTotalCubit>.value(
      value: getIt<TodayTotalCubit>(),
      child: booksProvider,
    );
  }
}

/// The Books list body (assumes a [BooksCubit] is provided above it). Split out
/// so widget tests can seed a mock cubit directly.
class BooksListView extends StatelessWidget {
  const BooksListView({super.key});

  void _openNew(BuildContext context) => context.push('/book/new');

  void _openDetail(BuildContext context, Book book) =>
      context.push('/book/${book.id}');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const TodayTotalAppBar(),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('add_book_fab'),
        onPressed: () => _openNew(context),
        icon: const Icon(Icons.add),
        label: const Text('Add book'),
      ),
      body: BlocBuilder<BooksCubit, BooksState>(
        builder: (context, state) {
          return switch (state) {
            BooksLoading() => const Center(child: CircularProgressIndicator()),
            BooksError(:final message) => _ErrorView(message: message),
            BooksLoaded(:final active, :final finished) => state.isEmpty
                ? EmptyState.books(onAction: () => _openNew(context))
                : _BooksList(
                    active: active,
                    finished: finished,
                    onTapBook: (book) => _openDetail(context, book),
                  ),
          };
        },
      ),
    );
  }
}

/// The populated list: active books, then a collapsible "Finished" section.
class _BooksList extends StatelessWidget {
  const _BooksList({
    required this.active,
    required this.finished,
    required this.onTapBook,
  });

  final List<Book> active;
  final List<Book> finished;
  final ValueChanged<Book> onTapBook;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        // Leave room for the FAB at the bottom.
        AppSpacing.xxl * 2,
      ),
      children: [
        if (active.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
            child: Text(
              'No active books — every book is finished. Nice!',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          )
        else
          for (final book in active)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: BookTile(
                key: Key('book_tile_${book.id}'),
                book: book,
                onTap: () => onTapBook(book),
              ),
            ),
        if (finished.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          _FinishedSection(books: finished, onTapBook: onTapBook),
        ],
      ],
    );
  }
}

/// A collapsible "Finished (N)" section listing finished books (AC-12).
class _FinishedSection extends StatelessWidget {
  const _FinishedSection({required this.books, required this.onTapBook});

  final List<Book> books;
  final ValueChanged<Book> onTapBook;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: const Key('finished_section'),
        initiallyExpanded: false,
        title: Text('Finished (${books.length})'),
        childrenPadding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        children: [
          for (final book in books)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: BookTile(
                key: Key('book_tile_${book.id}'),
                book: book,
                onTap: () => onTapBook(book),
              ),
            ),
        ],
      ),
    );
  }
}

/// A friendly error body shown when the book streams fail (no crash).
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
