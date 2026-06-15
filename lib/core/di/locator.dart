import 'dart:io';

import 'package:get_it/get_it.dart';
import 'package:path/path.dart' as p;

import '../database/app_database.dart';
import '../database/daos/book_dao.dart';
import '../database/daos/bookmarks_dao.dart';
import '../database/daos/habit_dao.dart';
import '../database/daos/reader_controls_dao.dart';
import '../database/daos/reader_settings_dao.dart';
import '../database/daos/reading_entry_dao.dart';
import '../notifications/reminder_scheduler.dart';
import '../reader/volume_key_channel.dart';
import '../utils/id_generator.dart';
import '../../features/backup/data/backup_service.dart';
import '../../features/backup/presentation/cubit/backup_cubit.dart';
import '../../features/books/data/book_file_store.dart';
import '../../features/books/data/cover_store.dart';
import '../../features/books/data/book_repository_impl.dart';
import '../../features/books/domain/book.dart';
import '../../features/books/domain/book_repository.dart';
import '../../features/books/presentation/cubit/book_reminder_cubit.dart';
import '../../features/books/presentation/cubit/bookshelf_cubit.dart';
import '../../features/books/presentation/cubit/import_cubit.dart';
import '../../features/habits/data/habit_repository_impl.dart';
import '../../features/habits/domain/habit.dart';
import '../../features/habits/domain/habit_repository.dart';
import '../../features/habits/presentation/cubit/habit_detail_cubit.dart';
import '../../features/habits/presentation/cubit/habit_form_cubit.dart';
import '../../features/habits/presentation/cubit/habits_cubit.dart';
import '../../features/reader/data/bookmarks_repository_impl.dart';
import '../../features/reader/data/reader_controls_store_impl.dart';
import '../../features/reader/data/reader_repository_impl.dart';
import '../../features/reader/data/reader_settings_store_impl.dart';
import '../../features/reader/domain/bookmarks_repository.dart';
import '../../features/reader/domain/reader_controls_store.dart';
import '../../features/reader/domain/reader_repository.dart';
import '../../features/reader/domain/reader_settings_store.dart';
import '../../features/reader/presentation/cubit/reader_cubit.dart';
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
/// [newId] is the **id-generator seam** (ADR-7 / C2). It is wired into the
/// [AppDatabase] **constructor** (not resolved from `getIt`) because the v2→v3
/// migration backfills UUIDs *before* DI exists — so it must reach the DB through
/// the open call here. Production omits it ⇒ the real [uuidV4]; a test entrypoint
/// can inject a deterministic sequence. The same generator is also registered as
/// a singleton so write paths that mint UUIDs at runtime share one source.
Future<void> configureDependencies({
  AppDatabase? database,
  DateTime Function()? clock,
  MidnightScheduler? todayTotalScheduler,
  ReminderScheduler? reminderScheduler,
  IdGenerator? newId,
  BookFileStore? fileStore,
  CoverStore? coverStore,
  VolumeKeyChannel? volumeKeyChannel,
}) async {
  final idGen = newId ?? uuidV4;
  final db = database ?? await AppDatabase.open(newId: idGen);
  // The FB2 file store (sp-r3). Production (no injected [database]) resolves the
  // real `<appDocs>/books/` via `path_provider`; a test that injects a [database]
  // (and no [fileStore]) gets a `systemTemp`-rooted store so `path_provider`'s
  // platform channel is never touched in a plain `test()` (mirrors the injected
  // DB seam). An explicit [fileStore] always wins.
  final store = fileStore ??
      (database == null
          ? await BookFileStore.open(newId: idGen)
          : _tempBookFileStore(idGen));
  // The cover store (sp-r5) — same injected-seam discipline as the file store.
  final covers = coverStore ??
      (database == null ? await CoverStore.open() : _tempCoverStore());
  registerDatabaseDependencies(
    db,
    clock: clock,
    todayTotalScheduler: todayTotalScheduler,
    reminderScheduler: reminderScheduler,
    newId: idGen,
    fileStore: store,
    coverStore: covers,
    volumeKeyChannel: volumeKeyChannel,
  );
}

/// A `systemTemp`-rooted [BookFileStore] for tests that inject an in-memory DB
/// but no explicit store — keeps the DI graph buildable without `path_provider`.
BookFileStore _tempBookFileStore(IdGenerator newId) => BookFileStore(
      booksDir: Directory(p.join(Directory.systemTemp.path, 'read_log_books')),
      newId: newId,
    );

/// A `systemTemp`-rooted [CoverStore] for tests that inject an in-memory DB but
/// no explicit cover store — keeps the DI graph buildable without `path_provider`.
CoverStore _tempCoverStore() => CoverStore(
      coversDir:
          Directory(p.join(Directory.systemTemp.path, 'read_log_covers')),
    );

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
  IdGenerator? newId,
  BookFileStore? fileStore,
  CoverStore? coverStore,
  VolumeKeyChannel? volumeKeyChannel,
}) {
  // One app-wide clock for every "today"-dependent collaborator (parent
  // contract: no hidden DateTime.now()). Production ⇒ the real wall clock.
  final nowFn = clock ?? DateTime.now;
  // The app-wide id-generator seam (ADR-7). The DB already received this via its
  // constructor (the migration path); registering it makes the same generator
  // available to runtime write paths (e.g. minting a UUID on import — sp-r3).
  final idGen = newId ?? uuidV4;
  // The FB2 file store (sp-r3). Defaulted to a `systemTemp`-rooted store when a
  // test registers directly without one (no `path_provider` access).
  final store = fileStore ?? _tempBookFileStore(idGen);
  // The cover store (sp-r5). Same default-to-temp discipline as the file store.
  final covers = coverStore ?? _tempCoverStore();
  getIt
    ..registerSingleton<AppDatabase>(db)
    ..registerSingleton<IdGenerator>(idGen)
    ..registerSingleton<BookFileStore>(store)
    ..registerSingleton<CoverStore>(covers)
    ..registerSingleton<ReminderScheduler>(
      reminderScheduler ?? LocalNotificationsReminderScheduler(clock: nowFn),
      dispose: (scheduler) => scheduler.dispose(),
    )
    // The native volume-key interception seam (P1 / AC-P1). Shared infra like
    // the reminder scheduler: a lazy singleton so it's only built when the
    // reader first asks for it (a plain test that never opens the reader never
    // touches the platform channel). Production defaults to the real channel
    // (a no-op off-Android / when no host answers); tests inject a stub bound
    // to a mock MethodChannel. The `dispose` releases its broadcast controller +
    // detaches the native handler on a locator `reset()` (DB-recovery retry).
    ..registerLazySingleton<VolumeKeyChannel>(
      () => volumeKeyChannel ?? VolumeKeyChannel(),
      dispose: (channel) => channel.dispose(),
    )
    ..registerLazySingleton<BookDao>(() => getIt<AppDatabase>().bookDao)
    ..registerLazySingleton<ReadingEntryDao>(
      () => getIt<AppDatabase>().readingEntryDao,
    )
    ..registerLazySingleton<HabitDao>(() => getIt<AppDatabase>().habitDao)
    ..registerLazySingleton<ReaderSettingsDao>(
      () => getIt<AppDatabase>().readerSettingsDao,
    )
    ..registerLazySingleton<ReaderControlsDao>(
      () => getIt<AppDatabase>().readerControlsDao,
    )
    ..registerLazySingleton<BookmarksDao>(
      () => getIt<AppDatabase>().bookmarksDao,
    )
    ..registerLazySingleton<BookRepository>(
      () => BookRepositoryImpl(
        getIt<AppDatabase>(),
        getIt<BookDao>(),
        getIt<ReadingEntryDao>(),
        getIt<ReminderScheduler>(),
        getIt<BookFileStore>(),
        coverStore: getIt<CoverStore>(),
        newId: getIt<IdGenerator>(),
        clock: nowFn,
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
    // ---- Reader (sp-r6) ---------------------------------------------------
    // The reader depends only on these interfaces (AC-R19). The repository
    // wraps BookDao (book row + bookmark write) + the FB2 file store; the
    // settings store wraps the sp-r1 ReaderSettingsDao (global+per-book merge).
    ..registerLazySingleton<ReaderRepository>(
      () => ReaderRepositoryImpl(
        getIt<BookDao>(),
        getIt<BookFileStore>(),
      ),
    )
    ..registerLazySingleton<ReaderSettingsStore>(
      () => ReaderSettingsStoreImpl(getIt<ReaderSettingsDao>()),
    )
    // The global reading-controls config (Epic A / A0b). Interface-typed (the
    // cubit/page depend only on `ReaderControlsStore`, never the impl — enforced
    // by the store-interface grep). Wraps the single-row DAO + codec; the store
    // lazily materialises the default row on first read (ADR-A2). Wired into the
    // ReaderCubit factory below.
    ..registerLazySingleton<ReaderControlsStore>(
      () => ReaderControlsStoreImpl(getIt<ReaderControlsDao>()),
    )
    // The user bookmarks + highlights persistence (Epic C / ADR-C2/C3).
    // Interface-typed (the cubit/page depend only on `BookmarksRepository`,
    // never the impl — enforced by the interface grep, TC-C-GREP-003). Wraps the
    // BookmarksDao (rows ↔ domain); never touches Books.* (AC-C7).
    ..registerLazySingleton<BookmarksRepository>(
      () => BookmarksRepositoryImpl(getIt<BookmarksDao>()),
    )
    // ---- Backup (SP-10) ---------------------------------------------------
    // Export/import service over the one DB + DAOs; a lazy singleton (stateless
    // apart from the injected clock). The Settings cubit is a factory (fresh
    // per screen — it holds only the transient last-action status).
    ..registerLazySingleton<BackupService>(
      () => BackupService(
        getIt<AppDatabase>(),
        getIt<BookFileStore>(),
        clock: nowFn,
      ),
    )
    ..registerFactory<BackupCubit>(
      () => BackupCubit(getIt<BackupService>()),
    )
    // ---- Books feature cubits (factories — fresh per screen) --------------
    // The 3-shelf library (sp-r5): ONE watchAllBooks() stream split in the cubit
    // (Eng C9) into Reading / Not started / Finished. Replaces the old
    // active/finished BooksCubit.
    ..registerFactory<BookshelfCubit>(
      () => BookshelfCubit(getIt<BookRepository>(), clock: nowFn),
    )
    // The FB2 import flow (sp-r5): file_picker → previewImport → metadata sheet
    // → commitImport. The ONLY way to add a book (AC-R6). The file picker is the
    // default seam; tests inject a fake picker.
    ..registerFactory<ImportCubit>(
      () => ImportCubit(getIt<BookRepository>()),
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
    // The reader cubit: a FACTORY (fresh per /reader/:id route). Uses the
    // app-wide clock as its bookmark-persist-throttle seam (no hidden now()).
    // open(bookId) is called by ReaderPage after creation.
    ..registerFactory<ReaderCubit>(
      () => ReaderCubit(
        repository: getIt<ReaderRepository>(),
        settingsStore: getIt<ReaderSettingsStore>(),
        // The global reading-controls config seam (Epic A / ADR-A2) — separate
        // from the per-book settings store; drives the brightness dimmer + the
        // volume/tap action maps.
        controlsStore: getIt<ReaderControlsStore>(),
        // The exit-commit drives the **unchanged** updateCurrentPage engine
        // (AC-NF5) so a reader close updates the headline / streak / habits
        // (AC-R16) — the reader is a new caller, not new math.
        bookRepository: getIt<BookRepository>(),
        // The bookmarks + highlights seam (Epic C / ADR-C2/C3) — interface-typed;
        // writes only the bookmarks/highlights tables, never Books.* (AC-C7).
        bookmarksRepository: getIt<BookmarksRepository>(),
        clock: nowFn,
      ),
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
