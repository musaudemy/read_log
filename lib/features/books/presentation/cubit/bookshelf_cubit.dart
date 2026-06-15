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
/// All state is [Equatable]. The read path needs no clock; the quick-action
/// [markFinished] write needs "now" for the finish instant, so a `DateTime
/// Function()` [clock] is injected (the project's clock-seam convention — never
/// a hidden `DateTime.now()` in logic). Production defaults to [DateTime.now];
/// the locator threads the app-wide clock so a test entrypoint can fix it.
class BookshelfCubit extends Cubit<BookshelfState> {
  BookshelfCubit(this._repository, {DateTime Function() clock = DateTime.now})
      : _clock = clock,
        super(const BookshelfLoading()) {
    _subscribe();
  }

  final BookRepository _repository;

  /// The app-wide "now" seam — stamps [markFinished]'s finish instant
  /// deterministically under test (parent contract: no hidden `DateTime.now()`).
  final DateTime Function() _clock;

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

  /// Resets the book with [id] for a deliberate re-read (AC-R15 / quick action),
  /// delegating to [BookRepository.resetReadingProgress]. The shelf transitions
  /// back to Not started reactively via `watchAllBooks`. The destructive confirm
  /// is the caller's responsibility (`confirmDestructive`).
  Future<void> resetProgress(int id) async {
    await _repository.resetReadingProgress(id);
  }

  /// Flags the book with [id] finished (AC-6B / quick action), passing the
  /// injected [clock]'s "now" for the finish instant. It moves to the Finished
  /// shelf reactively; today's total / streak / habits are untouched (the repo
  /// writes no reading entry — AC-6D).
  Future<void> markFinished(int id) async {
    await _repository.markFinished(id, now: _clock());
  }

  /// Edits the book's metadata (AC-6C / quick action) — only the **provided**
  /// fields. The library reflects the change live via `watchAllBooks`.
  Future<void> updateMetadata(
    int id, {
    String? title,
    String? author,
    String? seriesName,
    String? seriesIndex,
  }) async {
    await _repository.updateMetadata(
      id,
      title: title,
      author: author,
      seriesName: seriesName,
      seriesIndex: seriesIndex,
    );
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
