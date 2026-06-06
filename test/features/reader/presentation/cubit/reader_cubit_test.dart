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
  }) =>
      ReaderCubit(
        repository: repo,
        settingsStore: settingsStore,
        bookRepository: bookRepo,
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
        'pageForOffset(4500) == 3', () async {
      final cubit = build();
      await cubit.open(7);

      cubit.onScrollOffset(4500);
      final state = cubit.state as ReaderLoaded;
      expect(
        state.currentPage,
        SyntheticPages.pageForOffset(4500, totalChars: 90000),
      );
      expect(state.currentPage, 3);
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
      cubit.jumpToToc(tocEntry); // TOC jump → isJump true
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
        orientationLock: true,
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
    // pageSize 1500; book totalChars 90000 ⇒ 60 synthetic pages.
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

      // Dwell-read to offset 4500 (page 3) in one step, then settle.
      await dwellReadTo(cubit, now, 4500);
      await cubit.prepareExit(); // settles the final dwell

      expect(cubit.confirmedPage, 3);
      expect(cubit.bookmarkPage, 3);
      expect(cubit.exitNeedsDialog, isFalse, reason: 'not ahead → no dialog');

      await cubit.commitOnExit(save: false);
      // page for offset 4500 == 3.
      verify(() => bookRepo.updateCurrentPage(7, 3, now: any(named: 'now')))
          .called(1);
      await cubit.close();
    });

    test('TC-R7-EXIT-002: skimmed ahead → exitNeedsDialog true', () async {
      final now = _Now(DateTime(2026, 6, 5, 9));
      final cubit = build(clock: now.call);
      await cubit.open(7);

      // Dwell-read to page ~3 (confirmed), then SKIM ahead to page ~10
      // (dwell < T) and stop.
      await dwellReadTo(cubit, now, 4500); // confirmed → page 3
      cubit.onScrollOffset(15000); // skim ahead (page 10)
      now.advance(const Duration(milliseconds: 200)); // < T
      await cubit.prepareExit();

      expect(cubit.confirmedPage, 3);
      expect(cubit.bookmarkPage, 10);
      expect(cubit.exitNeedsDialog, isTrue);
      await cubit.close();
    });

    test('TC-R7-EXIT-003: Keep branch commits confirmed (page 3)', () async {
      final now = _Now(DateTime(2026, 6, 5, 9));
      final cubit = build(clock: now.call);
      await cubit.open(7);
      await dwellReadTo(cubit, now, 4500);
      cubit.onScrollOffset(15000);
      now.advance(const Duration(milliseconds: 200));
      await cubit.prepareExit();

      await cubit.commitOnExit(save: false); // Keep
      verify(() => bookRepo.updateCurrentPage(7, 3, now: any(named: 'now')))
          .called(1);
      await cubit.close();
    });

    test('TC-R7-EXIT-004: Save branch commits the bookmark (page 10)',
        () async {
      final now = _Now(DateTime(2026, 6, 5, 9));
      final cubit = build(clock: now.call);
      await cubit.open(7);
      await dwellReadTo(cubit, now, 4500);
      cubit.onScrollOffset(15000); // bookmark page 10
      now.advance(const Duration(milliseconds: 200));
      await cubit.prepareExit();

      await cubit.commitOnExit(save: true); // Save the further page
      verify(() => bookRepo.updateCurrentPage(7, 10, now: any(named: 'now')))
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
      verify(() => bookRepo.updateCurrentPage(7, 3, now: any(named: 'now')))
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
      await cubit.open(7); // totalChars 90000 ⇒ totalPages 60

      // Dwell-read to the exact end of the book (offset == totalChars).
      await dwellReadTo(cubit, now, 90000);
      await cubit.prepareExit();

      await cubit.commitOnExit(save: false);
      // Tail rule: commit totalPages (60), not pageForOffset(90000) (== 59).
      verify(() => bookRepo.updateCurrentPage(7, 60, now: any(named: 'now')))
          .called(1);
      await cubit.close();
    });
  });

  group('ReaderCubit interface-only deps (TC-R6-CUBIT-010)', () {
    test('constructor takes repository + settings-store INTERFACES only', () {
      // Compile-time guarantee: the mocks implement the domain interfaces, no
      // Drift/transport type is required to build the cubit (AC-R19).
      final cubit = ReaderCubit(
        repository: MockReaderRepository(),
        settingsStore: MockReaderSettingsStore(),
        bookRepository: MockBookRepository(),
      );
      expect(cubit, isA<ReaderCubit>());
      cubit.close();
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
