part of 'bookshelf_cubit.dart';

/// Which library shelf is currently selected (design-spec A.1). The cubit
/// derives all three from one stream; the page picks which to show.
enum Shelf { reading, notStarted, finished }

/// State for [BookshelfCubit]. Sealed so the UI can exhaustively switch.
sealed class BookshelfState extends Equatable {
  const BookshelfState();

  @override
  List<Object?> get props => [];
}

/// Initial state while the first value from `watchAllBooks` is pending.
final class BookshelfLoading extends BookshelfState {
  const BookshelfLoading();
}

/// All three shelves, derived in the cubit from ONE `watchAllBooks` snapshot
/// (Eng C9 / L11). The shelves always travel together so a single emission
/// renders a consistent library.
final class BookshelfLoaded extends BookshelfState {
  const BookshelfLoaded({
    required this.reading,
    required this.notStarted,
    required this.finished,
  });

  /// Books being read: started (confirmed reading) and not finished.
  final List<Book> reading;

  /// Imported-but-untouched books: not started and not finished.
  final List<Book> notStarted;

  /// Completed books (`finishedAt != null`).
  final List<Book> finished;

  /// The books for [shelf].
  List<Book> booksFor(Shelf shelf) => switch (shelf) {
        Shelf.reading => reading,
        Shelf.notStarted => notStarted,
        Shelf.finished => finished,
      };

  /// True on a fresh account: every shelf empty — drives the first-run "how to
  /// import" empty state (CEO R-4 / design-spec A.6).
  bool get isCompletelyEmpty =>
      reading.isEmpty && notStarted.isEmpty && finished.isEmpty;

  @override
  List<Object?> get props => [reading, notStarted, finished];
}

/// A streams-failed state shown instead of crashing (graceful — AC-R19).
final class BookshelfError extends BookshelfState {
  const BookshelfError(this.message);

  /// A friendly, user-facing message.
  final String message;

  @override
  List<Object?> get props => [message];
}
