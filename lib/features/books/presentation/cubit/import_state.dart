part of 'import_cubit.dart';

/// State for [ImportCubit] — the FB2 import funnel (design-spec A.5/A.7).
sealed class ImportState extends Equatable {
  const ImportState();

  @override
  List<Object?> get props => [];
}

/// Nothing in flight (the resting state; also the post-cancel state).
final class ImportIdle extends ImportState {
  const ImportIdle();
}

/// Picking / copying / parsing is in flight — drives the non-blocking
/// "Importing…" affordance (design-spec A.5). Never a full-screen blocker.
final class ImportInProgress extends ImportState {
  const ImportInProgress();
}

/// The FB2 parsed but some required metadata is absent (AC-R2): the UI shows the
/// **metadata-completion sheet** prompting **only** the [missing] fields, with
/// any present field pre-filled from [preview].
final class ImportPromptMissing extends ImportState {
  const ImportPromptMissing(this.preview);

  /// The parsed preview carrying the present fields + the missing-field set.
  final ImportPreview preview;

  /// The fields the user must still supply (a subset of {title, author}).
  Set<Fb2MissingField> get missing => preview.missing;

  @override
  List<Object?> get props => [preview];
}

/// The import committed: a new book with [bookId] now exists in the library
/// (lands in the Not-started shelf). Drives navigation/close of the sheet.
final class ImportDone extends ImportState {
  const ImportDone(this.bookId);

  /// The new book's id.
  final int bookId;

  @override
  List<Object?> get props => [bookId];
}

/// The picked file is already in the library (same content hash — AC-R3). NOT
/// an error: the UI shows a friendly "already in your library" message with an
/// **Open** action that navigates to [duplicateBookId].
final class ImportDuplicate extends ImportState {
  const ImportDuplicate(this.duplicateBookId);

  /// The id of the existing book with the same content.
  final int duplicateBookId;

  @override
  List<Object?> get props => [duplicateBookId];
}

/// A typed, friendly failure (parse failure / unreadable file / DB error). The
/// library is unchanged; the UI shows [message] (never raw XML — AC-PARSE-ROBUST).
final class ImportFailed extends ImportState {
  const ImportFailed(this.message);

  /// A friendly, user-facing message.
  final String message;

  @override
  List<Object?> get props => [message];
}
