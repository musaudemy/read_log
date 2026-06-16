import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:go_router/go_router.dart';

import 'app/app.dart';
import 'app/db_recovery_screen.dart';
import 'app/router.dart';
import 'core/database/database_open_exception.dart';
import 'core/di/locator.dart';
import 'core/notifications/reminder_scheduler.dart';
import 'core/text/reading_hyphenator.dart';
import 'core/theme/theme.dart';
import 'features/backup/data/backup_service.dart';
import 'features/books/domain/book_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _bootstrap();
}

/// Initializes DI (which opens the Drift database), wires the notification
/// deep-link, runs the app, then arms reminders — degrading to a recovery
/// screen only if the **database** can't be opened.
///
/// Opening the DB up-front means a corrupt/unopenable store throws
/// [DatabaseOpenException] here (AC-18 / F4); instead of crashing we render
/// [DbRecoveryScreen]. Its **Retry** re-runs this bootstrap (clearing any
/// partial registrations first).
///
/// Two notification concerns are deliberately kept **out** of that DB try/catch
/// (Eng A-6 / ACH-16):
///  * **Cold start** — before building the router we read the plugin's launch
///    details; if the app was opened by tapping a reminder, the initial route is
///    that book (`/book/:id`), guarded so a since-deleted book resolves to the
///    not-found screen instead of crashing (TC-REM-031 / F-5).
///  * **Scheduler init + reschedule** — run post-`runApp`, fire-and-forget, in
///    their **own** try/catch ([_initRemindersInBackground]); a timezone/plugin
///    failure degrades silently (reminders off) and must NEVER route the user to
///    the "database may be corrupt" screen (TC-REM-040).
Future<void> _bootstrap() async {
  try {
    await configureDependencies();
  } on DatabaseOpenException catch (error) {
    runApp(_RecoveryApp(message: error.message));
    return;
  }

  // Backup v3 crash-window reconcile (sp-r8 / C1): if a prior backup import
  // crashed *between* the DB commit and the `books/` dir swap, finish that swap
  // now so the (already-restored) DB and the files end up consistent. Isolated
  // in its own try/catch — a reconcile hiccup is best-effort and must NEVER
  // reach the DB-recovery path (mirrors the reminder isolation, Eng A-6).
  try {
    await getIt<BackupService>().reconcile();
  } catch (_) {
    // Best-effort: a failed reconcile leaves the next startup to retry it.
  }

  final scheduler = getIt<ReminderScheduler>();

  // Cold-start deep link: resolve the initial route from a launch-by-tap before
  // the router is built. Guarded against a deleted book (no crash).
  final launchDetails = await _readLaunchDetails();
  final initialLocation = await resolveInitialLocation(
    launchDetails,
    bookExists: (id) async =>
        (await getIt<BookRepository>().getBook(id)) != null,
  );

  final navigatorKey = GlobalKey<NavigatorState>();
  final router = buildRouter(
    initialLocation: initialLocation,
    navigatorKey: navigatorKey,
  );

  runApp(ReadLogApp(router: router));

  // After the first frame: init the scheduler (wiring the warm tap handler to
  // the router) and reschedule from the DB. Isolated from the DB path above.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    _initRemindersInBackground(scheduler, router);
    // Load the reader hyphenation patterns in the background, in their OWN
    // try/catch — a pattern-asset hiccup must NEVER reach the DB-recovery path
    // (same isolation contract as reminders). Until this completes the reader
    // simply renders plain ragged-right text (the hyphenator stays not-ready).
    _loadHyphenatorInBackground();
  });
}

/// Loads the reader hyphenation patterns post-`runApp`, fire-and-forget, in its
/// own try/catch so a failure degrades silently (the reader renders plain
/// ragged-right) and never routes to the [DatabaseOpenException] recovery path.
Future<void> _loadHyphenatorInBackground() async {
  try {
    final hyphenator = getIt<ReadingHyphenator>();
    if (hyphenator is HyphenatorxReadingHyphenator) {
      await hyphenator.load();
    }
  } catch (_) {
    // Best-effort: hyphenation simply stays off; the reader is fully usable.
  }
}

/// Reads the plugin's launch details, swallowing any failure (a plugin hiccup
/// must not block startup — we simply start on the normal route).
Future<NotificationAppLaunchDetails?> _readLaunchDetails() async {
  try {
    return await FlutterLocalNotificationsPlugin()
        .getNotificationAppLaunchDetails();
  } catch (_) {
    return null;
  }
}

/// Initializes the [scheduler] and reschedules all enabled reminders, wiring the
/// warm tap handler to navigate via [router]. Delegates to [armReminders] (the
/// isolated try/catch) reading the books from the repository.
Future<void> _initRemindersInBackground(
  ReminderScheduler scheduler,
  GoRouter router,
) =>
    armReminders(
      scheduler,
      onSelectRoute: router.go,
      loadBooks: () => getIt<BookRepository>().getAllReminderBooks(),
    );

/// Initializes [scheduler] and reschedules all enabled reminders **in its own
/// try/catch** so a timezone/plugin failure degrades silently (reminders off)
/// and NEVER propagates to the [DatabaseOpenException] recovery path (Eng A-6 /
/// ACH-16 / TC-REM-040).
///
/// Public + injectable ([loadBooks], [onSelectRoute]) so the isolation contract
/// is unit-testable: a throwing `init`/`loadBooks` must complete normally here
/// (the exception is swallowed), never rethrow.
@visibleForTesting
Future<void> armReminders(
  ReminderScheduler scheduler, {
  required ValueChanged<String> onSelectRoute,
  required Future<List<ReminderBook>> Function() loadBooks,
}) async {
  try {
    await scheduler.init(onSelectRoute: onSelectRoute);
    final books = await loadBooks();
    await scheduler.rescheduleAll(books);
  } catch (_) {
    // Reminders are a best-effort surface — never surface init failure to the
    // user, and never touch the DB-recovery path.
  }
}

/// Computes the app's initial route from notification [launchDetails].
///
/// Pure + injectable ([bookExists]) so the cold-start rule is unit-testable
/// without the plugin (TC-REM-031):
///  * not launched by a notification (or no payload) ⇒ [Routes.home];
///  * launched with a `/book/:id` payload whose book still exists ⇒ that route;
///  * launched for a **since-deleted** book ⇒ [Routes.notFound] (guarded, no
///    crash — F-5).
Future<String> resolveInitialLocation(
  NotificationAppLaunchDetails? launchDetails, {
  required Future<bool> Function(int bookId) bookExists,
}) async {
  if (launchDetails == null || !launchDetails.didNotificationLaunchApp) {
    return Routes.home;
  }
  final payload = launchDetails.notificationResponse?.payload;
  if (payload == null || payload.isEmpty) return Routes.home;

  final bookId = _bookIdFromRoute(payload);
  // A non-book payload (shouldn't happen for reminders) just opens it as-is.
  if (bookId == null) return payload;

  return (await bookExists(bookId)) ? payload : Routes.notFound;
}

/// Extracts the book id from a `/book/:id` route, or `null` if the path is not a
/// plain book-detail route (e.g. `/book/7/edit`, or non-book paths).
int? _bookIdFromRoute(String route) {
  final match = RegExp(r'^/book/(\d+)$').firstMatch(route);
  if (match == null) return null;
  return int.tryParse(match.group(1)!);
}

/// Standalone themed app that hosts [DbRecoveryScreen] when the database can't
/// be opened. Kept separate from [ReadLogApp] because it must run with the data
/// layer unavailable (no router, no DI-backed screens).
class _RecoveryApp extends StatelessWidget {
  const _RecoveryApp({required this.message});

  final String message;

  Future<void> _retry() async {
    // Drop anything a partial bootstrap may have registered so the retry starts
    // from a clean locator, then re-run the full bootstrap.
    await getIt.reset();
    await _bootstrap();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ReadLog',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      // reader-polish-2 Task C / AC-P5: the recovery screen is a non-reader
      // surface too — give it the same brightness-correct system nav bar so its
      // nav-bar buttons aren't white in dark mode (consistent app-wide).
      builder: (context, child) =>
          SystemUiTheme(child: child ?? const SizedBox.shrink()),
      home: DbRecoveryScreen(message: message, onRetry: _retry),
    );
  }
}
