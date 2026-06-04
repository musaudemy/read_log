import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/book.dart';
import '../../domain/book_repository.dart';

part 'books_state.dart';

/// Drives the Books list screen.
///
/// Subscribes to the repository's two reactive streams — active and finished
/// books — and merges their latest values into a single [BooksLoaded] state, so
/// the list and the collapsible "Finished" section update live on any write
/// (AC-04/09/12). Delete is delegated to the repo; the list refresh arrives via
/// the streams (TC-BLOC-BOOKS-006), so no manual reload is needed.
///
/// All state is [Equatable] (AC-NF3). The clock isn't needed here — this cubit
/// only reads — so none is injected.
class BooksCubit extends Cubit<BooksState> {
  BooksCubit(this._repository) : super(const BooksLoading()) {
    _subscribe();
  }

  final BookRepository _repository;

  StreamSubscription<List<Book>>? _activeSub;
  StreamSubscription<List<Book>>? _finishedSub;

  /// The latest values from each stream, merged on every emission so a state
  /// always carries both lists (one stream firing must not blank the other).
  List<Book> _active = const [];
  List<Book> _finished = const [];
  bool _activeReady = false;
  bool _finishedReady = false;

  void _subscribe() {
    _activeSub = _repository.watchActiveBooks().listen(
      (books) {
        _active = books;
        _activeReady = true;
        _emitLoaded();
      },
      onError: _onError,
    );
    _finishedSub = _repository.watchFinishedBooks().listen(
      (books) {
        _finished = books;
        _finishedReady = true;
        _emitLoaded();
      },
      onError: _onError,
    );
  }

  void _emitLoaded() {
    // Wait until both streams have produced at least one value so the first
    // Loaded state is complete rather than half-populated.
    if (!_activeReady || !_finishedReady) return;
    emit(BooksLoaded(active: _active, finished: _finished));
  }

  void _onError(Object error, StackTrace _) {
    // A stream error must not crash the app (TC-BLOC-BOOKS-005); surface a
    // friendly state instead.
    emit(const BooksError('Could not load your books.'));
  }

  /// Deletes the book with [id]. The list updates via the active/finished
  /// streams once the row is gone (AC-03 / TC-BLOC-BOOKS-006). The confirm
  /// dialog is the caller's responsibility (`confirmDestructive`).
  Future<void> deleteBook(int id) async {
    await _repository.deleteBook(id);
  }

  @override
  Future<void> close() async {
    await _activeSub?.cancel();
    await _finishedSub?.cancel();
    return super.close();
  }
}
