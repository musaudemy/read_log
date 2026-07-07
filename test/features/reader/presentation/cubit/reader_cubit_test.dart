// ReaderCubit specs — test-specs §2.6.1 (TC-R6-CUBIT-001..010).
//
// Mocks the reader repository + settings store (interfaces only — AC-R19) and
// injects a FAKE parse runner so isolate success / timeout / throw are
// deterministic without spawning a real isolate. Bookmark throttle is driven by
// an injected fake clock.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/core/fb2/fb2_parser.dart';
import 'package:read_log/core/fb2/synthetic_pages.dart';
import 'package:read_log/core/theme/reading_theme.dart';
import 'package:read_log/core/utils/failures.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/features/reader/data/fb2_parse_runner.dart';
import 'package:read_log/features/reader/domain/reader_book.dart';
import 'package:read_log/features/reader/domain/reader_controls_config.dart';
import 'package:read_log/features/reader/domain/reader_page_change.dart';
import 'package:read_log/features/reader/domain/reader_settings.dart';
import 'package:read_log/features/reader/presentation/cubit/reader_cubit.dart';

import '../../../../helpers/fb2_fixtures.dart';
import '../../../../helpers/mocks.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  late MockReaderRepository repo;
  late MockReaderSettingsStore settingsStore;
  late MockBookRepository bookRepo;
  late StreamController<ReaderSettings> settingsCtrl;

  const book = ReaderBook(
    id: 7,
    title: 'War and Peace',
    author: 'Leo Tolstoy',
    filePath: 'war.fb2',
    totalChars: 90000,
    bookmarkOffset: 0,
  );

  // A document parsed once from the canonical fixture (a plain value).
  final document = Fb2Parser.parseString(fb2WarAndPeace());
  final bytes = Uint8List.fromList(const [1, 2, 3]);

  setUp(() {
    repo = MockReaderRepository();
    settingsStore = MockReaderSettingsStore();
    bookRepo = MockBookRepository();
    settingsCtrl = StreamController<ReaderSettings>.broadcast();

    when(() => repo.getReaderBook(any())).thenAnswer((_) async => book);
    when(() => repo.readBookBytes(any())).thenAnswer((_) async => bytes);
    when(() => repo.saveBookmark(any(), any())).thenAnswer((_) async {});
    when(() => repo.saveConfirmedOffset(any(), any())).thenAnswer((_) async {});
    when(() => bookRepo.updateCurrentPage(any(), any(), now: any(named: 'now')))
        .thenAnswer((_) async => const Result.success(0));
    when(() => settingsStore.effectiveFor(any()))
        .thenAnswer((_) async => ReaderSettings.defaults);
    when(() => settingsStore.watchEffectiveFor(any()))
        .thenAnswer((_) => settingsCtrl.stream);
    when(() => settingsStore.saveForBook(any(), any()))
        .thenAnswer((_) async {});
    when(() => settingsStore.saveGlobal(any())).thenAnswer((_) async {});
  });

  tearDown(() async {
    await settingsCtrl.close();
  });

  /// A fake parse runner that resolves with [document] after a microtask tick
  /// (so the cubit's Loading state is observable before Loaded).
  Future<Fb2Document> okRunner(Uint8List b, {required Duration timeout}) =>
      Future<Fb2Document>.delayed(Duration.zero, () => document);

  ReaderCubit build({
    Fb2ParseRunner? parseRunner,
    DateTime Function()? clock,
    Duration bookmarkThrottle = const Duration(seconds: 3),
    MockReaderControlsStore? controlsStore,
  }) =>
      ReaderCubit(
        repository: repo,
        settingsStore: settingsStore,
        controlsStore: controlsStore ?? stubbedControlsStore(),
        bookRepository: bookRepo,
        bookmarksRepository: stubbedBookmarksRepository(),
        parseRunner: parseRunner ?? okRunner,
        clock: clock ?? () => DateTime(2026, 6, 5, 9),
        bookmarkThrottle: bookmarkThrottle,
      );

  group('ReaderCubit load (TC-R6-CUBIT-001/007/008/009)', () {
    test(
        'TC-R6-CUBIT-001: lazy/isolate load → Loading then Loaded(document); '
        'parse ran off the UI thread (the seam, not inline)', () async {
      var seamInvoked = false;
      Future<Fb2Document> seam(Uint8List b, {required Duration timeout}) async {
        seamInvoked = true;
        return document;
      }

      final cubit = build(parseRunner: seam);
      expect(cubit.state, isA<ReaderLoading>());
      await cubit.open(7);

      expect(seamInvoked, isTrue, reason: 'parse must go through the seam');
      final state = cubit.state as ReaderLoaded;
      expect(state.document, document);
      expect(state.book.title, 'War and Peace');
      await cubit.close();
    });

    test('TC-R6-CUBIT-007: isolate timeout → typed parse error (no hang/crash)',
        () async {
      Future<Fb2Document> timeoutRunner(
        Uint8List b, {
        required Duration timeout,
      }) =>
          Future<Fb2Document>.error(TimeoutException('parse', timeout));

      final cubit = build(parseRunner: timeoutRunner);
      await cubit.open(7);

      final state = cubit.state as ReaderError;
      expect(state.kind, ReaderErrorKind.parseFailed);
      expect(state.message, isNotEmpty);
      expect(state.message.contains('<'), isFalse, reason: 'no raw XML');
      await cubit.close();
    });

    test('TC-R6-CUBIT-008: parse failure (Fb2ParseException) → error state',
        () async {
      Future<Fb2Document> throwRunner(
        Uint8List b, {
        required Duration timeout,
      }) =>
          Future<Fb2Document>.error(
            const Fb2ParseException('This file is not a valid FB2 book.'),
          );

      final cubit = build(parseRunner: throwRunner);
      await cubit.open(7);

      final state = cubit.state as ReaderError;
      expect(state.kind, ReaderErrorKind.parseFailed);
      expect(state.message, 'This file is not a valid FB2 book.');
      await cubit.close();
    });

    test('TC-R6-CUBIT-009: missing file → typed missing-file error', () async {
      when(() => repo.readBookBytes(any()))
          .thenThrow(BookFileMissingFailure.forPath('war.fb2'));

      final cubit = build();
      await cubit.open(7);

      final state = cubit.state as ReaderError;
      expect(state.kind, ReaderErrorKind.missingFile);
      expect(state.message, isNotEmpty);
      await cubit.close();
    });

    test('deleted book row → parse-failed error (book gone)', () async {
      when(() => repo.getReaderBook(any())).thenAnswer((_) async => null);
      final cubit = build();
      await cubit.open(7);
      expect((cubit.state as ReaderError).kind, ReaderErrorKind.parseFailed);
      await cubit.close();
    });

    // H-2 (AC-PARSE-ROBUST): an over-cap file is rejected with a typed
    // ReaderError BEFORE the parse seam is invoked (no hang/OOM on open).
    test('H-2: over-cap file → typed reader error, parse seam never called',
        () async {
      when(() => repo.readBookBytes(any()))
          .thenAnswer((_) async => Uint8List(kMaxFb2Bytes + 1));
      var seamCalled = false;
      Future<Fb2Document> seam(Uint8List b, {required Duration timeout}) async {
        seamCalled = true;
        return document;
      }

      final cubit = build(parseRunner: seam);
      await cubit.open(7);

      final state = cubit.state as ReaderError;
      expect(state.kind, ReaderErrorKind.parseFailed);
      expect(state.message, isNotEmpty);
      expect(state.message.contains('<'), isFalse, reason: 'no raw XML');
      expect(seamCalled, isFalse, reason: 'over-cap file must not be parsed');
      await cubit.close();
    });
  });

  group('ReaderCubit scroll → page + TOC jump (TC-R6-CUBIT-002/003)', () {
    test(
        'TC-R6-CUBIT-002: onScrollOffset(4500) → currentPage == '
        'pageForOffset(4500) == 1', () async {
      final cubit = build();
      await cubit.open(7);

      cubit.onScrollOffset(4500);
      final state = cubit.state as ReaderLoaded;
      expect(
        state.currentPage,
        SyntheticPages.pageForOffset(4500, totalChars: 90000),
      );
      expect(state.currentPage, 1); // floor(4500 / 2285) == 1
      expect(cubit.currentCharOffset, 4500);
      await cubit.close();
    });

    test(
        'TC-R6-CUBIT-003: jump emits a JUMP page-change (feeds r7 bookmark, '
        'not confirmed progress); scroll emits a non-jump', () async {
      final cubit = build();
      await cubit.open(7);

      final events = <ReaderPageChange>[];
      final sub = cubit.pageChanges.listen(events.add);

      cubit.onScrollOffset(3000); // normal scroll → isJump false
      final tocEntry = cubit.state is ReaderLoaded
          ? (cubit.state as ReaderLoaded).document.toc.last
          : throw StateError('not loaded');
      cubit.jumpToOffset(tocEntry.charOffset); // TOC jump → isJump true
      await Future<void>.delayed(Duration.zero);

      expect(events.length, 2);
      expect(events[0].isJump, isFalse);
      expect(events[0].charOffset, 3000);
      expect(events[1].isJump, isTrue);
      expect(events[1].charOffset, tocEntry.charOffset);

      await sub.cancel();
      await cubit.close();
    });
  });

  group('ReaderCubit settings live + persist (TC-R6-CUBIT-004/005)', () {
    test(
        'TC-R6-CUBIT-004: setFontSizeStep/setFontFamily/setPalette apply '
        'immediately and persist the per-book override', () async {
      final cubit = build();
      await cubit.open(7);

      await cubit.setFontSizeStep(ReadingFontSizeStep.xl);
      expect(
        (cubit.state as ReaderLoaded).settings.fontSizeStep,
        ReadingFontSizeStep.xl,
      );
      await cubit.setFontFamily(ReadingFontFamily.sans);
      expect(
        (cubit.state as ReaderLoaded).settings.fontFamily,
        ReadingFontFamily.sans,
      );
      await cubit.setPalette(ReadingPalette.night);
      expect(
        (cubit.state as ReaderLoaded).settings.palette,
        ReadingPalette.night,
      );

      // Each mutation wrote the PER-BOOK override (verified via the store).
      verify(() => settingsStore.saveForBook(7, any())).called(3);
      verifyNever(() => settingsStore.saveGlobal(any()));
      await cubit.close();
    });

    test(
        'reader-display-2: setFontWeight/setLineSpacing apply immediately and '
        'persist the per-book override', () async {
      final cubit = build();
      await cubit.open(7);

      await cubit.setFontWeight(ReadingFontWeight.semibold);
      expect(
        (cubit.state as ReaderLoaded).settings.fontWeight,
        ReadingFontWeight.semibold,
      );
      await cubit.setLineSpacing(ReadingLineSpacing.loose);
      expect(
        (cubit.state as ReaderLoaded).settings.lineSpacing,
        ReadingLineSpacing.loose,
      );

      // Each mutation wrote the PER-BOOK override; neither wrote the global row.
      verify(() => settingsStore.saveForBook(7, any())).called(2);
      verifyNever(() => settingsStore.saveGlobal(any()));
      await cubit.close();
    });

    test(
        'reader-display-2: re-setting the same weight/spacing is a no-op (no '
        'redundant persist)', () async {
      final cubit = build();
      await cubit.open(7); // defaults: regular / normal

      // The defaults are already regular/normal, so these are no-ops.
      await cubit.setFontWeight(ReadingFontWeight.regular);
      await cubit.setLineSpacing(ReadingLineSpacing.normal);
      verifyNever(() => settingsStore.saveForBook(any(), any()));
      await cubit.close();
    });

    test(
        'TC-R6-CUBIT-005: "use as default" writes the GLOBAL row; the watch '
        'stream applies a live external change', () async {
      final cubit = build();
      await cubit.open(7);

      await cubit.saveAsGlobalDefault();
      verify(() => settingsStore.saveGlobal(any())).called(1);

      // An external write (e.g. from another screen) re-emits live.
      const updated = ReaderSettings(
        palette: ReadingPalette.sepia,
        dayPalette: ReadingPalette.sepia,
        fontFamily: ReadingFontFamily.sans,
        fontSizeStep: ReadingFontSizeStep.lg,
        orientation: ReaderOrientation.landscape,
      );
      settingsCtrl.add(updated);
      await Future<void>.delayed(Duration.zero);
      expect((cubit.state as ReaderLoaded).settings, updated);
      await cubit.close();
    });

    test('day/night toggle remembers the day palette', () async {
      final cubit = build();
      await cubit.open(7); // defaults: paper
      await cubit.toggleDayNight(); // → night, remembers paper
      expect(
        (cubit.state as ReaderLoaded).settings.palette,
        ReadingPalette.night,
      );
      await cubit.toggleDayNight(); // → back to paper
      expect(
        (cubit.state as ReaderLoaded).settings.palette,
        ReadingPalette.paper,
      );
      await cubit.close();
    });
  });

  group('ReaderCubit overlay (TC-R6-CUBIT-006)', () {
    test(
        'TC-R6-CUBIT-006: toggleOverlay flips visibility; idempotent re-toggle',
        () async {
      final cubit = build();
      await cubit.open(7);
      expect((cubit.state as ReaderLoaded).overlayVisible, isFalse);
      cubit.toggleOverlay();
      expect((cubit.state as ReaderLoaded).overlayVisible, isTrue);
      cubit.toggleOverlay();
      expect((cubit.state as ReaderLoaded).overlayVisible, isFalse);
      await cubit.close();
    });
  });

  group('ReaderCubit bookmark restore + throttled persist (fake clock)', () {
    test('bookmark restored on open as the current offset/page', () async {
      when(() => repo.getReaderBook(any())).thenAnswer(
        (_) async => const ReaderBook(
          id: 7,
          title: 'War and Peace',
          author: 'Leo Tolstoy',
          filePath: 'war.fb2',
          totalChars: 90000,
          bookmarkOffset: 6000,
        ),
      );
      final cubit = build();
      await cubit.open(7);
      final state = cubit.state as ReaderLoaded;
      expect(state.currentCharOffset, 6000);
      expect(
        state.currentPage,
        SyntheticPages.pageForOffset(6000, totalChars: 90000),
      );
      await cubit.close();
    });

    test(
        'throttled persist: within the window no write; after the window one '
        'write; jump forces an immediate write', () async {
      var now = DateTime(2026, 6, 5, 9, 0, 0);
      final cubit =
          build(clock: () => now, bookmarkThrottle: const Duration(seconds: 3));
      await cubit.open(7);

      // Two scrolls within the throttle window → no persist yet (the first
      // scroll happens immediately after open, well under 3s).
      cubit.onScrollOffset(100);
      cubit.onScrollOffset(200);
      verifyNever(() => repo.saveBookmark(any(), any()));

      // Advance the clock past the throttle → next scroll persists once.
      now = now.add(const Duration(seconds: 4));
      cubit.onScrollOffset(300);
      verify(() => repo.saveBookmark(7, 300)).called(1);

      // A TOC jump forces an immediate persist regardless of throttle.
      cubit.jumpToOffset(9000);
      verify(() => repo.saveBookmark(7, 9000)).called(1);
      await cubit.close();
    });

    test(
        'notifyExit/flushBookmark forces a final persist at the current offset',
        () async {
      final cubit = build();
      await cubit.open(7);
      cubit.onScrollOffset(1234);
      await cubit.notifyExit();
      verify(() => repo.saveBookmark(7, 1234)).called(1);
      await cubit.close();
    });
  });

  group('ReaderCubit exit-commit (TC-R7-EXIT-001..007 + C3 tail)', () {
    // pageSize 2285; book totalChars 90000 ⇒ 40 synthetic pages.
    // A dwell-read advances the fake clock past T (1.5s) on each page so the
    // tracker confirms the scrolled position.
    const t = 1600; // ms ≥ dwell floor

    /// Dwell-reads up to char offset [target] in [steps] equal scroll steps,
    /// advancing [nowRef] by [t] ms per step so each page is confirmed.
    Future<void> dwellReadTo(
      ReaderCubit cubit,
      _Now nowRef,
      int target, {
      int steps = 1,
    }) async {
      for (var i = 1; i <= steps; i++) {
        cubit.onScrollOffset((target * i) ~/ steps);
        nowRef.advance(const Duration(milliseconds: t));
      }
    }

    test(
        'TC-R7-EXIT-001: bookmark == confirmed → silent commit at confirmed; '
        'updateCurrentPage called once; no dialog', () async {
      final now = _Now(DateTime(2026, 6, 5, 9));
      final cubit = build(clock: now.call);
      await cubit.open(7);

      // Dwell-read to offset 4500 (page 1) in one step, then settle.
      await dwellReadTo(cubit, now, 4500);
      await cubit.prepareExit(); // settles the final dwell

      expect(cubit.confirmedPage, 1);
      expect(cubit.bookmarkPage, 1);
      expect(cubit.exitNeedsDialog, isFalse, reason: 'not ahead → no dialog');

      await cubit.commitOnExit(save: false);
      // page for offset 4500 == 1.
      verify(() => bookRepo.updateCurrentPage(7, 1, now: any(named: 'now')))
          .called(1);
      await cubit.close();
    });

    test('TC-R7-EXIT-002: skimmed ahead → exitNeedsDialog true', () async {
      final now = _Now(DateTime(2026, 6, 5, 9));
      final cubit = build(clock: now.call);
      await cubit.open(7);

      // Dwell-read to page ~1 (confirmed), then SKIM ahead to page ~6
      // (dwell < T) and stop.
      await dwellReadTo(cubit, now, 4500); // confirmed → page 1
      cubit.onScrollOffset(15000); // skim ahead (page 6)
      now.advance(const Duration(milliseconds: 200)); // < T
      await cubit.prepareExit();

      expect(cubit.confirmedPage, 1);
      expect(cubit.bookmarkPage, 6);
      expect(cubit.exitNeedsDialog, isTrue);
      await cubit.close();
    });

    test('TC-R7-EXIT-003: Keep branch commits confirmed (page 1)', () async {
      final now = _Now(DateTime(2026, 6, 5, 9));
      final cubit = build(clock: now.call);
      await cubit.open(7);
      await dwellReadTo(cubit, now, 4500);
      cubit.onScrollOffset(15000);
      now.advance(const Duration(milliseconds: 200));
      await cubit.prepareExit();

      await cubit.commitOnExit(save: false); // Keep
      verify(() => bookRepo.updateCurrentPage(7, 1, now: any(named: 'now')))
          .called(1);
      await cubit.close();
    });

    test('TC-R7-EXIT-004: Save branch commits the bookmark (page 6)', () async {
      final now = _Now(DateTime(2026, 6, 5, 9));
      final cubit = build(clock: now.call);
      await cubit.open(7);
      await dwellReadTo(cubit, now, 4500);
      cubit.onScrollOffset(15000); // bookmark page 6
      now.advance(const Duration(milliseconds: 200));
      await cubit.prepareExit();

      await cubit.commitOnExit(save: true); // Save the further page
      verify(() => bookRepo.updateCurrentPage(7, 6, now: any(named: 'now')))
          .called(1);
      // and the confirmed offset persisted reflects the SAVED (bookmark) offset.
      verify(() => repo.saveConfirmedOffset(7, 15000)).called(1);
      await cubit.close();
    });

    test('TC-R7-EXIT-005: commit runs exactly once (back + background race)',
        () async {
      final now = _Now(DateTime(2026, 6, 5, 9));
      final cubit = build(clock: now.call);
      await cubit.open(7);
      await dwellReadTo(cubit, now, 4500);

      await cubit.commitOnExit(save: false);
      await cubit.commitOnExit(save: false); // second call → no-op
      await cubit.notifyExit(from: ReaderExitTrigger.background); // also no-op
      verify(
        () => bookRepo.updateCurrentPage(any(), any(), now: any(named: 'now')),
      ).called(1);
      await cubit.close();
    });

    test('TC-R7-EXIT-006: background commits confirmed via the same path',
        () async {
      final now = _Now(DateTime(2026, 6, 5, 9));
      final cubit = build(clock: now.call);
      await cubit.open(7);
      await dwellReadTo(cubit, now, 4500);

      await cubit.notifyExit(from: ReaderExitTrigger.background);
      verify(() => bookRepo.updateCurrentPage(7, 1, now: any(named: 'now')))
          .called(1);
      await cubit.close();
    });

    test(
        'TC-R7-EXIT-007: a commit failure is returned typed; no throw (reader '
        'still exits)', () async {
      when(
        () => bookRepo.updateCurrentPage(any(), any(), now: any(named: 'now')),
      ).thenAnswer(
        (_) async => const Result.failure(DatabaseFailure('boom')),
      );
      final now = _Now(DateTime(2026, 6, 5, 9));
      final cubit = build(clock: now.call);
      await cubit.open(7);
      await dwellReadTo(cubit, now, 4500);
      await cubit.prepareExit();

      final result = await cubit.commitOnExit(save: false);
      expect(result, isNotNull);
      expect(result!.isFailure, isTrue);
      expect(result.failureOrNull, isA<DatabaseFailure>());
      await cubit.close();
    });

    test(
        'C3 tail rule: confirmed offset reaching totalChars commits totalPages '
        '(finishedAt sets)', () async {
      final now = _Now(DateTime(2026, 6, 5, 9));
      final cubit = build(clock: now.call);
      await cubit.open(7); // totalChars 90000 ⇒ totalPages 40

      // Dwell-read to the exact end of the book (offset == totalChars).
      await dwellReadTo(cubit, now, 90000);
      await cubit.prepareExit();

      await cubit.commitOnExit(save: false);
      // Tail rule: commit totalPages (40), not pageForOffset(90000) (== 39).
      verify(() => bookRepo.updateCurrentPage(7, 40, now: any(named: 'now')))
          .called(1);
      await cubit.close();
    });
  });

  group('ReaderCubit interface-only deps (TC-R6-CUBIT-010)', () {
    test(
        'constructor takes repository + settings-store + controls-store '
        'INTERFACES only', () {
      // Compile-time guarantee: the mocks implement the domain interfaces, no
      // Drift/transport type is required to build the cubit (AC-R19 + ADR-A2 +
      // ADR-C3 — the bookmarks repo is a third interface seam).
      final cubit = ReaderCubit(
        repository: MockReaderRepository(),
        settingsStore: MockReaderSettingsStore(),
        controlsStore: MockReaderControlsStore(),
        bookRepository: MockBookRepository(),
        bookmarksRepository: MockBookmarksRepository(),
      );
      expect(cubit, isA<ReaderCubit>());
      cubit.close();
    });
  });

  // ===========================================================================
  // Task 2 — jump / TOC / go-to-page never confirm; jumpRequests stream; the
  // R-C bare-open dialog guard (AC-2B/2D/2E + R-B/R-C).
  // ===========================================================================
  group('Task 2 jump/TOC/go-to (TC-NAV-JUMP/TOC/NODIALOG)', () {
    test(
        'TC-NAV-JUMP-001: jumpToOffset / goToPage move the bookmark but NEVER '
        'confirm — even after a long dwell + settle; a forward jump arms the '
        'dialog but Keep still commits the confirmed page (0)', () async {
      final now = _Now(DateTime(2026, 6, 5, 9));
      final cubit = build(clock: now.call);
      await cubit.open(7); // 90000 chars → 40 pages

      cubit.jumpToOffset(60000); // page 26
      now.advance(const Duration(seconds: 5)); // long dwell on the landing
      cubit.goToPage(35); // page 35 (a second navigation)
      now.advance(const Duration(seconds: 5));
      await cubit.prepareExit();

      // A jump landing is navigation: confirmed never moved despite the dwell.
      expect(cubit.confirmedOffset, 0);
      expect(cubit.confirmedPage, 0);
      // The bookmark followed the last jump (page 35's start offset).
      expect(cubit.bookmarkOffset, SyntheticPages.offsetForPage(35));
      // BUG D part 1: a deliberate forward jump past confirmed arms the dialog —
      // the user skimmed ahead (page 35 > confirmed page 0). The UI offers
      // Save/Keep rather than silently counting the jumped span.
      expect(cubit.exitNeedsDialog, isTrue);

      // Keep (the default) commits the CONFIRMED page (0) — never the jumped 35.
      await cubit.commitOnExit(save: false);
      verify(() => bookRepo.updateCurrentPage(7, 0, now: any(named: 'now')))
          .called(1);
      verifyNever(
        () => bookRepo.updateCurrentPage(7, 35, now: any(named: 'now')),
      );
      await cubit.close();
    });

    test(
        'TC-NAV-JUMP-002: jumpRequests emits each jump offset in order; is '
        'broadcast; closes cleanly with no late event', () async {
      final cubit = build();
      await cubit.open(7);
      final toc = (cubit.state as ReaderLoaded).document.toc;

      final seen = <int>[];
      final sub = cubit.jumpRequests.listen(seen.add);
      // Broadcast: a second listen must not throw "already listened".
      final seen2 = <int>[];
      final sub2 = cubit.jumpRequests.listen(seen2.add);

      cubit.jumpToOffset(9000);
      cubit.jumpToOffset(toc.last.charOffset);
      await Future<void>.delayed(Duration.zero);

      expect(seen, [9000, toc.last.charOffset]);
      expect(seen2, [9000, toc.last.charOffset]); // both saw it (broadcast)

      await sub.cancel();
      await sub2.cancel();
      // close() completes without error; no late event is delivered.
      await cubit.close();
    });

    test('TC-NAV-TOC-001: a TOC tap emits a jump request + an isJump change',
        () async {
      final cubit = build();
      await cubit.open(7);
      final toc = (cubit.state as ReaderLoaded).document.toc;

      final jumps = <int>[];
      final changes = <ReaderPageChange>[];
      final js = cubit.jumpRequests.listen(jumps.add);
      final cs = cubit.pageChanges.listen(changes.add);

      cubit.jumpToOffset(toc.last.charOffset);
      await Future<void>.delayed(Duration.zero);

      expect(jumps, [toc.last.charOffset]);
      expect(changes.last.isJump, isTrue);
      expect(changes.last.charOffset, toc.last.charOffset);
      expect(cubit.confirmedOffset, 0); // a jump never confirms

      await js.cancel();
      await cs.cancel();
      await cubit.close();
    });

    test(
        'TC-NAV-NODIALOG-003 (R-C / BUG D part 1): a real user advance PAST the '
        'seed arms the dialog — by scroll OR by a deliberate forward jump — but '
        'the seeded restore alone never does', () async {
      // Seeded bookmark > confirmed at open (a normal deep resume).
      const seededBook = ReaderBook(
        id: 7,
        title: 'War and Peace',
        author: 'Leo Tolstoy',
        filePath: 'war.fb2',
        totalChars: 90000,
        bookmarkOffset: 30000, // page 13
        confirmedOffset: 7500, // page 3
      );
      when(() => repo.getReaderBook(any())).thenAnswer((_) async => seededBook);

      // (1) No events → no dialog (the seeded bookmark>confirmed must not nag —
      // AC-2E: the programmatic restore lands the bookmark back AT the seed).
      final now1 = _Now(DateTime(2026, 6, 5, 9));
      final c1 = build(clock: now1.call);
      await c1.open(7);
      await c1.prepareExit();
      expect(
        c1.exitNeedsDialog,
        isFalse,
        reason: 'a bare open with a deep resume must not request the dialog',
      );
      await c1.close();

      // (2) A deliberate forward JUMP PAST the seed (page 19 > seeded page 13) is
      // a real user navigation that skimmed ahead → the dialog DOES arm now
      // (BUG D part 1 — a forward jump was previously silently counted/ignored).
      final now2 = _Now(DateTime(2026, 6, 5, 9));
      final c2 = build(clock: now2.call);
      await c2.open(7);
      c2.jumpToOffset(45000); // page 19 — a forward jump past the seed (p13)
      now2.advance(const Duration(seconds: 5));
      await c2.prepareExit();
      expect(
        c2.exitNeedsDialog,
        isTrue,
        reason: 'a deliberate forward jump past the seed is a real skim-ahead',
      );
      // Keep still commits the confirmed page (3), never the jumped page 19.
      await c2.commitOnExit(save: false);
      verify(() => bookRepo.updateCurrentPage(7, 3, now: any(named: 'now')))
          .called(1);
      await c2.close();

      // (3) A non-jump scroll above the seed → dialog DOES arm.
      final now3 = _Now(DateTime(2026, 6, 5, 9));
      final c3 = build(clock: now3.call);
      await c3.open(7);
      c3.onScrollOffset(40000); // page 17 — a real scroll above the seed
      now3.advance(const Duration(milliseconds: 200)); // peek (no confirm)
      await c3.prepareExit();
      expect(
        c3.exitNeedsDialog,
        isTrue,
        reason: 'a non-jump scroll above the seed also arms',
      );
      await c3.close();

      // (4) A jump that lands BELOW the seed (a backward navigation / the
      // restore-to-seed itself) does NOT arm — only a forward advance past the
      // seed does (AC-2E preserved).
      final now4 = _Now(DateTime(2026, 6, 5, 9));
      final c4 = build(clock: now4.call);
      await c4.open(7);
      c4.jumpToOffset(15000); // page 6 — below the seeded page 13
      now4.advance(const Duration(seconds: 5));
      await c4.prepareExit();
      expect(
        c4.exitNeedsDialog,
        isFalse,
        reason: 'a jump to at/below the seed is not a forward skim-ahead',
      );
      await c4.close();
    });
  });

  // ===========================================================================
  // Task 5 — jump to page (settings "Go to page"). goToPage clamps, jumps
  // (never confirms), emits a jumpRequest; the last page must NOT auto-finish
  // (AC-5 / TC-GOTO-001/002/003).
  // ===========================================================================
  group('Task 5 go-to-page (TC-GOTO)', () {
    test(
        'TC-GOTO-001: a valid page emits a jumpRequest + an isJump change; '
        'never advances confirmed', () async {
      final now = _Now(DateTime(2026, 6, 5, 9));
      final cubit = build(clock: now.call);
      await cubit.open(7); // 90000 chars → 40 pages

      final jumps = <int>[];
      final changes = <ReaderPageChange>[];
      final js = cubit.jumpRequests.listen(jumps.add);
      final cs = cubit.pageChanges.listen(changes.add);

      cubit.goToPage(9); // 0-based page 9 == display "page 10"
      await Future<void>.delayed(Duration.zero);

      expect(jumps, [SyntheticPages.offsetForPage(9)]);
      expect(SyntheticPages.offsetForPage(9), 20565); // 9 * 2285
      expect(changes.last.isJump, isTrue);
      expect(changes.last.page, 9);
      expect(cubit.currentPage, 9);
      expect(cubit.confirmedOffset, 0); // a jump never confirms

      // A long dwell + exit still commits the CONFIRMED page (0), not the jump.
      now.advance(const Duration(seconds: 5));
      await cubit.prepareExit();
      expect(cubit.confirmedPage, 0);

      await js.cancel();
      await cs.cancel();
      await cubit.close();
    });

    test('TC-GOTO-002: out-of-range pages clamp to [0, totalPages-1]; no crash',
        () async {
      final cubit = build();
      await cubit.open(7); // 40 pages → max 0-based index 39

      final changes = <ReaderPageChange>[];
      final cs = cubit.pageChanges.listen(changes.add);

      cubit.goToPage(999); // → clamps to 39
      await Future<void>.delayed(Duration.zero);
      expect(changes.last.page, 39);
      expect(cubit.currentPage, 39);
      // A jump to the (clamped) last page never confirms → no C3 tail-finish.
      expect(cubit.confirmedOffset, 0);

      cubit.goToPage(-5); // → clamps to 0
      await Future<void>.delayed(Duration.zero);
      expect(changes.last.page, 0);
      expect(cubit.currentPage, 0);

      await cs.cancel();
      await cubit.close();
    });

    test(
        'TC-GOTO-DIALOG-001 (BUG D part 1): read+confirm ~page 3 then goToPage '
        'far ahead → exitNeedsDialog TRUE; Keep commits the CONFIRMED page (3), '
        'NOT the jumped page; confirmed never leapt across the gap', () async {
      final now = _Now(DateTime(2026, 6, 5, 9));
      final cubit = build(clock: now.call);
      await cubit.open(7); // 90000 chars → 40 pages

      // Contiguously dwell-read to page 3 (confirmed): step from the frontier so
      // each scroll is contiguous and confirms. The offsets land in each page's
      // band (pageSize 2285). The page-3 dwell is settled by the following event
      // (the jump), so confirmed reaches page 3 below.
      cubit.onScrollOffset(2285); // page 1
      now.advance(const Duration(milliseconds: 1600));
      cubit.onScrollOffset(4570); // page 2
      now.advance(const Duration(milliseconds: 1600));
      cubit.onScrollOffset(6855); // page 3
      now.advance(const Duration(milliseconds: 1600));

      // Go to page 30 (a deliberate forward jump PAST everything read so far).
      // This settles the page-3 dwell (confirming page 3) then jumps away.
      cubit.goToPage(30);
      now.advance(const Duration(seconds: 5)); // long dwell at the landing
      await cubit.prepareExit();

      // The deliberate forward jump is a real user interaction that skimmed
      // ahead → the Save/Keep dialog MUST be offered (BUG D part 1).
      expect(
        cubit.exitNeedsDialog,
        isTrue,
        reason: 'a deliberate forward jump past read content arms the dialog',
      );
      expect(
        cubit.confirmedPage,
        3,
        reason: 'confirmed is the contiguously-read page 3; the jump never '
            'confirms across the gap',
      );
      expect(cubit.bookmarkPage, 30);

      // Default Keep commits the CONFIRMED page (3) — the jumped span is NOT
      // counted as read.
      await cubit.commitOnExit(save: false);
      verify(() => bookRepo.updateCurrentPage(7, 3, now: any(named: 'now')))
          .called(1);
      verifyNever(
        () => bookRepo.updateCurrentPage(7, 30, now: any(named: 'now')),
      );
      await cubit.close();
    });

    test(
        'TC-GOTO-DIALOG-002 (BUG D part 1): a forward bookmark/highlight-style '
        'jumpToOffset past the seed arms the dialog too (Epic C parity)',
        () async {
      final now = _Now(DateTime(2026, 6, 5, 9));
      final cubit = build(clock: now.call);
      await cubit.open(7); // fresh book (seed 0)

      // jumpToBookmark / jumpToHighlight both route through jumpToOffset — a
      // forward jump above the seed must arm the dialog identically.
      cubit.jumpToOffset(45000); // page 19
      now.advance(const Duration(seconds: 5));
      await cubit.prepareExit();

      expect(
        cubit.exitNeedsDialog,
        isTrue,
        reason:
            'a forward bookmark/highlight jump past the seed arms the dialog',
      );
      expect(cubit.confirmedPage, 0, reason: 'a jump never confirms');

      await cubit.commitOnExit(save: false); // Keep → confirmed 0
      verify(() => bookRepo.updateCurrentPage(7, 0, now: any(named: 'now')))
          .called(1);
      await cubit.close();
    });

    test(
        'TC-GOTO-003: jumping to the LAST page lands there but does NOT '
        'auto-finish (the jump is navigation, not a confirmed read)', () async {
      final now = _Now(DateTime(2026, 6, 5, 9));
      final cubit = build(clock: now.call);
      await cubit.open(7); // 40 pages

      // The settings sheet submits display "page 40" → goToPage(39).
      cubit.goToPage(39);
      await Future<void>.delayed(Duration.zero);
      expect(cubit.currentPage, 39);
      expect(cubit.confirmedOffset, 0);

      now.advance(const Duration(seconds: 5));
      await cubit.prepareExit();
      await cubit.commitOnExit(save: false);

      // Commits the CONFIRMED page (0) — NEVER page 40 — so the book is not
      // flipped to finished by jumping to its last page.
      verify(() => bookRepo.updateCurrentPage(7, 0, now: any(named: 'now')))
          .called(1);
      verifyNever(
        () => bookRepo.updateCurrentPage(7, 40, now: any(named: 'now')),
      );
      await cubit.close();
    });
  });

  // ===========================================================================
  // Task 7 — forced orientation. setOrientation persists per book + applies
  // live (AC-7A / TC-ORIENT-CUBIT-001).
  // ===========================================================================
  group('Task 7 orientation (TC-ORIENT-CUBIT)', () {
    test('TC-ORIENT-CUBIT-001: setOrientation persists per book + applies live',
        () async {
      final cubit = build();
      await cubit.open(7);

      expect(
        (cubit.state as ReaderLoaded).settings.orientation,
        ReaderOrientation.auto,
      );

      await cubit.setOrientation(ReaderOrientation.landscape);
      expect(
        (cubit.state as ReaderLoaded).settings.orientation,
        ReaderOrientation.landscape,
      );
      verify(() => settingsStore.saveForBook(7, any())).called(1);
      await cubit.close();
    });
  });

  // ===========================================================================
  // Epic A / A0c + A4 — global controls config on ReaderLoaded + brightness step.
  // ===========================================================================
  group('Epic A controls config + brightness (A0c/A4)', () {
    test('open() seeds ReaderLoaded.controls (default until the watch ticks)',
        () async {
      final controls = MockReaderControlsStore();
      when(() => controls.watch())
          .thenAnswer((_) => const Stream<ReaderControlsConfig>.empty());
      when(() => controls.save(any())).thenAnswer((_) async {});

      final cubit = build(controlsStore: controls);
      await cubit.open(7);
      final state = cubit.state as ReaderLoaded;
      // Default config seeded; brightness 1.0; separate from per-book settings.
      expect(state.controls, ReaderControlsConfig.defaults());
      expect(state.controls.brightness, 1.0);
      await cubit.close();
    });

    test('a controls watch emission re-emits the loaded state with new config',
        () async {
      final ctrl = StreamController<ReaderControlsConfig>.broadcast();
      final controls = MockReaderControlsStore();
      when(() => controls.watch()).thenAnswer((_) => ctrl.stream);
      when(() => controls.save(any())).thenAnswer((_) async {});

      final cubit = build(controlsStore: controls);
      await cubit.open(7);
      ctrl.add(ReaderControlsConfig.defaults().copyWith(brightness: 0.4));
      await Future<void>.delayed(Duration.zero);

      expect((cubit.state as ReaderLoaded).controls.brightness, 0.4);
      await cubit.close();
      await ctrl.close();
    });

    test('stepBrightnessDown saves a brightness one step lower (global)',
        () async {
      final ctrl = StreamController<ReaderControlsConfig>.broadcast();
      final controls = MockReaderControlsStore();
      when(() => controls.watch()).thenAnswer((_) => ctrl.stream);
      when(() => controls.save(any())).thenAnswer((_) async {});

      final cubit = build(controlsStore: controls);
      await cubit.open(7);
      ctrl.add(ReaderControlsConfig.defaults()); // brightness 1.0
      await Future<void>.delayed(Duration.zero);

      await cubit.stepBrightnessDown();
      final saved = verify(() => controls.save(captureAny())).captured.single
          as ReaderControlsConfig;
      expect(saved.brightness, 1.0 - ReaderCubit.kBrightnessStep);
      await cubit.close();
      await ctrl.close();
    });

    test('stepBrightnessDown clamps at the 0.15 floor (no write at the floor)',
        () async {
      final ctrl = StreamController<ReaderControlsConfig>.broadcast();
      final controls = MockReaderControlsStore();
      when(() => controls.watch()).thenAnswer((_) => ctrl.stream);
      when(() => controls.save(any())).thenAnswer((_) async {});

      final cubit = build(controlsStore: controls);
      await cubit.open(7);
      ctrl.add(ReaderControlsConfig.defaults().copyWith(brightness: 0.15));
      await Future<void>.delayed(Duration.zero);

      await cubit
          .stepBrightnessDown(); // already at floor → clamp → no-op write
      verifyNever(() => controls.save(any()));
      await cubit.close();
      await ctrl.close();
    });

    test('stepBrightnessUp clamps at the 1.0 ceiling (no write at the ceiling)',
        () async {
      final ctrl = StreamController<ReaderControlsConfig>.broadcast();
      final controls = MockReaderControlsStore();
      when(() => controls.watch()).thenAnswer((_) => ctrl.stream);
      when(() => controls.save(any())).thenAnswer((_) async {});

      final cubit = build(controlsStore: controls);
      await cubit.open(7);
      ctrl.add(ReaderControlsConfig.defaults()); // brightness 1.0 (max)
      await Future<void>.delayed(Duration.zero);

      await cubit.stepBrightnessUp();
      verifyNever(() => controls.save(any()));
      await cubit.close();
      await ctrl.close();
    });

    test('setBrightness writes the (clamped) value through the store',
        () async {
      final ctrl = StreamController<ReaderControlsConfig>.broadcast();
      final controls = MockReaderControlsStore();
      when(() => controls.watch()).thenAnswer((_) => ctrl.stream);
      when(() => controls.save(any())).thenAnswer((_) async {});

      final cubit = build(controlsStore: controls);
      await cubit.open(7);
      ctrl.add(ReaderControlsConfig.defaults());
      await Future<void>.delayed(Duration.zero);

      await cubit.setBrightness(0.0); // below the floor → clamps to 0.15
      final saved = verify(() => controls.save(captureAny())).captured.single
          as ReaderControlsConfig;
      expect(saved.brightness, ReaderControlsConfig.brightnessMin);
      await cubit.close();
      await ctrl.close();
    });
  });
}

/// A mutable fake clock: `call()` returns the current instant; [advance] moves
/// it forward so the cubit's dwell measurement is deterministic (no real timer).
class _Now {
  _Now(this._now);

  DateTime _now;

  DateTime call() => _now;

  void advance(Duration d) => _now = _now.add(d);
}
