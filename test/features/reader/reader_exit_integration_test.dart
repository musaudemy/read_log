// AC-R16 integration: a reader exit drives the UNCHANGED tracking engine, so
// "pages read today" / streak / habits all update from reader-committed
// progress (sp-r7 micro-plan "Integration"). Real in-memory Drift + real
// BookRepositoryImpl + real ReaderRepositoryImpl + real ReaderCubit + a real
// file store over a temp dir; only the clock is injected (fixed "today").
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/book_dao.dart';
import 'package:read_log/core/database/daos/reading_entry_dao.dart';
import 'package:read_log/core/fb2/fb2_parser.dart';
import 'package:read_log/core/fb2/synthetic_pages.dart';
import 'package:read_log/core/notifications/reminder_scheduler.dart';
import 'package:read_log/core/progress/progress_engine.dart';
import 'package:read_log/core/utils/date_x.dart';
import 'package:read_log/features/books/data/book_file_store.dart';
import 'package:read_log/features/books/data/book_repository_impl.dart';
import 'package:read_log/features/reader/data/bookmarks_repository_impl.dart';
import 'package:read_log/features/reader/data/reader_repository_impl.dart';
import 'package:read_log/features/reader/domain/reader_controls_config.dart';
import 'package:read_log/features/reader/domain/reader_controls_store.dart';
import 'package:read_log/features/reader/domain/reader_settings.dart';
import 'package:read_log/features/reader/domain/reader_settings_store.dart';
import 'package:read_log/features/reader/presentation/cubit/reader_cubit.dart';

import '../../helpers/db_harness.dart';
import '../../helpers/fb2_fixtures.dart';

/// A no-op settings store (this integration is about progress, not settings).
class _NoopSettingsStore implements ReaderSettingsStore {
  @override
  Future<ReaderSettings> effectiveFor(int bookId) async =>
      ReaderSettings.defaults;
  @override
  Stream<ReaderSettings> watchEffectiveFor(int bookId) =>
      Stream<ReaderSettings>.value(ReaderSettings.defaults);
  @override
  Future<void> saveForBook(int bookId, ReaderSettings settings) async {}
  @override
  Future<void> saveGlobal(ReaderSettings settings) async {}
}

/// A no-op controls store (this integration is about progress, not controls).
class _NoopControlsStore implements ReaderControlsStore {
  @override
  Stream<ReaderControlsConfig> watch() =>
      Stream<ReaderControlsConfig>.value(ReaderControlsConfig.defaults());
  @override
  Future<void> save(ReaderControlsConfig config) async {}
}

void main() {
  late AppDatabase db;
  late BookDao bookDao;
  late ReadingEntryDao entryDao;
  late BookFileStore fileStore;
  late BookRepositoryImpl bookRepo;
  late ReaderRepositoryImpl readerRepo;
  late Directory tempDir;

  // Fixed "today" (the injected clock everywhere — deterministic).
  DateTime now = DateTime(2026, 6, 5, 9);
  DateTime clock() => now;

  setUp(() {
    db = newTestDatabase();
    bookDao = db.bookDao;
    entryDao = db.readingEntryDao;
    tempDir = Directory.systemTemp.createTempSync('readlog_r7_int_');
    fileStore = BookFileStore(
      booksDir: Directory(p.join(tempDir.path, 'books')),
      newId: () => 'fixed-uuid',
    );
    bookRepo = BookRepositoryImpl(
      db,
      bookDao,
      entryDao,
      const NoopReminderScheduler(),
      fileStore,
      clock: clock,
    );
    readerRepo = ReaderRepositoryImpl(bookDao, fileStore);
    now = DateTime(2026, 6, 5, 9);
  });

  tearDown(() async {
    await db.close();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  /// Stores the fixture bytes + seeds a matching FB2 book row, returns its id.
  Future<int> seedReadableBook() async {
    final bytes = fb2WarAndPeace().codeUnits;
    final stored = await fileStore.store(bytes);
    final doc = Fb2Parser.parse(bytes);
    return bookDao.insertBook(
      BooksCompanion.insert(
        title: 'War and Peace',
        totalPages: SyntheticPages.totalPages(doc.totalChars),
        createdAt: DateTime(2026, 6, 1),
        format: const Value('fb2'),
        filePath: Value(stored.relPath),
        fileHash: Value(stored.hash),
        totalChars: Value(doc.totalChars),
      ),
    );
  }

  ReaderCubit buildCubit() => ReaderCubit(
        repository: readerRepo,
        settingsStore: _NoopSettingsStore(),
        controlsStore: _NoopControlsStore(),
        bookRepository: bookRepo,
        // Real bookmarks repo over the in-memory DB (Epic C) — empty for these
        // progress specs, but the watch streams must construct.
        bookmarksRepository: BookmarksRepositoryImpl(db.bookmarksDao),
        // Parse inline (no isolate) for a deterministic headless test.
        parseRunner: (b, {required timeout}) async => Fb2Parser.parse(b),
        clock: clock,
      );

  test(
      'AC-R16: a dwell-read + reader exit updates today total + streak via the '
      'unchanged updateCurrentPage engine', () async {
    final id = await seedReadableBook();
    final cubit = buildCubit();
    await cubit.open(id);

    final loaded = cubit.state as ReaderLoaded;
    final totalChars = loaded.book.totalChars;
    expect(totalChars, greaterThan(0));

    // Dwell-read forward to the LAST char offset of the book (a confirmed read
    // to the end) — exercises the C3 tail rule end-to-end.
    cubit.onScrollOffset(totalChars);
    now = now.add(const Duration(milliseconds: 1600));
    await cubit.prepareExit();
    await cubit.commitOnExit(save: false);

    final expectedPage = loaded.totalPages; // tail rule → totalPages

    // The engine wrote an entry for "today" with the derived pages-read delta.
    final isoToday = civilDate(now);
    final entry = await entryDao.entryForDay(id, isoToday);
    expect(entry, isNotNull);
    expect(entry!.endPage, expectedPage);
    expect(entry.pagesRead, expectedPage); // startPage 0 → delta == page

    // Headline "pages read today" = SUM of today's pagesRead (unchanged path).
    final todayTotal = await entryDao.sumPagesInRange(isoToday, isoToday);
    expect(todayTotal, expectedPage);
    expect(todayTotal, greaterThan(0));

    // Streak picks up today's entry through the unchanged ProgressEngine.
    final dates = await entryDao.distinctEntryDates();
    final streak = ProgressEngine.currentStreak(
      dates.map(parseCivilDate),
      today: now,
    );
    expect(streak, 1);

    // The book row reflects the commit: finished (read to the end), currentPage
    // at totalPages, confirmedOffset at the end of the book.
    final row = await bookDao.getById(id);
    expect(row!.currentPage, expectedPage);
    expect(row.confirmedOffset, totalChars);
    expect(row.finishedAt, isNotNull, reason: 'C3 tail → finishedAt sets');

    await cubit.close();
  });

  test(
      'AC-R11/R16: re-reading earlier pages on a later exit adds 0 to the day '
      '(monotonic, via the engine)', () async {
    final id = await seedReadableBook();

    // Session 1: dwell-read to the END of the book and commit (finished).
    final c1 = buildCubit();
    await c1.open(id);
    final total = (c1.state as ReaderLoaded).book.totalChars;
    c1.onScrollOffset(total);
    now = now.add(const Duration(milliseconds: 1600));
    await c1.prepareExit();
    await c1.commitOnExit(save: false);
    await c1.close();

    final isoToday = civilDate(now);
    final afterFirst = await entryDao.sumPagesInRange(isoToday, isoToday);
    expect(afterFirst, greaterThan(0));

    // Session 2 (same day): re-open (confirmed restored to the end), scroll BACK
    // to the start and exit. Confirmed is monotonic → it stays at the furthest
    // read, so today's total is UNCHANGED (re-read adds 0 — AC-R11).
    final c2 = buildCubit();
    await c2.open(id);
    c2.onScrollOffset(0);
    now = now.add(const Duration(milliseconds: 1600));
    await c2.prepareExit();
    expect(c2.exitNeedsDialog, isFalse, reason: 'behind confirmed, not ahead');
    await c2.commitOnExit(save: false);
    await c2.close();

    final afterSecond = await entryDao.sumPagesInRange(isoToday, isoToday);
    expect(afterSecond, afterFirst, reason: 're-read adds 0 to the day');
  });
}
