part of 'book_form_cubit.dart';

/// Lifecycle of a form submission.
enum FormSubmitStatus {
  /// Editing — no submit attempted yet (or fields changed since last attempt).
  initial,

  /// A valid submit is in flight (repo write pending).
  submitting,

  /// The book was saved.
  success,

  /// Validation failed or the repo returned a failure — see field errors /
  /// [BookFormState.failure].
  failure,
}

/// State for [BookFormCubit].
///
/// Field values are held as raw strings (the user's text); the cubit parses and
/// validates them on submit and writes any messages back into the per-field
/// `*Error` slots so [AppTextField]s render inline errors (no silent clamp).
class BookFormState extends Equatable {
  const BookFormState({
    required this.title,
    required this.author,
    required this.totalPages,
    required this.startPage,
    this.status = FormSubmitStatus.initial,
    this.titleError,
    this.totalPagesError,
    this.startPageError,
    this.failure,
  });

  /// Seeds the form: blank for a new book, or the existing book's values when
  /// [editing] is supplied.
  factory BookFormState.initial(Book? editing) {
    if (editing == null) {
      return const BookFormState(
        title: '',
        author: '',
        totalPages: '',
        startPage: '',
      );
    }
    return BookFormState(
      title: editing.title,
      author: editing.author,
      totalPages: editing.totalPages.toString(),
      // Show a blank start when it's the default 0 so the field reads "optional".
      startPage: editing.startPage == 0 ? '' : editing.startPage.toString(),
    );
  }

  final String title;
  final String author;
  final String totalPages;
  final String startPage;

  final FormSubmitStatus status;

  /// Per-field inline errors (null = valid / pristine).
  final String? titleError;
  final String? totalPagesError;
  final String? startPageError;

  /// A non-field failure (e.g. a repo [DatabaseFailure]) to surface as a
  /// snackbar (TC-BLOC-FORM-012).
  final Failure? failure;

  /// True while a valid submit is being persisted (disables the save button).
  bool get isSubmitting => status == FormSubmitStatus.submitting;

  /// True once the book has been saved (the page pops on this).
  bool get isSuccess => status == FormSubmitStatus.success;

  BookFormState copyWith({
    String? title,
    String? author,
    String? totalPages,
    String? startPage,
    FormSubmitStatus? status,
    String? titleError,
    String? totalPagesError,
    String? startPageError,
    Failure? failure,
    bool clearTitleError = false,
    bool clearTotalPagesError = false,
    bool clearStartPageError = false,
    bool resetStatus = false,
  }) {
    return BookFormState(
      title: title ?? this.title,
      author: author ?? this.author,
      totalPages: totalPages ?? this.totalPages,
      startPage: startPage ?? this.startPage,
      status: resetStatus ? FormSubmitStatus.initial : (status ?? this.status),
      titleError: clearTitleError ? null : (titleError ?? this.titleError),
      totalPagesError: clearTotalPagesError
          ? null
          : (totalPagesError ?? this.totalPagesError),
      startPageError:
          clearStartPageError ? null : (startPageError ?? this.startPageError),
      // A reset (typing) or a fresh status clears any stale top-level failure.
      failure: resetStatus ? null : (failure ?? this.failure),
    );
  }

  @override
  List<Object?> get props => [
        title,
        author,
        totalPages,
        startPage,
        status,
        titleError,
        totalPagesError,
        startPageError,
        failure,
      ];
}
