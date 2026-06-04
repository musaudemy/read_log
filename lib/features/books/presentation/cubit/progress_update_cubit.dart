import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/progress/progress_engine.dart';
import '../../../../core/utils/failures.dart';
import '../../domain/book.dart';
import '../../domain/book_repository.dart';

part 'progress_update_state.dart';

/// Drives the "update current page" action on the book-detail screen — the
/// daily action that powers every statistic (AC-05).
///
/// Flow for `setPage(P)`:
///  1. Validate `P` with the shared `ProgressEngine.isValidPage`
///     (`startPage <= P <= totalPages`). Invalid ⇒ emit
///     [ProgressUpdateState.validationError] with an inline message and
///     **return without calling the repo** — no silent clamp (Review-Driven
///     Updates / TC-BLOC-UPD-004/005).
///  2. Call `repo.updateCurrentPage(book.id, P, now: clock())` (the whole core
///     algorithm runs atomically in the repo).
///  3. On success emit [ProgressUpdateState.success] carrying `pagesReadToday`
///     (for the "▲ N pages today" snackbar) and `justFinished` (so the UI can
///     show the "Marked finished — Undo" snackbar when the book crossed into
///     finished — auto-finish + undo, not a blocking dialog).
///
/// [undo] reverses a just-finished update by setting the page back to the
/// pre-update `currentPage`, which clears `finishedAt` in the repo (un-finish —
/// TC-BLOC-UPD-003).
///
/// The book itself comes in via [setBook] (the detail page keeps it fresh from
/// the repo stream) so validation always uses the current `startPage`/`total`.
class ProgressUpdateCubit extends Cubit<ProgressUpdateState> {
  ProgressUpdateCubit(
    this._repository, {
    required Book book,
    DateTime Function() clock = DateTime.now,
  })  : _book = book,
        _clock = clock,
        super(const ProgressUpdateState.idle());

  final BookRepository _repository;
  final DateTime Function() _clock;

  Book _book;

  /// The page the book was on *before* the most recent successful update —
  /// the target for [undo].
  int _pageBeforeUpdate = 0;

  /// The book currently being edited (kept current by the detail page).
  Book get book => _book;

  /// Refreshes the book the cubit validates against (called when the detail
  /// page's book stream emits) without disturbing the action status.
  void setBook(Book book) => _book = book;

  /// Sets the book's current page to [newPage]: validate, then persist.
  Future<void> setPage(int newPage) async {
    if (!ProgressEngine.isValidPage(
      newPage,
      startPage: _book.startPage,
      totalPages: _book.totalPages,
    )) {
      emit(
        ProgressUpdateState.validationError(
          'Enter a page between ${_book.startPage} and ${_book.totalPages}',
        ),
      );
      return;
    }

    final previousPage = _book.currentPage;
    emit(const ProgressUpdateState.submitting());

    final result = await _repository.updateCurrentPage(
      _book.id,
      newPage,
      now: _clock(),
    );

    result.when(
      onSuccess: (pagesReadToday) {
        // A finish transition: the book was not finished before this update but
        // is now (currentPage crossed totalPages).
        final wasFinished = previousPage >= _book.totalPages;
        final isNowFinished = newPage >= _book.totalPages;
        final justFinished = isNowFinished && !wasFinished;
        _pageBeforeUpdate = previousPage;
        emit(
          ProgressUpdateState.success(
            pagesReadToday: pagesReadToday,
            justFinished: justFinished,
            previousPage: previousPage,
          ),
        );
      },
      onFailure: (failure) =>
          emit(ProgressUpdateState.failure(failure.message)),
    );
  }

  /// Quick "+1 page": advance the current page by one (TC-BLOC-UPD-007).
  Future<void> incrementPage() => setPage(_book.currentPage + 1);

  /// Reverses a just-finished update, returning the book to its pre-update page
  /// (which clears `finishedAt` in the repo). Backs the "Undo" snackbar action
  /// (TC-BLOC-UPD-003).
  Future<void> undo() => setPage(_pageBeforeUpdate);
}
