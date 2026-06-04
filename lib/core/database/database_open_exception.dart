/// Thrown when the local Drift/SQLite database cannot be opened (corrupt file,
/// failed migration, locked/inaccessible storage, …).
///
/// The bootstrap (`main.dart`) and the app shell (SP-07) catch this to render a
/// recovery screen instead of crashing on launch (AC-18 / F4). It is distinct
/// from [DatabaseFailure] (a failed operation on an *already-open* DB).
class DatabaseOpenException implements Exception {
  const DatabaseOpenException(this.message, {this.cause});

  /// Friendly, user-facing message for the recovery screen.
  final String message;

  /// The underlying error (kept for debug-only logging).
  final Object? cause;

  @override
  String toString() => 'DatabaseOpenException: $message';
}
