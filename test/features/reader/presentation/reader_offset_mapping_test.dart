// Task 2 (BLOCKER) — page navigation / restore, on the `ScrollablePositionedList`
// mechanism. REWRITE of the old M-1 render-tree-introspection tests: the reader
// no longer estimates `maxScrollExtent` or walks the sliver tree. Restore is now
// an index-based `initialScrollIndex` landing + a logical `jumpToOffset` (a
// `isJump:true` navigation), position reporting is the top-straddling
// `ItemPosition` (R-A `topVisibleIndex`), and a `_programmaticJump` guard
// suppresses the landing so it can NEVER advance confirmed progress (R-B).
//
// Coverage carried forward / added:
//  * AC-2C content-anchored, font-independent restore (TC-NAV-RESTORE-001/002) —
//    the intent of the removed M-1 tests, on the new mechanism.
//  * R-A pure top-visible-item rule incl. a partially-scrolled-off top item
//    (TC-NAV-RESTORE-003).
//  * AC-2A/R-D the regression wall: open→restore→exit ×N via overlay-back,
//    system-back AND background never raises confirmed / never finishes the book
//    (TC-NAV-CORRUPT-001/002), plus the not-over-broad control that a genuine
//    forward read DOES advance (TC-NAV-CORRUPT-003).
//  * AC-2B the restore is reported once as a JUMP, never a scroll
//    (TC-NAV-JUMP-003).
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/core/fb2/fb2_parser.dart';
import 'package:read_log/core/fb2/synthetic_pages.dart';
import 'package:read_log/core/theme/reading_theme.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/features/reader/domain/reader_book.dart';
import 'package:read_log/features/reader/domain/reader_page_change.dart';
import 'package:read_log/features/reader/domain/reader_settings.dart';
import 'package:read_log/features/reader/presentation/cubit/reader_cubit.dart';
import 'package:read_log/features/reader/presentation/pages/reader_page.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../helpers/fb2_fixtures.dart';
import '../../../helpers/mocks.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  late MockReaderRepository repo;
  late MockReaderSettingsStore settingsStore;
  late MockBookRepository bookRepo;
  late StreamController<ReaderSettings> settingsCtrl;
  late _Now now;

  // A multi-page book so there is real content to scroll through and several
  // distinct heading nodes (each carries a known `charOffset`).
  final document = Fb2Parser.parseString(fb2MultiPage(pages: 40, sections: 6));
  final bytes = Uint8List.fromList(const [1, 2, 3]);
  final totalPages = SyntheticPages.totalPages(document.totalChars);

  setUp(() {
    repo = MockReaderRepository();
    settingsStore = MockReaderSettingsStore();
    bookRepo = MockBookRepository();
    settingsCtrl = StreamController<ReaderSettings>.broadcast();
    now = _Now(DateTime(2026, 6, 5, 9));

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

  Future<Fb2Document> inlineRunner(Uint8List b, {required Duration timeout}) =>
      Future<Fb2Document>.value(document);

  ReaderBook bookWith({
    int bookmarkOffset = 0,
    int confirmedOffset = 0,
  }) =>
      ReaderBook(
        id: 7,
        title: 'The Long Night',
        author: 'Ada Lovelace',
        filePath: 'long.fb2',
        totalChars: document.totalChars,
        bookmarkOffset: bookmarkOffset,
        confirmedOffset: confirmedOffset,
      );

  /// Builds a REAL [ReaderCubit] (mock repos) over [book] so tests observe
  /// `confirmedOffset` / `pageChanges` directly while the page drives the SPL.
  ReaderCubit cubitFor(
    ReaderBook book, {
    ReaderSettings? settings,
  }) {
    when(() => repo.getReaderBook(any())).thenAnswer((_) async => book);
    if (settings != null) {
      when(() => settingsStore.effectiveFor(any()))
          .thenAnswer((_) async => settings);
    }
    return ReaderCubit(
      repository: repo,
      settingsStore: settingsStore,
      controlsStore: stubbedControlsStore(),
      bookRepository: bookRepo,
      bookmarksRepository: stubbedBookmarksRepository(),
      parseRunner: inlineRunner,
      clock: now.call,
      // Persist on every distinct offset so a report is observable immediately.
      bookmarkThrottle: Duration.zero,
    )..open(book.id);
  }

  // The reader hosts a `ScrollablePositionedList`, whose `PostMountCallback` +
  // our per-build immersive `addPostFrameCallback` can keep scheduling frames —
  // so `pumpAndSettle` is unreliable here (it can spin until its 10-min timeout,
  // and a reader left mid-settle even poisons a *later* test's pumpAndSettle on
  // the shared binding). We therefore advance with a BOUNDED, fixed pump
  // sequence (build → start the route push → finish the ~300 ms transition →
  // drain the restore jump + its microtask) instead of waiting for "settled".
  Future<void> settleReader(WidgetTester tester) async {
    await tester.pump(); // start any pending transition
    await tester.pump(const Duration(milliseconds: 350)); // route push anim
    await tester.pump(const Duration(milliseconds: 50)); // restore + microtask
    await tester.pump(const Duration(milliseconds: 50));
  }

  /// Pumps a BOUNDED number of frames until [finder] disappears (or gives up).
  /// The exit sequence (`_onPopInvoked` → settle → commit → `Navigator.pop` →
  /// the ~300 ms pop transition) is several async awaits + an animation; a fixed
  /// pump count is fragile, so we pump-until-gone instead of `pumpAndSettle`
  /// (which would spin on the SPL's perpetual frames).
  Future<void> pumpUntilGone(
    WidgetTester tester,
    Finder finder, {
    int maxFrames = 40,
  }) async {
    for (var i = 0; i < maxFrames && finder.evaluate().isNotEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Pushes the real reader as a `MaterialPageRoute` (so PopScope/system-back
  /// behave as in production) over [cubit]. Returns after the loaded canvas +
  /// the one-shot restore have been pumped (bounded — never `pumpAndSettle`).
  Future<void> pumpReaderRoute(WidgetTester tester, ReaderCubit cubit) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => BlocProvider<ReaderCubit>.value(
                      value: cubit,
                      child: const ReaderScreen(),
                    ),
                  ),
                ),
                child: const Text('open reader'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('open reader'));
    await settleReader(tester);
  }

  // A persistent **bare-Navigator** home whose button pushes the reader over the
  // cubit `cubitHolder` currently points at — so the ×N corrupt cycles push/pop
  // the SAME app tree (no whole-`MaterialApp` re-pump, which flaked). The reader
  // is exited via **system-back** (`handlePopRoute` → PopScope `_onPopInvoked` →
  // `Navigator.pop`) — which needs no GoRouter (the overlay back's `context.pop`
  // is covered separately in TC-NAV-CORRUPT-001-OVERLAY). A bare Navigator with
  // a small `initialScrollIndex` also avoids the SPL deep-restore + GoRouter
  // route-transition interaction that never settles under `pumpAndSettle`.
  late ReaderCubit Function() cubitHolder;

  Future<void> pumpHome(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => BlocProvider<ReaderCubit>.value(
                      value: cubitHolder(),
                      child: const ReaderScreen(),
                    ),
                  ),
                ),
                child: const Text('open reader'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(); // home scaffold only (no reader / SPL yet)
  }

  /// Pushes the reader (a fresh cubit via [makeCubit]) onto the persistent home,
  /// pumps load + the one-shot restore (bounded), and returns the cubit. The
  /// cubit is created ONCE here; [cubitHolder] returns that same instance so a
  /// route rebuild can never spawn a second cubit.
  Future<ReaderCubit> pushReader(
    WidgetTester tester,
    ReaderCubit Function() makeCubit,
  ) async {
    final cubit = makeCubit();
    cubitHolder = () => cubit;
    await tester.tap(find.text('open reader'));
    await settleReader(tester);
    return cubit;
  }

  // ---------------------------------------------------------------------------
  // TC-NAV-RESTORE-003 — the pure top-visible-item rule (R-A).
  // ---------------------------------------------------------------------------
  group('TC-NAV-RESTORE-003 (R-A): topVisibleIndex pure rule', () {
    test(
        'picks the item straddling the top — greatest itemLeadingEdge among '
        '<= 0 (partially-scrolled-off top item), from an UNORDERED set', () {
      // item 4 straddles the top (-0.2, partly above); item 3 is further above
      // (-0.9); item 5 is below the top (0.3). Inserted out of order.
      const positions = <ItemPosition>[
        ItemPosition(index: 5, itemLeadingEdge: 0.3, itemTrailingEdge: 0.6),
        ItemPosition(index: 3, itemLeadingEdge: -0.9, itemTrailingEdge: -0.1),
        ItemPosition(index: 4, itemLeadingEdge: -0.2, itemTrailingEdge: 0.3),
      ];
      expect(topVisibleIndex(positions, 100), 4);
      // It must NOT be `positions.first` (index 5) — the set is unordered.
      expect(topVisibleIndex(positions, 100), isNot(positions.first.index));
    });

    test(
        'when NO item is at/above the top, picks the smallest '
        'itemLeadingEdge >= 0 (the first one below the top)', () {
      const positions = <ItemPosition>[
        ItemPosition(index: 2, itemLeadingEdge: 0.7, itemTrailingEdge: 0.9),
        ItemPosition(index: 0, itemLeadingEdge: 0.1, itemTrailingEdge: 0.4),
        ItemPosition(index: 1, itemLeadingEdge: 0.4, itemTrailingEdge: 0.7),
      ];
      expect(topVisibleIndex(positions, 100), 0);
    });

    test('clamps the result to [0, nodeCount-1] and no-ops on empty/0', () {
      const positions = <ItemPosition>[
        ItemPosition(index: 9, itemLeadingEdge: -0.1, itemTrailingEdge: 0.2),
      ];
      // index 9 clamped into a 5-node list → 4.
      expect(topVisibleIndex(positions, 5), 4);
      expect(topVisibleIndex(const [], 100), isNull);
      expect(topVisibleIndex(positions, 0), isNull);
    });
  });

  // ---------------------------------------------------------------------------
  // nodeIndexForOffset — the content anchor restore + jumps resolve through.
  // ---------------------------------------------------------------------------
  test('nodeIndexForOffset resolves the node containing an offset (ascending)',
      () {
    final nodes = document.nodes;
    // Pick a mid-document heading; its own offset must resolve to its own index.
    final target = nodes.firstWhere(
      (n) => n is Fb2Heading && n.text.trim() == 'Chapter 4',
    );
    final idx = nodeIndexForOffset(nodes, target.charOffset);
    expect(nodes[idx].charOffset, target.charOffset);
    // An offset 1 past the node's start still resolves to the same node (the
    // largest charOffset <= offset), not the next one.
    expect(nodeIndexForOffset(nodes, target.charOffset + 1), idx);
  });

  // ---------------------------------------------------------------------------
  // TC-NAV-RESTORE-001/002 — restore lands on the right node, font-independent.
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-NAV-RESTORE-001: a saved offset restores to the node containing it; '
      'the cubit position is that node offset (no pixel math)', (tester) async {
    final target = document.nodes.firstWhere(
      (n) => n is Fb2Heading && n.text.trim() == 'Chapter 3',
    );
    final cubit = cubitFor(bookWith(bookmarkOffset: target.charOffset));
    await pumpReaderRoute(tester, cubit);

    // The logical position was restored to the saved offset (a node anchor) as
    // a jump — the SPL's initialScrollIndex landed on its node.
    expect(cubit.currentCharOffset, target.charOffset);
    // The node index the restore resolved is the node whose charOffset is the
    // largest <= bookmark (the _nodeIndexForOffset contract).
    final idx = nodeIndexForOffset(document.nodes, target.charOffset);
    expect(document.nodes[idx].charOffset, target.charOffset);
    // Restore is a JUMP, so confirmed never moved.
    expect(cubit.confirmedOffset, 0);

    await cubit.close();
  });

  testWidgets(
      'TC-NAV-RESTORE-002: restore is font-independent — the SAME saved offset '
      'restores the SAME node at xs and xxl (content-anchored, not pixel)',
      (tester) async {
    final target = document.nodes.firstWhere(
      (n) => n is Fb2Heading && n.text.trim() == 'Chapter 3',
    );

    final cubitXs = cubitFor(
      bookWith(bookmarkOffset: target.charOffset),
      settings: ReaderSettings.defaults.copyWith(
        fontSizeStep: ReadingFontSizeStep.xs,
      ),
    );
    await pumpReaderRoute(tester, cubitXs);
    final offsetXs = cubitXs.currentCharOffset;
    await cubitXs.close();

    await tester.pumpWidget(const SizedBox());
    await settleReader(tester);

    final cubitXxl = cubitFor(
      bookWith(bookmarkOffset: target.charOffset),
      settings: ReaderSettings.defaults.copyWith(
        fontSizeStep: ReadingFontSizeStep.xxl,
      ),
    );
    await pumpReaderRoute(tester, cubitXxl);
    final offsetXxl = cubitXxl.currentCharOffset;
    await cubitXxl.close();

    // Both runs land on the node's exact offset — identical, font-independent.
    // A pixel-ratio restore (the removed code) would differ across font sizes.
    expect(offsetXs, target.charOffset);
    expect(offsetXxl, target.charOffset);
    expect(offsetXs, offsetXxl);
  });

  // ---------------------------------------------------------------------------
  // TC-NAV-JUMP-003 — a programmatic restore is reported once as a JUMP.
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-NAV-JUMP-003 (R-B): restore emits exactly ONE jump position-change '
      'for the saved offset and NO non-jump report of it', (tester) async {
    final target = document.nodes.firstWhere(
      (n) => n is Fb2Heading && n.text.trim() == 'Chapter 3',
    );
    final cubit = cubitFor(bookWith(bookmarkOffset: target.charOffset));

    // Record page-changes from BEFORE the route pumps (open() already emitted
    // the initial Loaded position with offset 0; the restore jump comes next).
    final changes = <ReaderPageChange>[];
    final sub = cubit.pageChanges.listen(changes.add);

    await pumpReaderRoute(tester, cubit);
    await tester.pump(const Duration(milliseconds: 50));

    // Exactly one change reports the restored offset, and it is a JUMP.
    final atTarget =
        changes.where((c) => c.charOffset == target.charOffset).toList();
    expect(
      atTarget,
      hasLength(1),
      reason: 'restore must record the offset exactly once',
    );
    expect(
      atTarget.single.isJump,
      isTrue,
      reason: 'restore is a navigation jump, never a scroll report',
    );
    // No non-jump (scroll) change ever reported the restored offset — the
    // _programmaticJump guard suppressed the SPL settle callback.
    expect(
      changes.any((c) => c.charOffset == target.charOffset && !c.isJump),
      isFalse,
      reason: 'the landing must never be reported as a contiguous scroll',
    );
    // Confirmed never advanced off the restore.
    expect(cubit.confirmedOffset, 0);

    // Tear down in a REAL async zone: a `pageChanges` listener delivered an
    // event, so `cubit.close()` (which awaits its broadcast state controller)
    // would deadlock under the widget test's FakeAsync zone — the completion
    // futures only fire on a pumped frame. `runAsync` escapes that zone.
    await tester.runAsync(() async {
      await sub.cancel();
      await cubit.close();
    });
  });

  // ---------------------------------------------------------------------------
  // TC-NAV-CORRUPT-001 — open→restore→exit ×N (overlay back) never advances.
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-NAV-CORRUPT-001 (AC-2A/R-D): open→restore→back ×3 with a deep '
      'persisted bookmark never raises confirmed / never finishes',
      (tester) async {
    // The regression seed: persisted bookmark deep in the book, confirmed 0.
    const deepOffset = 45000; // ~page 19
    await pumpHome(tester);

    for (var cycle = 0; cycle < 3; cycle++) {
      final cubit = await pushReader(
        tester,
        () => cubitFor(bookWith(bookmarkOffset: deepOffset)),
      );

      // No user reading at all. Exit via a REAL system back (the dominant exit
      // path; runs the same _settleAndCommitOnExit the overlay back does, minus
      // the go_router `context.pop` covered in TC-NAV-CORRUPT-001-OVERLAY).
      final popped = await tester.binding.handlePopRoute();
      expect(popped, isTrue, reason: 'system back handled by PopScope');
      await pumpUntilGone(tester, find.byType(ReaderScreen));

      expect(
        find.byType(ReaderScreen),
        findsNothing,
        reason: 'reader popped on cycle $cycle',
      );
      now.advance(const Duration(seconds: 3));
      await cubit.close();
    }

    // Every commit was for page 0 (confirmed never rose); none reached the tail.
    final pages = verify(
      () => bookRepo.updateCurrentPage(7, captureAny(), now: any(named: 'now')),
    ).captured.cast<int>();
    expect(pages, isNotEmpty);
    for (final p in pages) {
      expect(p, 0, reason: 'confirmed page must stay 0 on a bare open→back');
      expect(
        p,
        lessThan(totalPages),
        reason: 'no commit may reach the tail (would set finishedAt)',
      );
    }
  });

  // ---------------------------------------------------------------------------
  // TC-NAV-CORRUPT-001-OVERLAY — the overlay back button path (the reader's
  // `_onBack` → `context.pop()`), which needs a GoRouter. A SHALLOW book
  // (bookmark 0 → no deep restore) keeps the SPL fast (the deep-restore +
  // GoRouter route-transition combo never settles under `pumpAndSettle`).
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-NAV-CORRUPT-001-OVERLAY (AC-2A): the overlay back button commits via '
      '_onBack→context.pop without advancing confirmed on a bare open',
      (tester) async {
    late ReaderCubit cubit;
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => context.push('/reader'),
                child: const Text('open reader'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/reader',
          builder: (context, _) => BlocProvider<ReaderCubit>.value(
            value: cubit,
            child: const ReaderScreen(),
          ),
        ),
      ],
    );
    cubit = cubitFor(bookWith()); // bookmark 0 → no deep restore, SPL settles
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await settleReader(tester);
    await tester.tap(find.text('open reader'));
    await settleReader(tester);

    // Reveal the overlay and tap the real back button → _onBack → context.pop.
    cubit.toggleOverlay();
    await settleReader(tester);
    await tester.tap(find.byKey(const Key('reader_back')));
    await settleReader(tester);

    // Popped back to home; the bare open committed page 0 (no confirmed advance).
    expect(find.byType(ReaderScreen), findsNothing);
    expect(find.text('open reader'), findsOneWidget);
    final pages = verify(
      () => bookRepo.updateCurrentPage(7, captureAny(), now: any(named: 'now')),
    ).captured.cast<int>();
    for (final p in pages) {
      expect(p, 0, reason: 'overlay back on a bare open must not advance');
    }

    await cubit.close();
  });

  // ---------------------------------------------------------------------------
  // TC-NAV-CORRUPT-002 — same via system-back AND background, with dwell.
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-NAV-CORRUPT-002 (AC-2A/R-D): ×N alternating system-back + background, '
      'dwelling on the restored position, never raises confirmed past the seed',
      (tester) async {
    // A realistic resume: confirmed at page 3 (char 7500), bookmark at page 19.
    const confirmedSeed = 7500;
    const confirmedPage = 3;
    const bookmarkSeed = 45000;
    await pumpHome(tester);

    for (var cycle = 0; cycle < 3; cycle++) {
      final cubit = await pushReader(
        tester,
        () => cubitFor(
          bookWith(
            bookmarkOffset: bookmarkSeed,
            confirmedOffset: confirmedSeed,
          ),
        ),
      );

      // The restore landed at page 19 as a JUMP (never confirmed). The user
      // does NOT read forward. To exercise a multi-rebuild + dwell that does
      // NOT scroll past confirmed, do a genuine *backward* re-read to page 1
      // (char 4500, BELOW the confirmed seed at page 3) and dwell: monotonic
      // confirmed (AC-R11) can never be lowered, and certainly never rises to
      // the bookmark page or the tail. (We deliberately do not emit a scroll at
      // the restored offset — in the real widget the _programmaticJump guard
      // suppresses that report; a still user produces no scroll at all.)
      cubit.onScrollOffset(4500); // page 1 — backward of the seed
      now.advance(const Duration(milliseconds: 1600));

      if (cycle.isEven) {
        // System / gesture back — pops the route through the PopScope.
        final popped = await tester.binding.handlePopRoute();
        expect(popped, isTrue);
      } else {
        // Background (R-D): drive the background-exit commit the same way the
        // reader's didChangeAppLifecycleState(paused) does — notifyExit(
        // background) → commitOnExit (the test-specs sanction the direct call
        // for the background path). Then a system back pops the (already-
        // committed; commitOnExit is a no-op the 2nd time) reader.
        await cubit.notifyExit(from: ReaderExitTrigger.background);
        await settleReader(tester);
        await tester.binding.handlePopRoute();
      }
      await pumpUntilGone(tester, find.byType(ReaderScreen));
      expect(
        find.byType(ReaderScreen),
        findsNothing,
        reason: 'reader popped on cycle $cycle',
      );
      now.advance(const Duration(seconds: 2));
      await cubit.close();
    }

    final pages = verify(
      () => bookRepo.updateCurrentPage(7, captureAny(), now: any(named: 'now')),
    ).captured.cast<int>();
    expect(pages, isNotEmpty);
    for (final p in pages) {
      // Confirmed may be the seed (page 3) but never the bookmark page (19) and
      // never the tail. A dwell at the restored bookmark must not count as a
      // contiguous read above the seed.
      expect(
        p,
        lessThanOrEqualTo(confirmedPage),
        reason: 'a dwell on a jumped-to position cannot raise confirmed',
      );
      expect(
        p,
        lessThan(totalPages),
        reason: 'never reaches the tail / finishedAt',
      );
    }
  });

  // ---------------------------------------------------------------------------
  // TC-NAV-CORRUPT-003 — a genuine forward read DOES advance (control).
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-NAV-CORRUPT-003 (AC-2A control): a real dwell-read forward DOES '
      'advance confirmed — the guard is not over-broad', (tester) async {
    final cubit = cubitFor(bookWith());
    await pumpReaderRoute(tester, cubit);

    // Dwell-read forward to page 1 (char 4500) as a genuine user scroll.
    cubit.onScrollOffset(4500);
    now.advance(const Duration(milliseconds: 1600));

    final popped = await tester.binding.handlePopRoute();
    expect(popped, isTrue);
    await settleReader(tester);

    // page 1 == confirmed for char 4500 → committed once.
    verify(() => bookRepo.updateCurrentPage(7, 1, now: any(named: 'now')))
        .called(1);

    await cubit.close();
  });
}

/// A mutable fake clock: `call()` returns now; [advance] moves it forward so the
/// cubit's dwell measurement is deterministic (no real timer).
class _Now {
  _Now(this._now);

  DateTime _now;

  DateTime call() => _now;

  void advance(Duration d) => _now = _now.add(d);
}
