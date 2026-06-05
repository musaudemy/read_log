// BackupCubit specs (backup v3) — the friendly idle→working→success/error
// mapping over the zip-based service API.
//
// Mocks BackupService (no real file/DB I/O) and asserts that every raw error
// (BackupVersionException, BackupFailure, FormatException, generic) is mapped to
// a typed BackupFailure with a user-facing message (AC-R18).
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/utils/failures.dart';
import 'package:read_log/features/backup/data/backup_service.dart';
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

  group('importFromBytes', () {
    blocTest<BackupCubit, BackupState>(
      'success → [working, success]',
      build: () {
        when(() => service.importFromBytes(any())).thenAnswer((_) async {});
        return BackupCubit(service);
      },
      act: (cubit) => cubit.importFromBytes(const [1, 2, 3]),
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
        when(() => service.importFromBytes(any()))
            .thenThrow(const BackupVersionException(99, 3));
        return BackupCubit(service);
      },
      act: (cubit) => cubit.importFromBytes(const [0]),
      expect: () => [
        const BackupWorking(),
        isA<BackupError>()
            .having((s) => s.failure, 'failure', isA<BackupFailure>())
            .having((s) => s.message, 'message', contains('v99')),
      ],
    );

    blocTest<BackupCubit, BackupState>(
      'BackupFailure (corrupt/unsafe zip) → its friendly message passes through',
      build: () {
        when(() => service.importFromBytes(any())).thenThrow(
          const BackupFailure('That file is not a valid ReadLog backup.'),
        );
        return BackupCubit(service);
      },
      act: (cubit) => cubit.importFromBytes(const [0]),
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
      'FormatException → friendly "not a valid backup" error',
      build: () {
        when(() => service.importFromBytes(any()))
            .thenThrow(const FormatException('bad'));
        return BackupCubit(service);
      },
      act: (cubit) => cubit.importFromBytes(const [0]),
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
        when(() => service.importFromBytes(any())).thenThrow(Exception('io'));
        return BackupCubit(service);
      },
      act: (cubit) => cubit.importFromBytes(const [0]),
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
