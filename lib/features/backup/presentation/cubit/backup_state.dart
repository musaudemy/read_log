part of 'backup_cubit.dart';

/// State for [BackupCubit] — the transient status of the last backup action.
/// Sealed so the Settings screen can switch exhaustively; all variants are
/// [Equatable] (AC-NF3).
sealed class BackupState extends Equatable {
  const BackupState();

  /// Whether an export/import is currently running (drives spinners + disables
  /// the action tiles).
  bool get isWorking => this is BackupWorking;

  @override
  List<Object?> get props => [];
}

/// No backup action in progress; the default state.
final class BackupIdle extends BackupState {
  const BackupIdle();
}

/// An export or import is running.
final class BackupWorking extends BackupState {
  const BackupWorking();
}

/// The last action completed successfully; [message] is shown to the user
/// (e.g. via a snackbar).
final class BackupSuccess extends BackupState {
  const BackupSuccess(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}

/// The last action failed; [failure] carries the friendly, named reason.
final class BackupError extends BackupState {
  const BackupError(this.failure);

  final BackupFailure failure;

  /// Convenience accessor for the user-facing message.
  String get message => failure.message;

  @override
  List<Object?> get props => [failure];
}
