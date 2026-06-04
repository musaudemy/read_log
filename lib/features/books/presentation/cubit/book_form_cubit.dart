import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/progress/progress_engine.dart';
import '../../../../core/utils/failures.dart';
import '../../../../core/utils/result.dart';
import '../../domain/book.dart';
import '../../domain/book_repository.dart';

part 'book_form_state.dart';

/// Drives the add / edit book form (one cubit reused for both — AC-01/02).
///
/// Validation lives here, not in the widgets, and is built on the shared
/// `ProgressEngine.isValidPage` predicate so the start-page range rule has a
/// single source of truth (no duplicated checks — Review-Driven Updates):
///  * `title` is required (non-blank);
///  * `totalPages` must be `> 0`;
///  * `startPage` must satisfy `isValidPage(start, startPage: 0, total)` i.e.
///    `0 <= start <= totalPages`.
///
/// Invalid input surfaces as **per-field errors** on the state (inline, no
/// silent clamp) and the repository is **not** called (TC-BLOC-FORM-002..006).
/// On a valid submit it calls `repo.addBook`/`repo.updateBook`, mapping the
/// returned [Result] into a [FormSubmitSuccess] or [FormSubmitFailure]. The
/// `now` for new books comes from an injected [clock] so "createdAt" is
/// testable.
class BookFormCubit extends Cubit<BookFormState> {
  /// Creates the cubit for adding a new book ([editing] is null) or editing an
  /// existing one ([editing] supplied — its fields seed the form).
  BookFormCubit(
    this._repository, {
    Book? editing,
    DateTime Function() clock = DateTime.now,
  })  : _editing = editing,
        _clock = clock,
        super(BookFormState.initial(editing));

  final BookRepository _repository;
  final Book? _editing;
  final DateTime Function() _clock;

  /// Whether this form edits an existing book (vs. adding a new one).
  bool get isEditing => _editing != null;

  // ---- Field changes (clear that field's error as the user types) ----------

  void titleChanged(String value) => emit(
        state.copyWith(title: value, clearTitleError: true, resetStatus: true),
      );

  void authorChanged(String value) =>
      emit(state.copyWith(author: value, resetStatus: true));

  void totalPagesChanged(String value) => emit(
        state.copyWith(
          totalPages: value,
          clearTotalPagesError: true,
          resetStatus: true,
        ),
      );

  void startPageChanged(String value) => emit(
        state.copyWith(
          startPage: value,
          clearStartPageError: true,
          resetStatus: true,
        ),
      );

  // ---- Submit --------------------------------------------------------------

  /// Validates the current field values and, if valid, persists via the repo.
  ///
  /// Returns the [Result] of the write (or a synthesized [ValidationFailure]
  /// result when validation fails) so the caller/test has the typed outcome;
  /// the same outcome is also reflected on the emitted state.
  Future<Result<void>> submit() async {
    final title = state.title.trim();
    final totalPages = int.tryParse(state.totalPages.trim());
    // startPage is optional and defaults to 0 when left blank.
    final startRaw = state.startPage.trim();
    final startPage = startRaw.isEmpty ? 0 : int.tryParse(startRaw);

    String? titleError;
    String? totalPagesError;
    String? startPageError;

    if (title.isEmpty) {
      titleError = 'Title is required';
    }
    if (totalPages == null || totalPages <= 0) {
      totalPagesError = 'Enter a total greater than 0';
    }
    if (startPage == null) {
      startPageError = 'Enter a valid page';
    } else if (totalPages != null &&
        totalPages > 0 &&
        !ProgressEngine.isValidPage(
          startPage,
          startPage: 0,
          totalPages: totalPages,
        )) {
      startPageError = 'Start must be between 0 and $totalPages';
    } else if (totalPages == null && startPage < 0) {
      // Total invalid but a negative start is still independently wrong.
      startPageError = 'Enter a valid page';
    }

    final hasError =
        titleError != null || totalPagesError != null || startPageError != null;
    if (hasError) {
      emit(
        state.copyWith(
          status: FormSubmitStatus.failure,
          titleError: titleError,
          totalPagesError: totalPagesError,
          startPageError: startPageError,
          failure: const ValidationFailure('Please fix the errors above.'),
        ),
      );
      return Result.failure(
        ValidationFailure(
          titleError ?? totalPagesError ?? startPageError ?? 'Invalid input',
        ),
      );
    }

    // All validated and non-null past this point.
    final validTotal = totalPages!;
    final validStart = startPage!;
    final validAuthor = state.author.trim();

    emit(state.copyWith(status: FormSubmitStatus.submitting));

    final Result<void> result;
    if (_editing != null) {
      result = await _repository.updateBook(
        _editing.copyWith(
          title: title,
          author: validAuthor,
          totalPages: validTotal,
          startPage: validStart,
        ),
      );
    } else {
      final addResult = await _repository.addBook(
        title: title,
        author: validAuthor,
        totalPages: validTotal,
        startPage: validStart,
        now: _clock(),
      );
      // Normalize Result<int> → Result<void> for a uniform return type.
      result = addResult.when(
        onSuccess: (_) => const Result.success(null),
        onFailure: Result.failure,
      );
    }

    result.when(
      onSuccess: (_) => emit(state.copyWith(status: FormSubmitStatus.success)),
      onFailure: (failure) => emit(
        state.copyWith(status: FormSubmitStatus.failure, failure: failure),
      ),
    );
    return result;
  }
}
