import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/utils/failures.dart';
import '../../data/backup_service.dart';

part 'backup_state.dart';

/// Drives the Settings → Backup UI: export (save/share a `.zip`) and
/// replace-import (pick a `.zip`).
///
/// Wraps [BackupService] and translates its outcomes into the four [BackupState]
/// variants so the screen can show progress and friendly feedback. All raw
/// errors (`FormatException`, [BackupVersionException], [BackupFailure], I/O) are
/// caught and mapped to a [BackupFailure] message — never surfaced raw (AC-R18).
///
/// The cubit is intentionally thin: it owns no data, only the transient
/// idle/working/success/error status of the last action, so it is registered as
/// a get_it factory (fresh per Settings screen).
class BackupCubit extends Cubit<BackupState> {
  BackupCubit(this._service) : super(const BackupIdle());

  final BackupService _service;

  /// Exports all data as a `.zip` and opens the OS share sheet.
  Future<void> exportAndShare() => _run(
        () => _service.shareBackup(),
        successMessage: 'Backup ready to share.',
        failureMessage: 'Could not create the backup file.',
      );

  /// Replaces ALL local data with the backup [zipBytes] (a confirmed destructive
  /// action).
  ///
  /// On success emits [BackupSuccess]; on a version mismatch / corrupt-or-unsafe
  /// zip / malformed manifest / I/O error emits [BackupError] with a friendly
  /// message. Because the import is atomic (DB transaction + last-step dir swap),
  /// an error means the existing data is left intact.
  Future<void> importFromBytes(List<int> zipBytes) => _run(
        () => _service.importFromBytes(zipBytes),
        successMessage: 'Your data was restored.',
        failureMessage: 'Could not import that file.',
      );

  /// Runs [action] guarded by the working→success/error transition, mapping any
  /// thrown error to a typed [BackupFailure] with the friendliest message
  /// available (the version exception carries its own).
  Future<void> _run(
    Future<void> Function() action, {
    required String successMessage,
    required String failureMessage,
  }) async {
    emit(const BackupWorking());
    try {
      await action();
      emit(BackupSuccess(successMessage));
    } on BackupVersionException catch (error) {
      emit(BackupError(BackupFailure(error.message, cause: error)));
    } on BackupFailure catch (failure) {
      // The service already produced a friendly message (corrupt/unsafe zip,
      // missing manifest) — pass it straight through.
      emit(BackupError(failure));
    } on FormatException catch (error) {
      emit(
        BackupError(
          BackupFailure(
            'That file is not a valid ReadLog backup.',
            cause: error,
          ),
        ),
      );
    } catch (error) {
      emit(BackupError(BackupFailure(failureMessage, cause: error)));
    }
  }

  /// Resets to idle after the screen has shown a success/error (so re-entering
  /// the screen or dismissing a snackbar clears transient feedback).
  void reset() => emit(const BackupIdle());
}
