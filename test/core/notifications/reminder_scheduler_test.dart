// ReminderScheduler specs (test-specs §8 — TC-REM-001..005, 010, 011, 020,
// 021, 030) against a MOCKED FlutterLocalNotificationsPlugin.
//
// No real notifications / no device timezone: the plugin (+ its Android
// resolver) is mocked and the clock is injected, so the next-HH:mm computation,
// the inexact mode, the stable id, the payload, cancel and rescheduleAll are all
// asserted deterministically. `tz` is initialized once with a fixed location so
// `computeNextFire` and `tz.local`-based scheduling are reproducible.
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/notifications/reminder_scheduler.dart';
import 'package:read_log/core/utils/hhmm.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

class MockPlugin extends Mock implements FlutterLocalNotificationsPlugin {}

class MockAndroidPlugin extends Mock
    implements AndroidFlutterLocalNotificationsPlugin {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // A stable IANA zone present in the embedded tz DB. Using a TZDateTime built
  // in THIS location as the clock makes the wall-clock components (and so the
  // today-vs-tomorrow rule) independent of the host machine's timezone.
  late tz.Location nyc;

  setUpAll(() {
    tzdata.initializeTimeZones();
    nyc = tz.getLocation('America/New_York');
    tz.setLocalLocation(nyc);
    registerFallbackValue(
      const NotificationDetails(
        android: AndroidNotificationDetails('x', 'x'),
      ),
    );
    registerFallbackValue(AndroidScheduleMode.inexactAllowWhileIdle);
    registerFallbackValue(DateTimeComponents.time);
    registerFallbackValue(tz.TZDateTime(tz.UTC, 2026));
    registerFallbackValue(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    registerFallbackValue(const AndroidNotificationChannel('x', 'x'));
  });

  late MockPlugin plugin;
  late LocalNotificationsReminderScheduler scheduler;

  // 2026-06-15 09:00 in New York (test-specs §8 baseline).
  tz.TZDateTime clockAt(int hour, int minute) =>
      tz.TZDateTime(nyc, 2026, 6, 15, hour, minute);

  LocalNotificationsReminderScheduler buildScheduler(tz.TZDateTime now) =>
      LocalNotificationsReminderScheduler(plugin: plugin, clock: () => now);

  setUp(() {
    plugin = MockPlugin();
    when(
      () => plugin.zonedSchedule(
        id: any(named: 'id'),
        title: any(named: 'title'),
        body: any(named: 'body'),
        scheduledDate: any(named: 'scheduledDate'),
        notificationDetails: any(named: 'notificationDetails'),
        androidScheduleMode: any(named: 'androidScheduleMode'),
        matchDateTimeComponents: any(named: 'matchDateTimeComponents'),
        payload: any(named: 'payload'),
      ),
    ).thenAnswer((_) async {});
    when(() => plugin.cancel(id: any(named: 'id'))).thenAnswer((_) async {});
    scheduler = buildScheduler(clockAt(9, 0));
  });

  group('computeNextFire (today vs tomorrow)', () {
    test('TC-REM-001 schedules TODAY when the slot is still in the future', () {
      final fire = LocalNotificationsReminderScheduler.computeNextFire(
        clockAt(9, 0),
        const HhmmTime(20, 30),
        nyc,
      );
      expect(fire.year, 2026);
      expect(fire.month, 6);
      expect(fire.day, 15); // today — 20:30 is after 09:00
      expect(fire.hour, 20);
      expect(fire.minute, 30);
    });

    test('TC-REM-002 schedules TOMORROW when the slot already passed', () {
      final fire = LocalNotificationsReminderScheduler.computeNextFire(
        clockAt(21, 0), // 21:00 — past 20:30
        const HhmmTime(20, 30),
        nyc,
      );
      expect(fire.day, 16); // tomorrow
      expect(fire.hour, 20);
      expect(fire.minute, 30);
    });

    test('a slot exactly equal to now rolls to tomorrow (strictly after)', () {
      final fire = LocalNotificationsReminderScheduler.computeNextFire(
        clockAt(20, 30),
        const HhmmTime(20, 30),
        nyc,
      );
      expect(fire.day, 16);
    });
  });

  group('scheduleBookReminder', () {
    // Captures ALL asserted named args in ONE verify (mocktail consumes the
    // recorded interaction on the first verify, so a single test must not verify
    // the same call twice). Returns [id, scheduledDate, androidScheduleMode,
    // matchDateTimeComponents, payload] in declaration order.
    List<Object?> captureSchedule() => verify(
          () => plugin.zonedSchedule(
            id: captureAny(named: 'id'),
            title: any(named: 'title'),
            body: any(named: 'body'),
            scheduledDate: captureAny(named: 'scheduledDate'),
            notificationDetails: any(named: 'notificationDetails'),
            androidScheduleMode: captureAny(named: 'androidScheduleMode'),
            matchDateTimeComponents:
                captureAny(named: 'matchDateTimeComponents'),
            payload: captureAny(named: 'payload'),
          ),
        ).captured;

    test(
      'TC-REM-001/003/004 schedules once at today 20:30, inexact, daily, '
      'with the stable id and /book/:id payload',
      () async {
        await scheduler.scheduleBookReminder(7, 'Dune', '20:30');

        final args = captureSchedule();
        final id = args[0] as int;
        final fire = args[1] as tz.TZDateTime;
        final mode = args[2] as AndroidScheduleMode;
        final match = args[3] as DateTimeComponents;
        final payload = args[4] as String;

        // TC-REM-001: today 20:30 (after the 09:00 clock).
        expect(fire.day, 15);
        expect(fire.hour, 20);
        expect(fire.minute, 30);
        // TC-REM-003: inexact mode + daily repeat component.
        expect(mode, AndroidScheduleMode.inexactAllowWhileIdle);
        expect(match, DateTimeComponents.time);
        // TC-REM-004: stable id + payload.
        expect(id, ReminderScheduler.idForBook(7));
        expect(payload, '/book/7');
      },
    );

    test('TC-REM-002 schedules tomorrow when today already passed', () async {
      scheduler = buildScheduler(clockAt(21, 0));
      await scheduler.scheduleBookReminder(7, 'Dune', '20:30');

      final fire = captureSchedule()[1] as tz.TZDateTime;
      expect(fire.day, 16);
      expect(fire.hour, 20);
      expect(fire.minute, 30);
    });

    test('TC-REM-004 stable id is a deterministic function of bookId', () {
      // Same bookId ⇒ same id; different bookId ⇒ different id.
      expect(ReminderScheduler.idForBook(7), ReminderScheduler.idForBook(7));
      expect(
        ReminderScheduler.idForBook(7),
        isNot(ReminderScheduler.idForBook(8)),
      );
      // Always a positive 31-bit int (Android requirement).
      expect(ReminderScheduler.idForBook(7), greaterThanOrEqualTo(0));
      expect(ReminderScheduler.idForBook(999999), lessThan(0x80000000));
    });
  });

  group('cancelBookReminder', () {
    test('TC-REM-005 cancels the book stable id once', () async {
      await scheduler.cancelBookReminder(7);
      verify(() => plugin.cancel(id: ReminderScheduler.idForBook(7))).called(1);
    });
  });

  group('rescheduleAll', () {
    test('TC-REM-010 schedules enabled-only', () async {
      await scheduler.rescheduleAll(const [
        ReminderBook(
          id: 1,
          title: 'A',
          reminderEnabled: true,
          reminderTime: '08:00',
        ),
        ReminderBook(
          id: 2,
          title: 'B',
          reminderEnabled: false,
          reminderTime: null,
        ),
        ReminderBook(
          id: 3,
          title: 'C',
          reminderEnabled: true,
          reminderTime: '21:30',
        ),
      ]);

      // #1 and #3 scheduled (by their stable ids); #2 never.
      verify(
        () => plugin.zonedSchedule(
          id: ReminderScheduler.idForBook(1),
          title: any(named: 'title'),
          body: any(named: 'body'),
          scheduledDate: any(named: 'scheduledDate'),
          notificationDetails: any(named: 'notificationDetails'),
          androidScheduleMode: any(named: 'androidScheduleMode'),
          matchDateTimeComponents: any(named: 'matchDateTimeComponents'),
          payload: any(named: 'payload'),
        ),
      ).called(1);
      verify(
        () => plugin.zonedSchedule(
          id: ReminderScheduler.idForBook(3),
          title: any(named: 'title'),
          body: any(named: 'body'),
          scheduledDate: any(named: 'scheduledDate'),
          notificationDetails: any(named: 'notificationDetails'),
          androidScheduleMode: any(named: 'androidScheduleMode'),
          matchDateTimeComponents: any(named: 'matchDateTimeComponents'),
          payload: any(named: 'payload'),
        ),
      ).called(1);
      verifyNever(
        () => plugin.zonedSchedule(
          id: ReminderScheduler.idForBook(2),
          title: any(named: 'title'),
          body: any(named: 'body'),
          scheduledDate: any(named: 'scheduledDate'),
          notificationDetails: any(named: 'notificationDetails'),
          androidScheduleMode: any(named: 'androidScheduleMode'),
          matchDateTimeComponents: any(named: 'matchDateTimeComponents'),
          payload: any(named: 'payload'),
        ),
      );
    });

    test('TC-REM-010 skips an enabled book with an invalid/blank time',
        () async {
      await scheduler.rescheduleAll(const [
        ReminderBook(
          id: 5,
          title: 'Bad',
          reminderEnabled: true,
          reminderTime: '8am', // not canonical → skipped, no throw
        ),
      ]);
      verifyNever(
        () => plugin.zonedSchedule(
          id: any(named: 'id'),
          title: any(named: 'title'),
          body: any(named: 'body'),
          scheduledDate: any(named: 'scheduledDate'),
          notificationDetails: any(named: 'notificationDetails'),
          androidScheduleMode: any(named: 'androidScheduleMode'),
          matchDateTimeComponents: any(named: 'matchDateTimeComponents'),
          payload: any(named: 'payload'),
        ),
      );
    });

    test('TC-REM-011 re-running overwrites by stable id (no duplicate ids)',
        () async {
      const books = [
        ReminderBook(
          id: 1,
          title: 'A',
          reminderEnabled: true,
          reminderTime: '08:00',
        ),
      ];
      await scheduler.rescheduleAll(books);
      await scheduler.rescheduleAll(books);

      // Each call schedules id-for-1 once; the SAME id is reused (overwrite),
      // so two calls ⇒ two invocations on the same stable id.
      verify(
        () => plugin.zonedSchedule(
          id: ReminderScheduler.idForBook(1),
          title: any(named: 'title'),
          body: any(named: 'body'),
          scheduledDate: any(named: 'scheduledDate'),
          notificationDetails: any(named: 'notificationDetails'),
          androidScheduleMode: any(named: 'androidScheduleMode'),
          matchDateTimeComponents: any(named: 'matchDateTimeComponents'),
          payload: any(named: 'payload'),
        ),
      ).called(2);
    });
  });

  group('requestPermission', () {
    test('TC-REM-020 returns granted when the Android resolver grants',
        () async {
      final android = MockAndroidPlugin();
      when(
        () => plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>(),
      ).thenReturn(android);
      when(android.requestNotificationsPermission)
          .thenAnswer((_) async => true);

      expect(await scheduler.requestPermission(), isTrue);
    });

    test('TC-REM-021 returns denied (no throw) when refused', () async {
      final android = MockAndroidPlugin();
      when(
        () => plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>(),
      ).thenReturn(android);
      when(android.requestNotificationsPermission)
          .thenAnswer((_) async => false);

      expect(await scheduler.requestPermission(), isFalse);
    });

    test('TC-REM-021 returns denied (no throw) when the resolver throws',
        () async {
      final android = MockAndroidPlugin();
      when(
        () => plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>(),
      ).thenReturn(android);
      when(android.requestNotificationsPermission).thenThrow(Exception('boom'));

      expect(await scheduler.requestPermission(), isFalse);
    });

    test('returns denied when there is no Android resolver (e.g. desktop)',
        () async {
      when(
        () => plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>(),
      ).thenReturn(null);

      expect(await scheduler.requestPermission(), isFalse);
    });
  });

  group('warm tap handler (TC-REM-030)', () {
    test('forwards a /book/:id payload to onSelectRoute', () async {
      // init() touches tz + the plugin; stub initialize + channel so it runs.
      when(
        () => plugin.initialize(
          settings: any(named: 'settings'),
          onDidReceiveNotificationResponse:
              any(named: 'onDidReceiveNotificationResponse'),
        ),
      ).thenAnswer((_) async => true);
      final android = MockAndroidPlugin();
      when(
        () => plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>(),
      ).thenReturn(android);
      when(() => android.createNotificationChannel(any()))
          .thenAnswer((_) async {});

      // Inject the timezone resolver so init() never touches the platform
      // channel (unit-testable init).
      final initScheduler = LocalNotificationsReminderScheduler(
        plugin: plugin,
        clock: () => clockAt(9, 0),
        localTimezone: () async => 'America/New_York',
      );

      String? routed;
      await initScheduler.init(onSelectRoute: (r) => routed = r);

      // Capture the response callback the scheduler registered, then fire it.
      final onResponse = verify(
        () => plugin.initialize(
          settings: any(named: 'settings'),
          onDidReceiveNotificationResponse:
              captureAny(named: 'onDidReceiveNotificationResponse'),
        ),
      ).captured.single as DidReceiveNotificationResponseCallback;

      onResponse(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          payload: '/book/7',
        ),
      );
      expect(routed, '/book/7');
    });
  });
}
