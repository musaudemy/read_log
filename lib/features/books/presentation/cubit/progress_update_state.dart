part of 'progress_update_cubit.dart';

/// State for [ProgressUpdateCubit]. Sealed for exhaustive UI handling; every
/// variant is [Equatable] (AC-NF3).
sealed class ProgressUpdateState extends Equatable {
  const ProgressUpdateState();

  const factory ProgressUpdateState.idle() = ProgressUpdateIdle;
  const factory ProgressUpdateState.submitting() = ProgressUpdateSubmitting;
  const factory ProgressUpdateState.success({
    required int pagesReadToday,
    required bool justFinished,
    required int previousPage,
  }) = ProgressUpdateSuccess;
  const factory ProgressUpdateState.validationError(String message) =
      ProgressUpdateValidationError;
  const factory ProgressUpdateState.failure(String message) =
      ProgressUpdateFailure;

  @override
  List<Object?> get props => [];
}

/// Nothing in flight; the editor sits at the book's current page.
final class ProgressUpdateIdle extends ProgressUpdateState {
  const ProgressUpdateIdle();
}

/// A valid update is being persisted.
final class ProgressUpdateSubmitting extends ProgressUpdateState {
  const ProgressUpdateSubmitting();
}

/// The page was saved.
final class ProgressUpdateSuccess extends ProgressUpdateState {
  const ProgressUpdateSuccess({
    required this.pagesReadToday,
    required this.justFinished,
    required this.previousPage,
  });

  /// Pages read today for this book after the update — drives the transient
  /// "▲ N pages today" snackbar.
  final int pagesReadToday;

  /// True when this update crossed the book into finished — drives the
  /// "Marked finished — Undo" snackbar (reversible auto-finish).
  final bool justFinished;

  /// The page the book was on before this update — the [undo] target.
  final int previousPage;

  @override
  List<Object?> get props => [pagesReadToday, justFinished, previousPage];
}

/// The entered page failed `isValidPage` — render [message] inline; nothing
/// was written (no silent clamp).
final class ProgressUpdateValidationError extends ProgressUpdateState {
  const ProgressUpdateValidationError(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}

/// The repository returned a failure (e.g. [DatabaseFailure]); show [message]
/// as a snackbar — no crash (TC-BLOC-UPD-006).
final class ProgressUpdateFailure extends ProgressUpdateState {
  const ProgressUpdateFailure(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}
