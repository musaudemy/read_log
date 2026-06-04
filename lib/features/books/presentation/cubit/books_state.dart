part of 'books_cubit.dart';

/// State for [BooksCubit]. Sealed so the UI can exhaustively switch.
sealed class BooksState extends Equatable {
  const BooksState();

  @override
  List<Object?> get props => [];
}

/// Initial state while the first values from both streams are pending.
final class BooksLoading extends BooksState {
  const BooksLoading();
}

/// Both lists loaded. [active] and [finished] always travel together so the
/// screen renders the active list and the collapsible "Finished" section from
/// one consistent snapshot.
final class BooksLoaded extends BooksState {
  const BooksLoaded({required this.active, required this.finished});

  /// Active (unfinished) books, newest first.
  final List<Book> active;

  /// Finished books, most recently finished first.
  final List<Book> finished;

  /// True on a fresh account: nothing active and nothing finished — drives the
  /// first-run `EmptyState.books` (TC-BLOC-BOOKS-001).
  bool get isEmpty => active.isEmpty && finished.isEmpty;

  @override
  List<Object?> get props => [active, finished];
}

/// A streams-failed state shown instead of crashing (TC-BLOC-BOOKS-005).
final class BooksError extends BooksState {
  const BooksError(this.message);

  /// A friendly, user-facing message.
  final String message;

  @override
  List<Object?> get props => [message];
}
