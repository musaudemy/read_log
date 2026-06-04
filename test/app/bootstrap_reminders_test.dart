// Bootstrap reminder specs (test-specs §8 — TC-REM-031 cold-start deep link,
// TC-REM-040 init isolation) for the public seams in `main.dart`.
//
// `resolveInitialLocation` is asserted with synthetic launch details + an
// injected book-exists predicate (no plugin). `armReminders` is asserted to
// SWALLOW a throwing init (so a scheduler/timezone failure never propagates to
// the DatabaseOpenException recovery path — ACH-16).
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/app/router.dart';
import 'package:read_log/core/notifications/reminder_scheduler.dart';
import 'package:read_log/main.dart' as app;

import '../helpers/mocks.dart';

NotificationAppLaunchDetails launchedWith(String? payload) =>
    NotificationAppLaunchDetails(
      true,
      notificationResponse: payload == null
          ? null
          : NotificationResponse(
              notificationResponseType:
                  NotificationResponseType.selectedNotification,
              payload: payload,
            ),
    );

void main() {
  group('resolveInitialLocation (TC-REM-031)', () {
    test('no launch details -> home', () async {
      final route = await app.resolveInitialLocation(
        null,
        bookExists: (_) async => true,
      );
      expect(route, Routes.home);
    });

    test('not launched by a notification -> home', () async {
      final route = await app.resolveInitialLocation(
        const NotificationAppLaunchDetails(false),
        bookExists: (_) async => true,
      );
      expect(route, Routes.home);
    });

    test('launched with a /book/:id payload for an existing book -> that route',
        () async {
      final route = await app.resolveInitialLocation(
        launchedWith('/book/7'),
        bookExists: (id) async => id == 7,
      );
      expect(route, '/book/7');
    });

    test('TC-REM-031 launched for a DELETED book -> not-found (no crash)',
        () async {
      final route = await app.resolveInitialLocation(
        launchedWith('/book/7'),
        bookExists: (_) async => false,
      );
      expect(route, Routes.notFound);
    });

    test('launched with an empty/null payload -> home', () async {
      expect(
        await app.resolveInitialLocation(
          launchedWith(null),
          bookExists: (_) async => true,
        ),
        Routes.home,
      );
      expect(
        await app.resolveInitialLocation(
          launchedWith(''),
          bookExists: (_) async => true,
        ),
        Routes.home,
      );
    });
  });

  group('armReminders init isolation (TC-REM-040)', () {
    late MockReminderScheduler scheduler;

    setUp(() {
      scheduler = MockReminderScheduler();
      registerFallbackValue(<ReminderBook>[]);
    });

    test('a throwing init is SWALLOWED (completes normally, never rethrows)',
        () async {
      when(() => scheduler.init(onSelectRoute: any(named: 'onSelectRoute')))
          .thenThrow(Exception('tz/plugin failure'));

      // Must NOT throw — the DB-recovery path is reached only by a thrown
      // DatabaseOpenException from configureDependencies, never from here.
      await expectLater(
        app.armReminders(
          scheduler,
          onSelectRoute: (_) {},
          loadBooks: () async => const <ReminderBook>[],
        ),
        completes,
      );

      // rescheduleAll is never reached when init throws.
      verifyNever(() => scheduler.rescheduleAll(any()));
    });

    test('a throwing loadBooks is also swallowed', () async {
      when(() => scheduler.init(onSelectRoute: any(named: 'onSelectRoute')))
          .thenAnswer((_) async {});

      await expectLater(
        app.armReminders(
          scheduler,
          onSelectRoute: (_) {},
          loadBooks: () async => throw Exception('db read failure'),
        ),
        completes,
      );
    });

    test('happy path inits then reschedules the loaded books', () async {
      when(() => scheduler.init(onSelectRoute: any(named: 'onSelectRoute')))
          .thenAnswer((_) async {});
      when(() => scheduler.rescheduleAll(any())).thenAnswer((_) async {});

      const books = [
        ReminderBook(
          id: 1,
          title: 'A',
          reminderEnabled: true,
          reminderTime: '08:00',
        ),
      ];
      await app.armReminders(
        scheduler,
        onSelectRoute: (_) {},
        loadBooks: () async => books,
      );

      verify(() => scheduler.init(onSelectRoute: any(named: 'onSelectRoute')))
          .called(1);
      verify(() => scheduler.rescheduleAll(books)).called(1);
    });
  });
}
