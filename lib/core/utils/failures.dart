import 'package:equatable/equatable.dart';

/// Base type for all named, user-facing failures in ReadLog.
///
/// "Errors have names" (parent plan — Cross-Cutting Concerns): raw Drift /
/// platform exceptions never reach the UI. Write and form paths return a
/// [Failure] (via [Result]) carrying a friendly [message]; the UI maps it to a
/// snackbar / inline error. [cause] retains the original error for debug-only
/// logging.
sealed class Failure extends Equatable implements Exception {
  const Failure(this.message, {this.cause});

  /// A short, friendly, already-localized-enough-for-MVP message.
  final String message;

  /// The underlying error (Drift / platform), kept for debug logging only —
  /// never surfaced to the user.
  final Object? cause;

  @override
  List<Object?> get props => [message, cause];

  @override
  String toString() => '$runtimeType: $message';
}

/// A persistence-layer failure: a write/read against the database failed
/// (constraint violation, I/O error, a transaction that rolled back, …).
///
/// Surfaced by the repositories on the write path so a failed page update or
/// CRUD op shows a friendly message instead of a raw Drift exception (AC-18).
final class DatabaseFailure extends Failure {
  const DatabaseFailure(super.message, {super.cause});

  /// Wraps an arbitrary caught [error] from the data layer with a default
  /// friendly message, preserving the original as [cause].
  factory DatabaseFailure.from(
    Object error, {
    String message = 'Something went wrong saving your data.',
  }) =>
      DatabaseFailure(message, cause: error);
}

/// A backup export/import failure: a file could not be read, the JSON was
/// malformed, or it was made by an incompatible app version.
///
/// Raised by `BackupService` so the Settings UI shows a friendly message
/// instead of a raw `FormatException` / `BackupVersionException` / I/O error
/// (SP-10 / AC-19). The replace-import is transactional, so a failure here
/// means the existing data was left fully intact (TC-BAK-SVC-002).
final class BackupFailure extends Failure {
  const BackupFailure(super.message, {super.cause});
}

/// A validation failure: user input violated a rule before any write was
/// attempted (e.g. empty title, `totalPages <= 0`, page out of range).
///
/// The shared `ProgressEngine.isValidPage` predicate backs the page checks;
/// the cubits raise this so the form shows an inline error with no silent
/// clamp (AC-01 / AC-05).
final class ValidationFailure extends Failure {
  const ValidationFailure(super.message, {this.field, super.cause});

  /// The offending field (e.g. `'title'`, `'totalPages'`, `'page'`), so the
  /// UI can attach the error to the right input.
  final String? field;

  @override
  List<Object?> get props => [message, field, cause];
}
