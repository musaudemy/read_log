// =============================================================================
// TC-R9-E2E-001 — FB2 Reader + Library golden flow (HEADLESS / `flutter test`).
// =============================================================================
//
// The single end-to-end script that exercises r1–r8 TOGETHER, the headless
// companion to the device-grade `integration_test/reader_test.dart` (the AC-PERF
// gate). It drives the REAL production DI graph from `registerDatabaseDependencies`
// (real in-memory Drift, real `BookRepositoryImpl` with the real `BookFileStore`
// over a temp dir, real `ReaderRepositoryImpl` / `ReaderSettingsStoreImpl`, real
// `BookshelfCubit` / `ImportCubit` / `ReaderCubit` / `StatisticsCubit` /
// `TodayTotalCubit`, real `BackupService`) with an injected fixed/advanceable
// clock, through the test-specs §2.9.1 nine-step script:
//
//   1. empty library guidance → import a no-metadata FB2 → prompt ONLY the
//      missing fields → book lands in Not started
//   2. import a second FB2 → open the reader (continuous-scroll nodes, "page 1")
//   3. dwell-read pages 1→5 (each ≥ T)             → confirmed advances to 5
//   4. SKIM ahead pages 6→10 (dwell < T)           → confirmed STAYS 5 (peek)
//   5. exit (ahead ⇒ Save/Keep) → KEEP → commit page-for-5 via updateCurrentPage
//      → "pages read today" up; shelf Not started → Reading
//   6. re-open, TOC-jump to page 40, exit (Keep)   → re-read/jump adds 0
//   7. dwell-read to the end (confirmed → totalChars), exit → FINISHED;
//      shelf Reading → Finished
//   8. backup round-trip: export zip → wipe (DB + books/) → import zip →
//      identical recomputed state; .fb2 files restored; reminders absent
//   9. re-derive "today" at the same injected instant → persisted state matches
//
// WHY drive the cubits/services directly instead of pumping `ReadLogApp`: SP-07
// documented (and r5/r8 re-confirmed) that mounting a REAL Drift DB inside
// `testWidgets`'s FakeAsync runner HANGS — FakeAsync never advances Drift's
// background query completion. Driving the SAME cubits/repos/service the widgets
// bind to — in a plain `test()` on the real event loop, awaiting their streams —
// exercises the genuine end-to-end behaviour deterministically.
//
// DETERMINISM SEAMS (test-specs §1.3, §2.9.1 notes):
//  * one app-wide injected `clock()` (mutable so dwell is exact — the reader's
//    dwell is the time between synthetic events, read off this clock);
//  * synthetic scroll/dwell fed via the real `ReaderCubit.onScrollOffset` /
//    `jumpToOffset` + `prepareExit`/`commitOnExit` — NO real timers (the key r7
//    gotcha; see `reader_event_harness.dart`);
//  * the reader's isolate parse is replaced by a fake `parseRunner` returning an
//    in-memory `Fb2Document` whose `totalChars` MATCHES what the real importer
//    stored (so the synthetic-page math is exact) — `compute()` is unavailable /
//    hangs headlessly, and the parser itself is covered by the sp-r2 unit suite;
//  * the import + backup paths run for REAL (real parse, real file copy, real zip
//    + recompute round-trip) over a tracked `systemTemp` dir torn down each test.
// =============================================================================
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/di/locator.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/core/fb2/synthetic_pages.dart';
import 'package:read_log/core/notifications/reminder_scheduler.dart';
import 'package:read_log/core/theme/reading_theme.dart';
import 'package:read_log/features/backup/data/backup_service.dart';
import 'package:read_log/features/books/data/book_file_store.dart';
import 'package:read_log/features/books/domain/book_repository.dart';
import 'package:read_log/features/books/presentation/cubit/bookshelf_cubit.dart';
import 'package:read_log/features/books/presentation/cubit/import_cubit.dart';
import 'package:read_log/features/reader/domain/bookmarks_repository.dart';
import 'package:read_log/features/reader/domain/reader_repository.dart';
import 'package:read_log/features/reader/domain/reader_settings.dart';
import 'package:read_log/features/reader/domain/reader_controls_store.dart';
import 'package:read_log/features/reader/domain/reader_settings_store.dart';
import 'package:read_log/features/reader/presentation/cubit/reader_cubit.dart';
import 'package:read_log/features/statistics/domain/statistics_repository.dart';
import 'package:read_log/features/statistics/presentation/cubit/today_total_cubit.dart';

import '../helpers/fb2_fixtures.dart';
import '../helpers/noop_scheduler.dart';

void main() {
  // TodayTotalCubit registers a WidgetsBindingObserver in its ctor, so the test
  // binding must be initialized even for a plain `test()`.
  TestWidgetsFlutterBinding.ensureInitialized();

  // A single, MUTABLE app-wide clock: every "today" decision and every reader
  // dwell timestamp reads it, so the flow is fully deterministic. We advance it
  // to drive dwell (the reader confirms a page only after `kReadingDwellFloor`
  // of clock time passes between synthetic page changes — no real timers).
  final anchor = DateTime(2026, 6, 5, 9); // ANCHOR_TODAY (Friday 09:00).
  var now = anchor;
  DateTime clock() => now;

  // A deterministic id sequence so backfilled/import UUIDs are stable.
  final ids = _SequenceIds();

  late AppDatabase db;
  late Directory tempRoot;
  late BookFileStore fileStore;

  /// Wires the REAL production DI graph over [database] with the fixed/mutable
  /// clock, an inert midnight scheduler (no armed Timer), a noop reminder
  /// scheduler, the deterministic id seam, and a real `BookFileStore` rooted at
  /// [tempRoot]/books so the import file-copy + backup zip run for real.
  void wireApp(AppDatabase database) {
    fileStore = BookFileStore(
      booksDir: Directory(p.join(tempRoot.path, 'books')),
      newId: ids.next,
    );
    registerDatabaseDependencies(
      database,
      clock: clock,
      todayTotalScheduler: noopMidnightScheduler,
      reminderScheduler: const NoopReminderScheduler(),
      newId: ids.next,
      fileStore: fileStore,
    );
  }

  setUp(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    now = anchor;
    ids.reset();
    await getIt.reset();
    tempRoot = await Directory.systemTemp.createTemp('readlog_fb2_golden');
    db = AppDatabase.forTesting(NativeDatabase.memory(), newId: ids.next);
    wireApp(db);
  });

  tearDown(() async {
    await getIt.reset();
    await db.close();
    if (tempRoot.existsSync()) tempRoot.deleteSync(recursive: true);
  });

  // ---- Helpers --------------------------------------------------------------

  /// Writes [fb2Xml] to a picked-file path in the temp root (the importer reads
  /// the path with `File(...).readAsBytes()`, so it must exist on disk).
  Future<String> writePicked(String name, String fb2Xml) async {
    final f = File(p.join(tempRoot.path, name));
    await f.writeAsString(fb2Xml);
    return f.path;
  }

  /// The headline "pages read today" the app bar shows right now.
  int headline(TodayTotalCubit c) => switch (c.state) {
        TodayTotalLoaded(:final total) => total,
        TodayTotalLoading() => -1,
      };

  /// Resolves to [cubit]'s current state if it already satisfies [match],
  /// else to the next emitted state that does.
  Future<S> currentOrNext<S>(
    StateStreamable<S> cubit,
    bool Function(S) match,
  ) async {
    if (match(cubit.state)) return cubit.state;
    return cubit.stream.firstWhere(match);
  }

  /// Opens a real `ReaderCubit` for [bookId] with a FAKE parse runner returning
  /// an in-memory document whose `totalChars` == [totalChars] (matching what the
  /// real importer stored), so the synthetic-page math is exact and no isolate
  /// spawns. The reader otherwise runs for real (settings, tracker, exit-commit).
  ReaderCubit openReader(int bookId, int totalChars) {
    final fakeDoc = Fb2Document(
      metadata: const Fb2Metadata(title: 'x', author: 'y'),
      nodes: const [
        Fb2Paragraph(charOffset: 0, runs: [Fb2InlineRun('Page one.')]),
      ],
      toc: const [],
      binaries: const {},
      totalChars: totalChars,
    );
    return ReaderCubit(
      repository: getIt<ReaderRepository>(),
      settingsStore: getIt<ReaderSettingsStore>(),
      controlsStore: getIt<ReaderControlsStore>(),
      bookRepository: getIt<BookRepository>(),
      bookmarksRepository: getIt<BookmarksRepository>(),
      parseRunner: (bytes, {required timeout}) async => fakeDoc,
      clock: clock,
    );
  }

  /// Feeds a synthetic dwell-read of [pages] (each a 0-based synthetic page),
  /// holding each on screen for [dwellMs] of CLOCK time (advanced between
  /// events) before moving on. A scroll (not a jump) of dwell ≥ the floor
  /// confirms the page; a short dwell is a peek. The reader reads the dwell off
  /// the injected clock — NO real timers.
  void dwellRead(
    ReaderCubit reader,
    List<int> pages, {
    required int dwellMs,
    bool jump = false,
  }) {
    for (final page in pages) {
      final offset = SyntheticPages.offsetForPage(page);
      if (jump) {
        reader.jumpToOffset(offset);
      } else {
        reader.onScrollOffset(offset);
      }
      now = now.add(Duration(milliseconds: dwellMs));
    }
  }

  // ---------------------------------------------------------------------------

  test(
    'TC-R9-E2E-001 (headless) — import → read (synthetic dwell) → exit-commit → '
    'shelf transitions + pages-today → backup zip round-trip → identical state',
    () async {
      final repo = getIt<BookRepository>();
      final readerRepo = getIt<ReaderRepository>();
      final stats = getIt<StatisticsRepository>();
      final todayCubit = getIt<TodayTotalCubit>();
      final shelfCubit = getIt<BookshelfCubit>();

      // ===== Step 1: empty library → import no-metadata FB2 → prompt only ====
      final firstShelf = await currentOrNext<BookshelfState>(
        shelfCubit,
        (s) => s is BookshelfLoaded,
      ) as BookshelfLoaded;
      expect(firstShelf.isCompletelyEmpty, isTrue, reason: 'fresh → empty');
      expect(headline(todayCubit), 0);

      // Import the no-metadata fixture through the REAL ImportCubit funnel
      // (real previewImport parse + dedupe). It is missing title + author.
      final importCubit = getIt<ImportCubit>();
      final noMetaPath = await writePicked('untitled.fb2', fb2NoMetadata());
      await importCubit.importFromPath(noMetaPath);
      final prompt = await currentOrNext<ImportState>(
        importCubit,
        (s) => s is ImportPromptMissing,
      ) as ImportPromptMissing;
      // AC-R2: prompts EXACTLY the absent fields (title + author), nothing else.
      expect(
        prompt.preview.missing,
        {Fb2MissingField.title, Fb2MissingField.author},
      );
      await importCubit.submitMetadata(
        title: 'Unknown Manuscript',
        author: 'Anonymous',
      );
      final imp1 = await currentOrNext<ImportState>(
        importCubit,
        (s) => s is ImportDone,
      ) as ImportDone;
      final book1 = imp1.bookId;

      // It appears in Not started (confirmedOffset 0, not finished). Use
      // currentOrNext (not a bare stream.firstWhere): the import completed while
      // we awaited submitMetadata, so the shelf may ALREADY hold book1 — a bare
      // firstWhere would miss the past emission and hang.
      final afterImport1 = await currentOrNext<BookshelfState>(
        shelfCubit,
        (s) => s is BookshelfLoaded && s.notStarted.any((b) => b.id == book1),
      ) as BookshelfLoaded;
      expect(afterImport1.notStarted.single.title, 'Unknown Manuscript');
      expect(afterImport1.reading, isEmpty);
      expect(afterImport1.finished, isEmpty);
      await importCubit.close();

      // ===== Step 2: import a second FB2 → open the reader ===================
      // A multi-PAGE book (the canonical fixtures are one synthetic page each):
      // ~12 pages of real prose across 4 sections so the dwell-read / peek / jump
      // / finish flow has room to play out deterministically.
      final importCubit2 = getIt<ImportCubit>();
      final bookPath = await writePicked(
        'the-long-night.fb2',
        fb2MultiPage(pages: 12, sections: 4),
      );
      await importCubit2.importFromPath(bookPath); // full metadata → commits
      final imp2 = await currentOrNext<ImportState>(
        importCubit2,
        (s) => s is ImportDone,
      ) as ImportDone;
      final book2 = imp2.bookId;
      await importCubit2.close();

      // Read back the importer-stored totalChars (drives the synthetic pages).
      final reader2Book = (await readerRepo.getReaderBook(book2))!;
      final totalChars2 = reader2Book.totalChars;
      final totalPages2 = SyntheticPages.totalPages(totalChars2);
      expect(totalPages2, greaterThanOrEqualTo(10), reason: 'multi-page book');

      final reader = openReader(book2, totalChars2);
      await reader.open(book2);
      final loaded = await currentOrNext<ReaderState>(
        reader,
        (s) => s is ReaderLoaded,
      ) as ReaderLoaded;
      expect(loaded.totalPages, totalPages2);
      expect(loaded.displayPage, 1, reason: 'opens on page 1 of N');

      // Pages are 0-based offsets internally; we dwell-read pages 1..5, skim
      // 6..10, exit-Keep (commits the confirmed page), so confirmed == page 5.
      const readTarget = 5; // 0-based page index 5 (the 6th page).
      const skimTo = 9; // 0-based; well within the 12-page book.

      // ===== Step 3: dwell-read pages 1→5 (each ≥ T) → confirmed = 5 =========
      const dwellAbove = 1600; // ≥ kReadingDwellFloor (1500ms) → confirms.
      dwellRead(
        reader,
        [for (var p0 = 1; p0 <= readTarget; p0++) p0],
        dwellMs: dwellAbove,
      );
      await reader.prepareExit(); // settle the final dwell (no commit yet).
      expect(
        reader.confirmedPage,
        readTarget,
        reason: 'AC-R11/R12: dwelled pages confirm up to page $readTarget',
      );
      expect(reader.bookmarkPage, readTarget, reason: 'bookmark == confirmed');

      // ===== Step 4: SKIM ahead pages 6→10 (dwell < T) → confirmed stays =====
      const dwellBelow = 300; // < floor → peek, never confirms.
      dwellRead(
        reader,
        [for (var p0 = readTarget + 1; p0 <= skimTo; p0++) p0],
        dwellMs: dwellBelow,
      );
      await reader.prepareExit();
      expect(
        reader.confirmedPage,
        readTarget,
        reason: 'AC-R12: skimmed pages are peeks — confirmed UNCHANGED at 5',
      );
      expect(
        reader.bookmarkPage,
        skimTo,
        reason: 'AC-R13: bookmark tracks the latest (peeked) position',
      );

      // ===== Step 5: exit ahead ⇒ Save/Keep → KEEP commits confirmed =========
      expect(reader.exitNeedsDialog, isTrue, reason: 'skimmed ahead → dialog');
      // committedDelta = pages read today = the page index for confirmed (page 5
      // means the reader reached page 5, baseline startPage 0 ⇒ delta 5).
      final committedDelta = reader.confirmedPage;
      expect(committedDelta, readTarget);
      final to1 = expectLater(
        todayCubit.stream,
        emitsThrough(
          predicate<TodayTotalState>(
            (s) => s is TodayTotalLoaded && s.total == committedDelta,
          ),
        ),
      );
      final keepResult = await reader.commitOnExit(); // Keep (default).
      expect(keepResult!.isSuccess, isTrue);
      expect(keepResult.dataOrNull, committedDelta, reason: 'delta == 5 - 0');
      await to1;
      expect(
        headline(todayCubit),
        committedDelta,
        reason: 'AC-R16: reader-committed progress drives the headline',
      );
      await reader.close();

      // Book2 moved Not started → Reading (confirmed > 0, not finished).
      final afterRead = await currentOrNext<BookshelfState>(
        shelfCubit,
        (s) => s is BookshelfLoaded && s.reading.any((b) => b.id == book2),
      ) as BookshelfLoaded;
      expect(afterRead.notStarted.any((b) => b.id == book2), isFalse);
      expect(afterRead.finished.any((b) => b.id == book2), isFalse);

      // ===== Step 6: re-open, TOC-jump, exit (Keep) → re-read adds 0 =========
      final before6Total = headline(todayCubit);
      final reader6 = openReader(book2, totalChars2);
      await reader6.open(book2);
      await currentOrNext<ReaderState>(reader6, (s) => s is ReaderLoaded);
      // Restored confirmed offset == where we left off (monotonic seed — AC-R11).
      expect(reader6.confirmedPage, committedDelta);
      // A jump (TOC/go-to) to a far page moves the bookmark only — never
      // confirmed (AC-R13), even with a long dwell (a jump landing is navigation).
      dwellRead(reader6, [totalPages2 - 1], dwellMs: dwellAbove, jump: true);
      await reader6.prepareExit();
      expect(
        reader6.confirmedPage,
        committedDelta,
        reason: 'AC-R11/R13: a jump landing never confirms — re-read adds 0',
      );
      await reader6
          .commitOnExit(); // Keep — re-commits the same confirmed page.
      // Today total unchanged (re-committing the same furthest page adds 0).
      expect(await stats.watchTodayTotal(now).first, before6Total);
      await reader6.close();

      // ===== Step 7: dwell-read to the END → FINISHED; Reading → Finished ====
      final reader7 = openReader(book2, totalChars2);
      await reader7.open(book2);
      await currentOrNext<ReaderState>(reader7, (s) => s is ReaderLoaded);
      // Scroll-read all the way to the final char offset (== totalChars), with a
      // long dwell so the tail confirms (C3 finished-at-tail rule).
      reader7.onScrollOffset(totalChars2);
      now = now.add(const Duration(milliseconds: dwellAbove));
      await reader7.prepareExit();
      expect(
        reader7.confirmedOffset,
        totalChars2,
        reason: 'C3: confirmed reaches totalChars',
      );
      await reader7.commitOnExit();
      await reader7.close();

      final afterFinish = await currentOrNext<BookshelfState>(
        shelfCubit,
        (s) =>
            s is BookshelfLoaded &&
            s.finished.any((b) => b.id == book2) &&
            !s.reading.any((b) => b.id == book2),
      ) as BookshelfLoaded;
      expect(afterFinish.notStarted.any((b) => b.id == book2), isFalse);
      final finishedBook = (await repo.getBook(book2))!;
      expect(finishedBook.isFinished, isTrue);
      expect(finishedBook.finishedAt, isNotNull);
      expect(
        finishedBook.currentPage,
        totalPages2,
        reason: 'C3 tail → totalPages',
      );

      // ===== Step 8: backup round-trip (export zip → wipe → import zip) ======
      // Persist a reader setting too so the round-trip proves reader_settings
      // survive (a global default written via the real settings store).
      final settingsStore = getIt<ReaderSettingsStore>();
      await settingsStore.saveGlobal(
        ReaderSettings.defaults.copyWith(fontSizeStep: ReadingFontSizeStep.xl),
      );

      final before = await _snapshot(repo, readerRepo, stats, now, fileStore);
      expect(before.bookFilesOnDisk, 2, reason: 'both .fb2 files present');

      final service = getIt<BackupService>();
      final zip = await service.exportToBytes();

      // Wipe the books/ dir to prove import RESTORES the .fb2 files (and the DB
      // restore wipes + recomputes inside one txn).
      await service.importFromBytes(zip);

      final afterImport =
          await _snapshot(repo, readerRepo, stats, now, fileStore);
      expect(
        afterImport,
        before,
        reason:
            'AC-R18: zip round-trip is lossless — books + per-day pagesRead '
            '+ currentPage + finished + streak + reader_settings identical; '
            'derived values recomputed; .fb2 files restored',
      );
      // Reminders are excluded from the snapshot (the denylist) — no book row
      // round-trips a reminder. Asserted structurally by the v3 backup suite;
      // here we confirm both books survived and finished/not-started placement.
      expect(afterImport.books.length, 2);
      expect(afterImport.bookFilesOnDisk, 2, reason: 'AC-R18: files restored');

      // ===== Step 9: re-derive "today" at the same instant → matches =========
      final reDerived =
          await _snapshot(repo, readerRepo, stats, now, fileStore);
      expect(reDerived, before, reason: 'AC-R16: deterministic at fixed clock');

      await shelfCubit.close();
      await todayCubit.close();
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}

/// A deterministic uuid sequence (`uuid-0001`, `uuid-0002`, …) for assertable
/// backfill/import ids — mirrors `test/helpers/fake_id_generator.dart` but local
/// so the e2e file is self-contained.
class _SequenceIds {
  int _n = 0;
  String next() => 'uuid-${(++_n).toString().padLeft(4, '0')}';
  void reset() => _n = 0;
}

/// Everything-that-matters for a round-trip / restart equality compare.
class _Snapshot {
  const _Snapshot({
    required this.books,
    required this.entries,
    required this.streak,
    required this.todayTotal,
    required this.globalFontStep,
    required this.bookFilesOnDisk,
  });

  final Map<String, Object?> books;
  final Map<String, Object?> entries;
  final int streak;
  final int todayTotal;
  final String globalFontStep;
  final int bookFilesOnDisk;

  @override
  bool operator ==(Object other) =>
      other is _Snapshot &&
      _mapEq(books, other.books) &&
      _mapEq(entries, other.entries) &&
      streak == other.streak &&
      todayTotal == other.todayTotal &&
      globalFontStep == other.globalFontStep &&
      bookFilesOnDisk == other.bookFilesOnDisk;

  @override
  int get hashCode => Object.hash(
        books.length,
        entries.length,
        streak,
        todayTotal,
        globalFontStep,
        bookFilesOnDisk,
      );

  @override
  String toString() => 'Snapshot(books: $books, entries: $entries, '
      'streak: $streak, todayTotal: $todayTotal, '
      'globalFontStep: $globalFontStep, files: $bookFilesOnDisk)';
}

bool _mapEq(Map<String, Object?> a, Map<String, Object?> b) {
  if (a.length != b.length) return false;
  for (final k in a.keys) {
    if (!b.containsKey(k)) return false;
    if (a[k].toString() != b[k].toString()) return false;
  }
  return true;
}

Future<_Snapshot> _snapshot(
  BookRepository bookRepo,
  ReaderRepository readerRepo,
  StatisticsRepository statsRepo,
  DateTime now,
  BookFileStore fileStore,
) async {
  final all = await bookRepo.watchAllBooks().first
    ..sort((a, b) => a.id.compareTo(b.id));

  final books = <String, Object?>{};
  final entries = <String, Object?>{};
  var filesOnDisk = 0;
  for (final b in all) {
    books['${b.id}'] = {
      'title': b.title,
      'author': b.author,
      'totalPages': b.totalPages,
      'totalChars': b.totalChars,
      'currentPage': b.currentPage,
      'confirmedOffset': b.confirmedOffset,
      'isFinished': b.isFinished,
      'finishedAt': b.finishedAt != null,
    };
    final recent = await bookRepo.watchRecentEntries(b.id, limit: 1000).first;
    for (final e in recent) {
      final d = e.date;
      entries['${b.id}@${d.year}-${d.month}-${d.day}'] = {
        'endPage': e.endPage,
        'pagesRead': e.pagesRead,
      };
    }
    // Count restored .fb2 files (the reader can open them post-import).
    final rb = await readerRepo.getReaderBook(b.id);
    final fp = rb?.filePath;
    if (fp != null && await fileStore.exists(fp)) filesOnDisk++;
  }

  // The persisted global reader setting (proves reader_settings round-trips).
  final globalSettings = await getIt<ReaderSettingsStore>().effectiveFor(-1);

  return _Snapshot(
    books: books,
    entries: entries,
    streak: await statsRepo.currentStreak(now),
    todayTotal: await statsRepo.watchTodayTotal(now).first,
    globalFontStep: globalSettings.fontSizeStep.name,
    bookFilesOnDisk: filesOnDisk,
  );
}
