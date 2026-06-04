// ReminderField widget specs (test-specs §9.4 — TC-HWID-REM-001/002).
//
// The field self-provides its BookReminderCubit from get_it, so the test
// registers a mock repo + mock scheduler + the cubit factory. Asserts: toggling
// on (granted) calls the enable path with the chosen time; the copy reads
// "around HH:mm" (R-2); a denial keeps the switch off + shows the hint (no
// crash).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/di/locator.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/features/books/domain/book.dart';
import 'package:read_log/features/books/presentation/cubit/book_reminder_cubit.dart';
import 'package:read_log/features/books/presentation/widgets/reminder_field.dart';

import '../../../../helpers/mocks.dart';
import '../../../../helpers/pump_app.dart';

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

    getIt.registerFactoryParam<BookReminderCubit, Book, void>(
      (book, _) => BookReminderCubit(repo, scheduler, book: book),
    );
  });

  tearDown(() async => getIt.reset());

  testWidgets(
      'TC-HWID-REM-001 renders the switch; enabled copy reads '
      '"Around HH:mm" (R-2)', (tester) async {
    await tester
        .pumpApp(ReminderField(book: bookWith(enabled: true, time: '20:30')));

    expect(find.byKey(const Key('book_reminder_switch')), findsOneWidget);
    final sw = tester.widget<SwitchListTile>(
      find.byKey(const Key('book_reminder_switch')),
    );
    expect(sw.value, isTrue);
    // "Around 20:30" appears (subtitle + the time button) — inexact copy.
    expect(find.textContaining('Around 20:30'), findsWidgets);
  });

  testWidgets(
      'TC-HWID-REM-001 toggling on (granted) calls enable with the '
      'default time and schedules', (tester) async {
    when(scheduler.requestPermission).thenAnswer((_) async => true);
    await tester.pumpApp(ReminderField(book: bookWith()));

    // Off initially.
    expect(
      tester
          .widget<SwitchListTile>(find.byKey(const Key('book_reminder_switch')))
          .value,
      isFalse,
    );

    await tester.tap(find.byKey(const Key('book_reminder_switch')));
    await tester.pumpAndSettle();

    verify(scheduler.requestPermission).called(1);
    verify(() => repo.setReminder(7, enabled: true, time: '20:00')).called(1);
    verify(() => scheduler.scheduleBookReminder(7, 'Dune', '20:00')).called(1);
    // Now on, with the inexact copy.
    expect(
      tester
          .widget<SwitchListTile>(find.byKey(const Key('book_reminder_switch')))
          .value,
      isTrue,
    );
    expect(find.textContaining('Around 20:00'), findsWidgets);
  });

  testWidgets(
      'TC-HWID-REM-002 denied -> switch stays off + hint shown, no crash',
      (tester) async {
    when(scheduler.requestPermission).thenAnswer((_) async => false);
    await tester.pumpApp(ReminderField(book: bookWith()));

    await tester.tap(find.byKey(const Key('book_reminder_switch')));
    await tester.pumpAndSettle();

    // Stays off; never scheduled.
    expect(
      tester
          .widget<SwitchListTile>(find.byKey(const Key('book_reminder_switch')))
          .value,
      isFalse,
    );
    verifyNever(() => scheduler.scheduleBookReminder(any(), any(), any()));
    // The graceful-degrade hint is rendered.
    expect(find.byKey(const Key('book_reminder_denied_hint')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('toggling off (was on) cancels and clears the time',
      (tester) async {
    await tester.pumpApp(
      ReminderField(book: bookWith(enabled: true, time: '20:30')),
    );

    await tester.tap(find.byKey(const Key('book_reminder_switch')));
    await tester.pumpAndSettle();

    verify(() => repo.setReminder(7, enabled: false)).called(1);
    verify(() => scheduler.cancelBookReminder(7)).called(1);
    expect(
      tester
          .widget<SwitchListTile>(find.byKey(const Key('book_reminder_switch')))
          .value,
      isFalse,
    );
  });
}
