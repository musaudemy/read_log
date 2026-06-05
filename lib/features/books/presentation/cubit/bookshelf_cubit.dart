import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/book.dart';
import '../../domain/book_repository.dart';

part 'bookshelf_state.dart';

/// Drives the 3-shelf library (design-spec Part A / AC-R4).
///
/// Per **Eng C9 / L11**, it subscribes to a **single** `watchAllBooks()` stream
/// and splits it **in the cubit** into the three shelves — Reading / Not started
/// / Finished — exactly mirroring the established `HabitsCubit` one-stream
/// pattern, NOT three separate DB watch queries. Each shelf is a derived view of
/// the same snapshot, so a book transitions shelves reactively on any write
/// (e.g. Not started → Reading once the reader confirms progress — AC-R16).
///
/// Shelf rule (test-specs §2.5.1):
///  * **Finished**    — `finishedAt != null`
///  * **Reading**     — started (`book.isStarted`) and not finished
///  * **Not started** — not started and not finished
///
/// All state is [Equatable]. The cubit only reads, so no clock is injected.
class BookshelfCubit extends Cubit<BookshelfState> {
  BookshelfCubit(this._repository) : super(const BookshelfLoading()) {
    _subscribe();
  }

  final BookRepository _repository;

  StreamSubscription<List<Book>>? _sub;

  void _subscribe() {
    _sub = _repository.watchAllBooks().listen(_onBooks, onError: _onError);
  }

  void _onBooks(List<Book> books) {
    final reading = <Book>[];
    final notStarted = <Book>[];
    final finished = <Book>[];
    for (final book in books) {
      if (book.finishedAt != null) {
        finished.add(book);
      } else if (book.isStarted) {
        reading.add(book);
      } else {
        notStarted.add(book);
      }
    }
    emit(
      BookshelfLoaded(
        reading: reading,
        notStarted: notStarted,
        finished: finished,
      ),
    );
  }

  void _onError(Object error, StackTrace _) {
    // A stream error must not crash the app (TC-R5-SHELF-008); surface a
    // friendly state instead.
    emit(const BookshelfError('Could not load your library.'));
  }

  /// Deletes the book with [id]. The library updates via `watchAllBooks` once
  /// the row is gone. The confirm dialog is the caller's responsibility
  /// (`confirmDestructive`).
  Future<void> deleteBook(int id) async {
    await _repository.deleteBook(id);
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
