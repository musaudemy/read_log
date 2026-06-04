// BookReminderCubit specs (test-specs §7.4 — TC-HBLOC-REM-001..005) with a
// MOCKED ReminderScheduler + mock BookRepository.
//
// Asserts the permission → persist → schedule/cancel orchestration: a granted
// enable persists + schedules; a denial keeps the toggle off (nothing persisted,
// nothing scheduled, a hint emitted); disable persists + cancels; a time change
// re-schedules without re-prompting.
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/utils/failures.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/features/books/domain/book.dart';
import 'package:read_log/features/books/presentation/cubit/book_reminder_cubit.dart';

import '../../../../helpers/mocks.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  late MockBookRepository repo;
  late MockReminderScheduler scheduler;

  Book bookWith({bool enabled = false, String? time}) => Book(
        id: 7,
        title: 'Dune',
        author: 'Frank Herbert',
        totalPages: 412,
        startPage: 0,
        currentPage: 0,
        createdAt: DateTime(2026, 6, 1),
        reminderEnabled: enabled,
        reminderTime: time,
      );

  BookReminderCubit build(Book book) =>
      BookReminderCubit(repo, scheduler, book: book);

  setUp(() {
    repo = MockBookRepository();
    scheduler = MockReminderScheduler();
    when(
      () => repo.setReminder(
        any(),
        enabled: any(named: 'enabled'),
        time: any(named: 'time'),
      ),
    ).thenAnswer((_) async => const Result.success(null));
    when(() => scheduler.scheduleBookReminder(any(), any(), any()))
        .thenAnswer((_) async {});
    when(() => scheduler.cancelBookReminder(any())).thenAnswer((_) async {});
  });

  group('enable', () {
    blocTest<BookReminderCubit, BookReminderState>(
      'TC-HBLOC-REM-001 granted -> persists enabled+time and schedules once',
      build: () {
        when(scheduler.requestPermission).thenAnswer((_) async => true);
        return build(bookWith());
      },
      act: (cubit) => cubit.enable('20:30'),
      expect: () => [
        isA<BookReminderState>()
            .having((s) => s.enabled, 'enabled', true)
            .having((s) => s.time, 'time', '20:30')
            .having((s) => s.status, 'status', BookReminderStatus.idle),
      ],
      verify: (_) {
        verify(scheduler.requestPermission).called(1);
        verify(() => repo.setReminder(7, enabled: true, time: '20:30'))
            .called(1);
        verify(() => scheduler.scheduleBookReminder(7, 'Dune', '20:30'))
            .called(1);
      },
    );

    blocTest<BookReminderCubit, BookReminderState>(
      'TC-HBLOC-REM-002/003 denied -> stays off, emits hint, NOT scheduled',
      build: () {
        when(scheduler.requestPermission).thenAnswer((_) async => false);
        return build(bookWith());
      },
      act: (cubit) => cubit.enable('20:30'),
      expect: () => [
        isA<BookReminderState>()
            .having((s) => s.enabled, 'enabled', false)
            .having(
              (s) => s.status,
              'status',
              BookReminderStatus.permissionDenied,
            ),
      ],
      verify: (_) {
        verify(scheduler.requestPermission).called(1);
        verifyNever(
          () => repo.setReminder(
            any(),
            enabled: any(named: 'enabled'),
            time: any(named: 'time'),
          ),
        );
        verifyNever(() => scheduler.scheduleBookReminder(any(), any(), any()));
      },
    );

    blocTest<BookReminderCubit, BookReminderState>(
      'persist failure -> emits error status with the failure message',
      build: () {
        when(scheduler.requestPermission).thenAnswer((_) async => true);
        when(
          () => repo.setReminder(
            any(),
            enabled: any(named: 'enabled'),
            time: any(named: 'time'),
          ),
        ).thenAnswer(
          (_) async => const Result.failure(DatabaseFailure('disk full')),
        );
        return build(bookWith());
      },
      act: (cubit) => cubit.enable('20:30'),
      expect: () => [
        isA<BookReminderState>()
            .having((s) => s.status, 'status', BookReminderStatus.error)
            .having((s) => s.errorMessage, 'message', 'disk full'),
      ],
      verify: (_) {
        verifyNever(() => scheduler.scheduleBookReminder(any(), any(), any()));
      },
    );
  });

  group('change time', () {
    blocTest<BookReminderCubit, BookReminderState>(
      'TC-HBLOC-REM-005 already-on retime -> reschedules WITHOUT re-prompting',
      build: () {
        // No requestPermission stub needed — it must NOT be called.
        return build(bookWith(enabled: true, time: '20:30'));
      },
      act: (cubit) => cubit.enable('07:15'),
      expect: () => [
        isA<BookReminderState>()
            .having((s) => s.enabled, 'enabled', true)
            .having((s) => s.time, 'time', '07:15'),
      ],
      verify: (_) {
        verifyNever(scheduler.requestPermission);
        verify(() => repo.setReminder(7, enabled: true, time: '07:15'))
            .called(1);
        verify(() => scheduler.scheduleBookReminder(7, 'Dune', '07:15'))
            .called(1);
      },
    );
  });

  group('disable', () {
    blocTest<BookReminderCubit, BookReminderState>(
      'TC-HBLOC-REM-004 disable -> persists off and cancels once',
      build: () => build(bookWith(enabled: true, time: '20:30')),
      act: (cubit) => cubit.disable(),
      expect: () => [
        isA<BookReminderState>()
            .having((s) => s.enabled, 'enabled', false)
            .having((s) => s.time, 'time', isNull),
      ],
      verify: (_) {
        verify(() => repo.setReminder(7, enabled: false)).called(1);
        verify(() => scheduler.cancelBookReminder(7)).called(1);
        verifyNever(() => scheduler.scheduleBookReminder(any(), any(), any()));
      },
    );
  });
}
