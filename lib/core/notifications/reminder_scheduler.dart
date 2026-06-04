import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../utils/hhmm.dart';
import 'reminder_book.dart';

export 'reminder_book.dart';

/// The single seam over `flutter_local_notifications` for **per-book daily
/// reminders** (SP-H4). Every plugin/timezone call lives behind this interface
/// so cubits and tests depend on the contract, never the plugin — mirroring the
/// `MidnightScheduler` seam used by `TodayTotalCubit` (one place to fake).
///
/// Two production-shaped implementations are provided:
///  * [LocalNotificationsReminderScheduler] — wraps the real plugin + `tz`.
///  * [NoopReminderScheduler] — does nothing; injected in tests / when the
///    feature must degrade silently (a tz/plugin init failure — Eng A-6 /
///    ACH-16).
///
/// Notification ids are a **deterministic function of `bookId`** ([idForBook])
/// so enabling/rescheduling overwrites the same slot (no duplicates) and a
/// cancel can target it without storing the id (R-4 / TC-REM-004/005/011).
abstract interface class ReminderScheduler {
  /// One-time setup: init the plugin (+ Android channel), load the timezone
  /// database and set the device's local zone. Wires the tap handler so a
  /// notification tap routes via [onSelectRoute]. Safe to call once at startup;
  /// failures are the caller's to isolate (must NOT reach the DB-recovery path —
  /// ACH-16).
  Future<void> init({ValueChanged<String>? onSelectRoute});

  /// Requests the runtime notification permission (Android 13+
  /// `POST_NOTIFICATIONS`). Returns `true` if granted. **Never throws** — an
  /// unsupported platform or a denial returns `false` so the feature degrades
  /// (TC-REM-020/021).
  Future<bool> requestPermission();

  /// Schedules (or re-schedules, by [idForBook]) a daily reminder for [bookId]
  /// titled with [bookTitle], firing at the next local occurrence of [timeHhmm]
  /// (`HH:mm`). Inexact (`inexactAllowWhileIdle`, no exact-alarm permission),
  /// repeating daily (`matchDateTimeComponents: time`); the tap payload is the
  /// book's route `/book/:id` (TC-REM-001..004).
  Future<void> scheduleBookReminder(
    int bookId,
    String bookTitle,
    String timeHhmm,
  );

  /// Cancels the reminder for [bookId] (its stable [idForBook]). Idempotent
  /// (TC-REM-005).
  Future<void> cancelBookReminder(int bookId);

  /// Re-establishes reminders from the current set of [books]: schedules each
  /// **enabled** one (skipping disabled / missing-time), by stable id so it
  /// overwrites rather than duplicates. The app-start / post-import source of
  /// truth (TC-REM-010/011 / ACH-08).
  Future<void> rescheduleAll(Iterable<ReminderBook> books);

  /// Tears down anything registered globally (the tap callback) so the
  /// DB-recovery retry's `getIt.reset()` leaves no dangling handler (Eng A-7 /
  /// TC-REM-041). Mirrors a cubit's `dispose`.
  void dispose();

  /// The deterministic notification id for [bookId] — same book ⇒ same id
  /// across calls; different books ⇒ different ids (R-4 / TC-REM-004).
  static int idForBook(int bookId) {
    // Map the bookId into the positive 31-bit range Android notification ids
    // must occupy. `& 0x7fffffff` keeps it non-negative; mixing the bits guards
    // against tiny sequential ids colliding only on the low bits.
    return (bookId * 0x9E3779B1) & 0x7fffffff;
  }

  /// The deep-link payload (and route) for [bookId] — `/book/:id`.
  static String payloadForBook(int bookId) => '/book/$bookId';
}

/// Real [ReminderScheduler] over [FlutterLocalNotificationsPlugin] + `timezone`.
///
/// The plugin and clock are injectable so the whole class is unit-testable
/// against a **mocked** plugin and a fixed clock (no real notifications, no real
/// device timezone). [computeNextFire] is a pure static so the today-vs-tomorrow
/// rule is asserted in isolation (TC-REM-001/002).
class LocalNotificationsReminderScheduler implements ReminderScheduler {
  LocalNotificationsReminderScheduler({
    FlutterLocalNotificationsPlugin? plugin,
    DateTime Function() clock = DateTime.now,
    Future<String> Function()? localTimezone,
  })  : _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
        _clock = clock,
        _localTimezone = localTimezone ?? _deviceTimezone;

  final FlutterLocalNotificationsPlugin _plugin;
  final DateTime Function() _clock;

  /// Resolves the device's IANA timezone identifier (e.g. "America/New_York").
  /// Injectable so [init] is unit-testable without the platform channel; prod
  /// reads it from `flutter_timezone`.
  final Future<String> Function() _localTimezone;

  static Future<String> _deviceTimezone() async =>
      (await FlutterTimezone.getLocalTimezone()).identifier;

  /// Routes a tapped notification's payload (the book route). Set in [init];
  /// cleared in [dispose] so a `getIt.reset()` drops the handler (Eng A-7).
  ValueChanged<String>? _onSelectRoute;

  /// The Android notification channel for reminders. A single low-ceremony
  /// channel ("Reading reminders") — created in [init] so the OS knows it before
  /// the first schedule.
  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    'reading_reminders',
    'Reading reminders',
    description: 'Daily reminders to log your reading progress.',
    importance: Importance.defaultImportance,
  );

  /// The reusable details for every reminder (same channel, same presentation).
  static const NotificationDetails _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'reading_reminders',
      'Reading reminders',
      channelDescription: 'Daily reminders to log your reading progress.',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    ),
  );

  @override
  Future<void> init({ValueChanged<String>? onSelectRoute}) async {
    _onSelectRoute = onSelectRoute;

    // Timezone DB first: `zonedSchedule` needs `tz.local` resolved to the
    // device's zone so the next-fire instant is correct across DST.
    tz.initializeTimeZones();
    final identifier = await _localTimezone();
    tz.setLocalLocation(tz.getLocation(identifier));

    // `@mipmap/ic_launcher` is the app's existing launcher icon (no new asset).
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: _handleResponse,
    );

    // Create the channel up-front (idempotent) so notifications post on Android
    // 8+ without the first one being silently dropped.
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(_channel);
  }

  /// Warm tap handler: forward the payload (a `/book/:id` route) to the router.
  void _handleResponse(NotificationResponse response) {
    final route = response.payload;
    if (route != null && route.isNotEmpty) {
      _onSelectRoute?.call(route);
    }
  }

  @override
  Future<bool> requestPermission() async {
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      // No Android resolver (e.g. iOS/desktop/test) ⇒ treat as not granted; the
      // feature simply stays off rather than crashing.
      if (android == null) return false;
      final granted = await android.requestNotificationsPermission();
      return granted ?? false;
    } catch (_) {
      // A platform exception must not bubble up — degrade to "denied".
      return false;
    }
  }

  @override
  Future<void> scheduleBookReminder(
    int bookId,
    String bookTitle,
    String timeHhmm,
  ) async {
    final fireAt = computeNextFire(_clock(), parseHhmm(timeHhmm), tz.local);
    await _plugin.zonedSchedule(
      id: ReminderScheduler.idForBook(bookId),
      title: bookTitle,
      // Inexact timing ⇒ "around" (R-2); the copy in the UI says so.
      body: 'Time to read “$bookTitle” — log your progress.',
      scheduledDate: fireAt,
      notificationDetails: _details,
      // Inexact: no SCHEDULE_EXACT_ALARM / USE_EXACT_ALARM permission (Dec 2 /
      // Eng A-5.1). Required param in this plugin version.
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      // Repeat daily at the same wall-clock time.
      matchDateTimeComponents: DateTimeComponents.time,
      payload: ReminderScheduler.payloadForBook(bookId),
    );
  }

  @override
  Future<void> cancelBookReminder(int bookId) =>
      _plugin.cancel(id: ReminderScheduler.idForBook(bookId));

  @override
  Future<void> rescheduleAll(Iterable<ReminderBook> books) async {
    for (final book in books) {
      // Enabled-only (skip disabled or a missing/blank time — TC-REM-010/011).
      final time = book.reminderTime;
      if (!book.reminderEnabled || time == null || !isValidHhmm(time)) {
        continue;
      }
      await scheduleBookReminder(book.id, book.title, time);
    }
  }

  @override
  void dispose() {
    _onSelectRoute = null;
  }

  /// The next local [TZDateTime] at which `HH:mm` ([time]) occurs **at or after**
  /// [now], in [location]: today if the slot is still in the future, otherwise
  /// tomorrow (TC-REM-001/002). Built from calendar components so a DST shift
  /// never lands on an invalid wall-clock instant.
  static tz.TZDateTime computeNextFire(
    DateTime now,
    HhmmTime time,
    tz.Location location,
  ) {
    final nowLocal = tz.TZDateTime.from(now, location);
    var candidate = tz.TZDateTime(
      location,
      nowLocal.year,
      nowLocal.month,
      nowLocal.day,
      time.hour,
      time.minute,
    );
    if (!candidate.isAfter(nowLocal)) {
      candidate = candidate.add(const Duration(days: 1));
    }
    return candidate;
  }
}

/// A [ReminderScheduler] that does nothing — every call is a no-op.
///
/// Injected in tests where notifications are irrelevant (so existing suites keep
/// compiling through the DI seam) and used as the silent-degrade fallback when
/// the real scheduler's [init] fails (ACH-16). Mirrors `noopMidnightScheduler`.
class NoopReminderScheduler implements ReminderScheduler {
  const NoopReminderScheduler();

  @override
  Future<void> init({ValueChanged<String>? onSelectRoute}) async {}

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<void> scheduleBookReminder(
    int bookId,
    String bookTitle,
    String timeHhmm,
  ) async {}

  @override
  Future<void> cancelBookReminder(int bookId) async {}

  @override
  Future<void> rescheduleAll(Iterable<ReminderBook> books) async {}

  @override
  void dispose() {}
}
