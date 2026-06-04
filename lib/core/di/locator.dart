import 'package:get_it/get_it.dart';

import '../database/app_database.dart';
import '../database/daos/book_dao.dart';
import '../database/daos/habit_dao.dart';
import '../database/daos/reading_entry_dao.dart';
import '../notifications/reminder_scheduler.dart';
import '../../features/backup/data/backup_service.dart';
import '../../features/backup/presentation/cubit/backup_cubit.dart';
import '../../features/books/data/book_repository_impl.dart';
import '../../features/books/domain/book.dart';
import '../../features/books/domain/book_repository.dart';
import '../../features/books/presentation/cubit/book_form_cubit.dart';
import '../../features/books/presentation/cubit/book_reminder_cubit.dart';
import '../../features/books/presentation/cubit/books_cubit.dart';
import '../../features/books/presentation/cubit/progress_update_cubit.dart';
import '../../features/habits/data/habit_repository_impl.dart';
import '../../features/habits/domain/habit.dart';
import '../../features/habits/domain/habit_repository.dart';
import '../../features/habits/presentation/cubit/habit_detail_cubit.dart';
import '../../features/habits/presentation/cubit/habit_form_cubit.dart';
import '../../features/habits/presentation/cubit/habits_cubit.dart';
import '../../features/statistics/data/statistics_repository_impl.dart';
import '../../features/statistics/domain/statistics_repository.dart';
import '../../features/statistics/presentation/cubit/statistics_cubit.dart';
import '../../features/statistics/presentation/cubit/today_total_cubit.dart';

/// Global service locator for ReadLog.
final GetIt getIt = GetIt.instance;

/// Configures all application dependencies (database, DAOs, repositories).
///
/// The [AppDatabase] is opened up-front via [AppDatabase.open] so a corrupt /
/// unopenable DB throws [DatabaseOpenException] here, which the bootstrap
/// (`main.dart`) catches to show a recovery screen (AC-18 / F4). DAOs and
/// repositories are then registered as lazy singletons over that one DB
/// instance (TC-NF-002 / SP-03 AC5).
///
/// [database] may be injected by tests (e.g. an in-memory `AppDatabase`) to
/// skip the on-device open; production passes `null` and opens for real.
///
/// [clock] is the single app-wide "now" seam, threaded to **every** collaborator
/// that needs today's civil date — the [ProgressUpdateCubit] write path, the
/// [StatisticsCubit] anchor, the app-wide [TodayTotalCubit], and the
/// [BackupService] timestamp/finish-fallback. Production passes `null` ⇒
/// `DateTime.now` everywhere; a test entrypoint (e.g. the integration golden
/// flow) passes one fixed clock so the write date and the headline/stats date
/// always agree (parent contract: "injected clock everywhere; no hidden
/// DateTime.now()"). [todayTotalScheduler] is the app-wide [TodayTotalCubit]'s
/// next-midnight timer seam: production arms a real [Timer]; tests inject an
/// inert scheduler so no real `Timer` is armed (no leaked timer).
Future<void> configureDependencies({
  AppDatabase? database,
  DateTime Function()? clock,
  MidnightScheduler? todayTotalScheduler,
  ReminderScheduler? reminderScheduler,
}) async {
  final db = database ?? await AppDatabase.open();
  registerDatabaseDependencies(
    db,
    clock: clock,
    todayTotalScheduler: todayTotalScheduler,
    reminderScheduler: reminderScheduler,
  );
}

/// Registers the [db] and everything that composes it as singletons.
///
/// Split out from [configureDependencies] so tests can register against an
/// already-built in-memory database synchronously. See [configureDependencies]
/// for [clock] / [todayTotalScheduler].
///
/// [reminderScheduler] is the per-book notification seam (SP-H4): production
/// defaults to the real [LocalNotificationsReminderScheduler] (its `init` is run
/// post-`runApp` in its OWN try/catch — never the DB path, ACH-16); tests inject
/// a [NoopReminderScheduler] so no plugin/timezone channel is touched (mirrors
/// the [todayTotalScheduler] seam so existing suites keep compiling). Registered
/// with a `dispose` so the DB-recovery retry's `getIt.reset()` tears down its
/// tap-callback (Eng A-7).
void registerDatabaseDependencies(
  AppDatabase db, {
  DateTime Function()? clock,
  MidnightScheduler? todayTotalScheduler,
  ReminderScheduler? reminderScheduler,
}) {
  // One app-wide clock for every "today"-dependent collaborator (parent
  // contract: no hidden DateTime.now()). Production ⇒ the real wall clock.
  final nowFn = clock ?? DateTime.now;
  getIt
    ..registerSingleton<AppDatabase>(db)
    ..registerSingleton<ReminderScheduler>(
      reminderScheduler ?? LocalNotificationsReminderScheduler(clock: nowFn),
      dispose: (scheduler) => scheduler.dispose(),
    )
    ..registerLazySingleton<BookDao>(() => getIt<AppDatabase>().bookDao)
    ..registerLazySingleton<ReadingEntryDao>(
      () => getIt<AppDatabase>().readingEntryDao,
    )
    ..registerLazySingleton<HabitDao>(() => getIt<AppDatabase>().habitDao)
    ..registerLazySingleton<BookRepository>(
      () => BookRepositoryImpl(
        getIt<AppDatabase>(),
        getIt<BookDao>(),
        getIt<ReadingEntryDao>(),
        getIt<ReminderScheduler>(),
      ),
    )
    ..registerLazySingleton<HabitRepository>(
      () => HabitRepositoryImpl(
        getIt<HabitDao>(),
        getIt<ReadingEntryDao>(),
        clock: nowFn,
      ),
    )
    ..registerLazySingleton<StatisticsRepository>(
      () => StatisticsRepositoryImpl(
        getIt<BookDao>(),
        getIt<ReadingEntryDao>(),
      ),
    )
    // ---- Backup (SP-10) ---------------------------------------------------
    // Export/import service over the one DB + DAOs; a lazy singleton (stateless
    // apart from the injected clock). The Settings cubit is a factory (fresh
    // per screen — it holds only the transient last-action status).
    ..registerLazySingleton<BackupService>(
      () => BackupService(
        getIt<AppDatabase>(),
        getIt<BookDao>(),
        getIt<ReadingEntryDao>(),
        getIt<HabitDao>(),
        getIt<ReminderScheduler>(),
        clock: nowFn,
      ),
    )
    ..registerFactory<BackupCubit>(
      () => BackupCubit(getIt<BackupService>()),
    )
    // ---- Books feature cubits (factories — fresh per screen) --------------
    ..registerFactory<BooksCubit>(
      () => BooksCubit(getIt<BookRepository>()),
    )
    // `editing` is the book being edited, or null for the add form.
    ..registerFactoryParam<BookFormCubit, Book?, void>(
      (editing, _) => BookFormCubit(getIt<BookRepository>(), editing: editing),
    )
    // The book whose page is being updated on the detail screen. Uses the
    // app-wide clock so the day a page-update is filed under matches the
    // headline/stats date (the write date must agree with "today").
    ..registerFactoryParam<ProgressUpdateCubit, Book, void>(
      (book, _) => ProgressUpdateCubit(
        getIt<BookRepository>(),
        book: book,
        clock: nowFn,
      ),
    )
    // The per-book reminder toggle (SP-H4): orchestrates permission → persist →
    // schedule/cancel over the repo + the one ReminderScheduler seam.
    ..registerFactoryParam<BookReminderCubit, Book, void>(
      (book, _) => BookReminderCubit(
        getIt<BookRepository>(),
        getIt<ReminderScheduler>(),
        book: book,
      ),
    )
    // ---- Statistics feature cubits ----------------------------------------
    // App-wide today-total headline: a LAZY SINGLETON so the app bar (SP-07,
    // via BlocProvider.value) and the stats screen share one instance and one
    // midnight timer. The locator owns its lifecycle, so `dispose` closes it on
    // `reset()`/`unregister` — cancelling the armed midnight `Timer` and the
    // stream subscription (no leaked timer; clean teardown in tests).
    ..registerLazySingleton<TodayTotalCubit>(
      () => TodayTotalCubit(
        getIt<StatisticsRepository>(),
        clock: nowFn,
        scheduler: todayTotalScheduler ?? scheduleWithRealTimer,
      ),
      dispose: (cubit) => cubit.close(),
    )
    // The stats screen cubit: a FACTORY (fresh per route). Anchored on the
    // app-wide clock so its day/week/month range matches "today".
    ..registerFactory<StatisticsCubit>(
      () => StatisticsCubit(getIt<StatisticsRepository>(), clock: nowFn),
    )
    // ---- Habits feature cubits (factories — fresh per screen) -------------
    // The Habits tab list. Takes the ReadingEntryDao directly so it owns the
    // ONE shared per-day-totals subscription for the list window (P-1 — it
    // applies each habit's isMet in-memory, not one DAO stream per tile). Uses
    // the app-wide clock + the same next-midnight scheduler seam as
    // TodayTotalCubit so the grid/streak roll at midnight without a duplicated
    // Timer.
    ..registerFactory<HabitsCubit>(
      () => HabitsCubit(
        getIt<HabitRepository>(),
        getIt<ReadingEntryDao>(),
        clock: nowFn,
        scheduler: todayTotalScheduler ?? scheduleWithRealTimer,
      ),
    )
    // `editing` is the habit being edited, or null for the add form.
    ..registerFactoryParam<HabitFormCubit, Habit?, void>(
      (editing, _) => HabitFormCubit(
        getIt<HabitRepository>(),
        editing: editing,
        clock: nowFn,
      ),
    )
    // The habit whose detail (grid + streaks) is shown. Same clock + midnight
    // scheduler seam as the list so its window rolls at midnight too.
    ..registerFactoryParam<HabitDetailCubit, Habit, void>(
      (habit, _) => HabitDetailCubit(
        getIt<HabitRepository>(),
        habit,
        clock: nowFn,
        scheduler: todayTotalScheduler ?? scheduleWithRealTimer,
      ),
    );
}
