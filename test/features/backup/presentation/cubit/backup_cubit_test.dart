// BackupCubit specs — the friendly idle→working→success/error mapping.
//
// Mocks BackupService (no real file/DB I/O) and asserts that every raw error
// (BackupVersionException, FormatException, generic) is mapped to a typed
// BackupFailure with a user-facing message (SP-10 / AC-19).
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/backup/backup_model.dart';
import 'package:read_log/core/utils/failures.dart';
import 'package:read_log/features/backup/presentation/cubit/backup_cubit.dart';

import '../../../../helpers/mocks.dart';

void main() {
  late MockBackupService service;

  setUp(() => service = MockBackupService());

  group('exportAndShare', () {
    blocTest<BackupCubit, BackupState>(
      'success → [working, success]',
      build: () {
        when(() => service.shareBackup()).thenAnswer((_) async {});
        return BackupCubit(service);
      },
      act: (cubit) => cubit.exportAndShare(),
      expect: () => [
        const BackupWorking(),
        isA<BackupSuccess>(),
      ],
      verify: (_) => verify(() => service.shareBackup()).called(1),
    );

    blocTest<BackupCubit, BackupState>(
      'failure → [working, error(friendly)]',
      build: () {
        when(() => service.shareBackup()).thenThrow(Exception('disk full'));
        return BackupCubit(service);
      },
      act: (cubit) => cubit.exportAndShare(),
      expect: () => [
        const BackupWorking(),
        isA<BackupError>().having(
          (s) => s.message,
          'message',
          'Could not create the backup file.',
        ),
      ],
    );
  });

  group('importReplace', () {
    blocTest<BackupCubit, BackupState>(
      'success → [working, success]',
      build: () {
        when(() => service.importReplace(any())).thenAnswer((_) async {});
        return BackupCubit(service);
      },
      act: (cubit) => cubit.importReplace('{}'),
      expect: () => [
        const BackupWorking(),
        isA<BackupSuccess>().having(
          (s) => s.message,
          'message',
          'Your data was restored.',
        ),
      ],
    );

    blocTest<BackupCubit, BackupState>(
      'BackupVersionException → error carrying the version message',
      build: () {
        when(() => service.importReplace(any()))
            .thenThrow(const BackupVersionException(999));
        return BackupCubit(service);
      },
      act: (cubit) => cubit.importReplace('{}'),
      expect: () => [
        const BackupWorking(),
        isA<BackupError>()
            .having((s) => s.failure, 'failure', isA<BackupFailure>())
            .having((s) => s.message, 'message', contains('v999')),
      ],
    );

    blocTest<BackupCubit, BackupState>(
      'FormatException → friendly "not a valid backup" error',
      build: () {
        when(() => service.importReplace(any()))
            .thenThrow(const FormatException('bad'));
        return BackupCubit(service);
      },
      act: (cubit) => cubit.importReplace('garbage'),
      expect: () => [
        const BackupWorking(),
        isA<BackupError>().having(
          (s) => s.message,
          'message',
          'That file is not a valid ReadLog backup.',
        ),
      ],
    );

    blocTest<BackupCubit, BackupState>(
      'generic error → friendly import-failed error',
      build: () {
        when(() => service.importReplace(any())).thenThrow(Exception('io'));
        return BackupCubit(service);
      },
      act: (cubit) => cubit.importReplace('{}'),
      expect: () => [
        const BackupWorking(),
        isA<BackupError>().having(
          (s) => s.message,
          'message',
          'Could not import that file.',
        ),
      ],
    );
  });

  blocTest<BackupCubit, BackupState>(
    'reset() returns to idle',
    build: () {
      when(() => service.shareBackup()).thenAnswer((_) async {});
      return BackupCubit(service);
    },
    act: (cubit) async {
      await cubit.exportAndShare();
      cubit.reset();
    },
    expect: () => [
      const BackupWorking(),
      isA<BackupSuccess>(),
      const BackupIdle(),
    ],
  );
}
