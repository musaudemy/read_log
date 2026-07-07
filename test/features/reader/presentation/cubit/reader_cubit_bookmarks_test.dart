// ReaderCubit bookmarks + highlights wiring specs (Epic C / S1 —
// TC-C-CUBIT-001..011).
//
// Mocks the reader repository + settings/controls stores + the NEW bookmarks
// repository (interfaces only). The bookmark/highlight watch streams are driven
// by test-owned StreamControllers so live re-emits + re-subscription are
// deterministic. The bookmark-throttle clock is injected.
//
// THE central regression gate is TC-C-CUBIT-009 (AC-C7): no bookmark/highlight
// path may write Books.* / call updateCurrentPage / advance confirmed.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/core/fb2/fb2_parser.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/features/reader/domain/highlight.dart';
import 'package:read_log/features/reader/domain/reader_book.dart';
import 'package:read_log/features/reader/domain/reader_page_change.dart';
import 'package:read_log/features/reader/domain/reader_settings.dart';
import 'package:read_log/features/reader/domain/user_bookmark.dart';
import 'package:read_log/features/reader/presentation/cubit/reader_cubit.dart';

import '../../../../helpers/fb2_fixtures.dart';
import '../../../../helpers/mocks.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  late MockReaderRepository repo;
  late MockReaderSettingsStore settingsStore;
  late MockBookRepository bookRepo;
  late MockBookmarksRepository bookmarksRepo;
  late StreamController<List<UserBookmark>> bookmarksCtrl;
  late StreamController<List<Highlight>> highlightsCtrl;

  // 90000 chars → 40 pages; pageSize 2285 (offset 3000 → page index 1).
  const book = ReaderBook(
    id: 7,
    title: 'War and Peace',
    author: 'Leo Tolstoy',
    filePath: 'war.fb2',
    totalChars: 90000,
    bookmarkOffset: 0,
    confirmedOffset: 0,
  );

  final document = Fb2Parser.parseString(fb2WarAndPeace());
  final bytes = Uint8List.fromList(const [1, 2, 3]);

  UserBookmark bm(int id, int offset, {String title = 'mark', DateTime? at}) =>
      UserBookmark(
        id: id,
        bookId: 7,
        charOffset: offset,
        title: title,
        createdAt: at ?? DateTime(2026, 6, 12, 9),
      );

  Highlight hl(
    int id,
    int start,
    int end, {
    int colorId = 0,
    DateTime? at,
  }) =>
      Highlight(
        id: id,
        bookId: 7,
        startOffset: start,
        endOffset: end,
        colorId: colorId,
        snippet: 'snip',
        createdAt: at ?? DateTime(2026, 6, 12, 9),
      );

  setUp(() {
    repo = MockReaderRepository();
    settingsStore = MockReaderSettingsStore();
    bookRepo = MockBookRepository();
    bookmarksRepo = MockBookmarksRepository();
    bookmarksCtrl = StreamController<List<UserBookmark>>.broadcast();
    highlightsCtrl = StreamController<List<Highlight>>.broadcast();

    when(() => repo.getReaderBook(any())).thenAnswer((_) async => book);
    when(() => repo.readBookBytes(any())).thenAnswer((_) async => bytes);
    when(() => repo.saveBookmark(any(), any())).thenAnswer((_) async {});
    when(() => repo.saveConfirmedOffset(any(), any())).thenAnswer((_) async {});
    when(() => bookRepo.updateCurrentPage(any(), any(), now: any(named: 'now')))
        .thenAnswer((_) async => const Result.success(0));
    when(() => settingsStore.effectiveFor(any()))
        .thenAnswer((_) async => ReaderSettings.defaults);
    when(() => settingsStore.watchEffectiveFor(any()))
        .thenAnswer((_) => const Stream<ReaderSettings>.empty());

    when(() => bookmarksRepo.watchBookmarks(any()))
        .thenAnswer((_) => bookmarksCtrl.stream);
    when(() => bookmarksRepo.watchHighlights(any()))
        .thenAnswer((_) => highlightsCtrl.stream);
    when(() => bookmarksRepo.addBookmark(any(), any(), any(), any()))
        .thenAnswer((_) async {});
    when(
      () => bookmarksRepo.addHighlight(
        any(),
        any(),
        any(),
        any(),
        any(),
        any(),
      ),
    ).thenAnswer((_) async {});
    when(() => bookmarksRepo.deleteBookmark(any())).thenAnswer((_) async {});
    when(() => bookmarksRepo.deleteHighlight(any())).thenAnswer((_) async {});
  });

  tearDown(() async {
    await bookmarksCtrl.close();
    await highlightsCtrl.close();
  });

  Future<Fb2Document> okRunner(Uint8List b, {required Duration timeout}) =>
      Future<Fb2Document>.value(document);

  ReaderCubit build({DateTime Function()? clock}) => ReaderCubit(
        repository: repo,
        settingsStore: settingsStore,
        controlsStore: stubbedControlsStore(),
        bookRepository: bookRepo,
        bookmarksRepository: bookmarksRepo,
        parseRunner: okRunner,
        clock: clock ?? () => DateTime(2026, 6, 12, 9),
      );

  ReaderLoaded loaded(ReaderCubit c) => c.state as ReaderLoaded;

  group('open subscribes both watch streams (TC-C-CUBIT-001)', () {
    test('ReaderLoaded carries bookmarks + highlights, re-emitting live',
        () async {
      final cubit = build();
      await cubit.open(7);

      // First Loaded: empty lists (no watch tick yet).
      expect(loaded(cubit).bookmarks, isEmpty);
      expect(loaded(cubit).highlights, isEmpty);

      bookmarksCtrl.add([bm(1, 1500)]);
      await pumpEventQueue();
      expect(loaded(cubit).bookmarks, [bm(1, 1500)]);
      expect(loaded(cubit).highlights, isEmpty);

      highlightsCtrl.add([hl(1, 100, 140)]);
      await pumpEventQueue();
      expect(loaded(cubit).highlights, [hl(1, 100, 140)]);
      // The state stays Loaded across both re-emits.
      expect(cubit.state, isA<ReaderLoaded>());
      await cubit.close();
    });
  });

  group('create methods (TC-C-CUBIT-002/003/004/005)', () {
    test(
        'TC-C-CUBIT-002: bookmarkCurrentPage adds at the current offset, '
        '"Page N"', () async {
      final cubit = build();
      await cubit.open(7);
      // Scroll to offset 3000 → page index 1 → 1-based "Page 2".
      cubit.onScrollOffset(3000);
      expect(cubit.currentCharOffset, 3000);
      expect(cubit.currentPage, 1);

      await cubit.bookmarkCurrentPage();
      verify(() => bookmarksRepo.addBookmark(7, 3000, 'Page 2', any()))
          .called(1);
      await cubit.close();
    });

    test('TC-C-CUBIT-003: bookmarkSelection stores at the START, label=snippet',
        () async {
      final cubit = build();
      await cubit.open(7);

      await cubit.bookmarkSelection(2000, 'the quick brown fox jumps');
      verify(
        () => bookmarksRepo.addBookmark(
          7,
          2000,
          'the quick brown fox jumps',
          any(),
        ),
      ).called(1);
      // Never the page-N label.
      verifyNever(
        () => bookmarksRepo.addBookmark(
          any(),
          any(),
          any(that: startsWith('Page ')),
          any(),
        ),
      );
      await cubit.close();
    });

    test('TC-C-CUBIT-004: addHighlight persists the range + colorId + snippet',
        () async {
      final cubit = build();
      await cubit.open(7);

      await cubit.addHighlight(2000, 2050, 1, 'quick brown');
      verify(
        () => bookmarksRepo.addHighlight(
          7,
          2000,
          2050,
          1,
          'quick brown',
          any(),
        ),
      ).called(1);
      await cubit.close();
    });

    test('TC-C-CUBIT-005: a collapsed/empty selection is a no-op', () async {
      final cubit = build();
      await cubit.open(7);

      // Collapsed range (start == end) for both a selection bookmark + highlight.
      await cubit.bookmarkSelection(2000, '   '); // blank snippet
      await cubit.addHighlight(2000, 2000, 0, ''); // start == end

      verifyNever(() => bookmarksRepo.addBookmark(any(), any(), any(), any()));
      verifyNever(
        () => bookmarksRepo.addHighlight(
          any(),
          any(),
          any(),
          any(),
          any(),
          any(),
        ),
      );
      await cubit.close();
    });
  });

  group('delete + lastUsedColor (TC-C-CUBIT-006/007)', () {
    test('TC-C-CUBIT-006: deleteBookmark / deleteHighlight route to the repo',
        () async {
      final cubit = build();
      await cubit.open(7);

      await cubit.deleteBookmark(11);
      await cubit.deleteHighlight(22);
      verify(() => bookmarksRepo.deleteBookmark(11)).called(1);
      verify(() => bookmarksRepo.deleteHighlight(22)).called(1);
      await cubit.close();
    });

    test(
        'TC-C-CUBIT-007: lastUsedColorId derives from the most-recent highlight',
        () async {
      final cubit = build();
      await cubit.open(7);

      // (a) no highlight → default yellow (0).
      expect(cubit.lastUsedColorId, 0);

      // (b) two highlights; the later createdAt wins (NOT list order).
      highlightsCtrl.add([
        hl(1, 100, 140, colorId: 0, at: DateTime(2026, 6, 12, 9)),
        hl(2, 200, 240, colorId: 2, at: DateTime(2026, 6, 12, 10)),
      ]);
      await pumpEventQueue();
      expect(cubit.lastUsedColorId, 2);

      // Order independence: present them in the other order, same answer.
      highlightsCtrl.add([
        hl(2, 200, 240, colorId: 2, at: DateTime(2026, 6, 12, 10)),
        hl(1, 100, 140, colorId: 0, at: DateTime(2026, 6, 12, 9)),
      ]);
      await pumpEventQueue();
      expect(cubit.lastUsedColorId, 2);
      await cubit.close();
    });
  });

  group('jumps reuse jumpToOffset, never confirm (TC-C-CUBIT-008)', () {
    test('jumpToBookmark/jumpToHighlight are isJump, confirmed never rises',
        () async {
      final cubit = build();
      await cubit.open(7);
      expect(cubit.confirmedOffset, 0);

      final jumps = <int>[];
      final changes = <ReaderPageChange>[];
      final js = cubit.jumpRequests.listen(jumps.add);
      final cs = cubit.pageChanges.listen(changes.add);

      cubit.jumpToBookmark(bm(1, 6000)); // ahead
      cubit.jumpToBookmark(bm(2, 1000)); // behind
      cubit.jumpToHighlight(hl(1, 4500, 4600));
      await pumpEventQueue();

      expect(jumps, [6000, 1000, 4500]);
      // Each change is a jump (isJump:true) → never advances confirmed.
      expect(changes.every((c) => c.isJump), isTrue);
      expect(cubit.confirmedOffset, 0, reason: 'a jump never confirms');

      await js.cancel();
      await cs.cancel();
      await cubit.close();
    });
  });

  group('AC-C7 — bookmarks NEVER write Books.* (TC-C-CUBIT-009)', () {
    test(
        'the FULL bookmark/highlight surface never calls updateCurrentPage / '
        'advances confirmed', () async {
      // A book seeded with non-zero resume/progress offsets — exercising every
      // bookmark/highlight method must leave them inviolate.
      const seeded = ReaderBook(
        id: 7,
        title: 'War and Peace',
        author: 'Leo Tolstoy',
        filePath: 'war.fb2',
        totalChars: 90000,
        bookmarkOffset: 4200,
        confirmedOffset: 3000,
      );
      when(() => repo.getReaderBook(any())).thenAnswer((_) async => seeded);

      final cubit = build();
      await cubit.open(7);
      final confirmedBefore = cubit.confirmedOffset; // 3000 (seeded)

      // Exercise the ENTIRE surface.
      cubit.onScrollOffset(2000); // move the current offset (below confirmed)
      await cubit.bookmarkCurrentPage();
      await cubit.bookmarkSelection(2500, 'a snippet');
      await cubit.addHighlight(2600, 2700, 1, 'highlighted');
      await cubit.deleteBookmark(1);
      await cubit.deleteHighlight(2);
      cubit.jumpToBookmark(bm(9, 60000)); // jump AHEAD
      cubit.jumpToHighlight(hl(9, 70000, 70100));
      await pumpEventQueue();

      // updateCurrentPage was NEVER called by any of these (the only writer of
      // confirmed/bookmark offsets stays the scroll/exit-commit path).
      verifyNever(
        () => bookRepo.updateCurrentPage(
          any(),
          any(),
          now: any(named: 'now'),
        ),
      );
      // saveConfirmedOffset (the confirmed-offset writer) was never called.
      verifyNever(() => repo.saveConfirmedOffset(any(), any()));
      // Confirmed progress never rose from the ahead-jump.
      expect(cubit.confirmedOffset, confirmedBefore);
      await cubit.close();
    });
  });

  group('lifecycle (TC-C-CUBIT-010/011)', () {
    test('TC-C-CUBIT-010: close() cancels both subs (no late emit)', () async {
      final cubit = build();
      await cubit.open(7);
      await cubit.close();

      // Pushing after close must not throw / must not emit.
      bookmarksCtrl.add([bm(1, 100)]);
      highlightsCtrl.add([hl(1, 1, 2)]);
      await pumpEventQueue();
      // The (closed) cubit's state is terminal; no exception thrown above.
      expect(cubit.isClosed, isTrue);
    });

    test('TC-C-CUBIT-011: opening a SECOND book re-subscribes (no stale sub)',
        () async {
      final cubit = build();
      // Book A streams.
      final ctrlA = StreamController<List<UserBookmark>>.broadcast();
      final ctrlAh = StreamController<List<Highlight>>.broadcast();
      when(() => bookmarksRepo.watchBookmarks(1))
          .thenAnswer((_) => ctrlA.stream);
      when(() => bookmarksRepo.watchHighlights(1))
          .thenAnswer((_) => ctrlAh.stream);
      when(() => repo.getReaderBook(1)).thenAnswer((_) async => book);
      await cubit.open(1);

      // Book B streams.
      final ctrlB = StreamController<List<UserBookmark>>.broadcast();
      final ctrlBh = StreamController<List<Highlight>>.broadcast();
      when(() => bookmarksRepo.watchBookmarks(2))
          .thenAnswer((_) => ctrlB.stream);
      when(() => bookmarksRepo.watchHighlights(2))
          .thenAnswer((_) => ctrlBh.stream);
      when(() => repo.getReaderBook(2)).thenAnswer((_) async => book);
      await cubit.open(2);

      // A push on book A's stream AFTER the second open is ignored (the A sub
      // was cancelled); only book B's stream updates state.
      ctrlA.add([bm(99, 9000)]);
      await pumpEventQueue();
      expect(loaded(cubit).bookmarks, isEmpty);

      ctrlB.add([bm(5, 500)]);
      await pumpEventQueue();
      expect(loaded(cubit).bookmarks, [bm(5, 500)]);

      await ctrlA.close();
      await ctrlAh.close();
      await ctrlB.close();
      await ctrlBh.close();
      await cubit.close();
    });
  });
}
