// C-2 (CRITICAL — progress loss): the reader is a PUSHED route, so an Android
// hardware/gesture back pops it directly. Without a PopScope the on-exit
// sequence (settle → commit confirmed progress → flush bookmark) is bypassed
// and reading is silently lost (AC-R14/R16 defeated on the dominant exit path).
//
// This drives a REAL Navigator/system pop (NOT a direct cubit/_onBack call) via
// `WidgetTester.binding.handlePopRoute()` (the framework's hardware-back signal)
// against a real pushed `MaterialPageRoute`, and asserts `updateCurrentPage`
// runs EXACTLY once + the bookmark is flushed — proving the PopScope wires the
// exit-commit to system-back. A plain Navigator faithfully models the pushed
// route (the PopScope is Navigator-level regardless of go_router).
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/core/fb2/fb2_parser.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/features/reader/domain/reader_book.dart';
import 'package:read_log/features/reader/domain/reader_settings.dart';
import 'package:read_log/features/reader/presentation/cubit/reader_cubit.dart';
import 'package:read_log/features/reader/presentation/pages/reader_page.dart';

import '../../../helpers/fb2_fixtures.dart';
import '../../../helpers/mocks.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  late MockReaderRepository repo;
  late MockReaderSettingsStore settingsStore;
  late MockBookRepository bookRepo;
  late StreamController<ReaderSettings> settingsCtrl;
  late _Now
      now; // mutable injected clock so dwell can be advanced deterministically

  const book = ReaderBook(
    id: 7,
    title: 'War and Peace',
    author: 'Leo Tolstoy',
    filePath: 'war.fb2',
    totalChars: 90000,
    bookmarkOffset: 0,
  );

  final document = Fb2Parser.parseString(fb2WarAndPeace());
  final bytes = Uint8List.fromList(const [1, 2, 3]);

  setUp(() {
    repo = MockReaderRepository();
    settingsStore = MockReaderSettingsStore();
    bookRepo = MockBookRepository();
    settingsCtrl = StreamController<ReaderSettings>.broadcast();
    now = _Now(DateTime(2026, 6, 5, 9));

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

  /// Parse inline (no isolate) so the load completes deterministically.
  Future<Fb2Document> inlineRunner(Uint8List b, {required Duration timeout}) =>
      Future<Fb2Document>.value(document);

  ReaderCubit cubit() => ReaderCubit(
        repository: repo,
        settingsStore: settingsStore,
        controlsStore: stubbedControlsStore(),
        bookRepository: bookRepo,
        bookmarksRepository: stubbedBookmarksRepository(),
        parseRunner: inlineRunner,
        clock: now.call,
      )..open(book.id);

  /// Pumps a home Scaffold and **pushes** the reader as a real
  /// `MaterialPageRoute` — exactly the pushed-route shape `context.push` makes —
  /// so an Android system back pops it through the framework's route-pop cycle
  /// (the path the bug bypasses). Returns the cubit so the test drives scrolls.
  Future<ReaderCubit> pumpReaderRoute(WidgetTester tester) async {
    final readerCubit = cubit();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => BlocProvider<ReaderCubit>.value(
                      value: readerCubit,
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
    await tester.pumpAndSettle();

    await tester.tap(find.text('open reader'));
    await tester.pumpAndSettle();
    // The reader is now the top pushed route (its loaded canvas is present).
    return readerCubit;
  }

  /// Dwell-reads to [target] advancing the injected clock past the dwell floor
  /// so the page is *confirmed* (bookmark == confirmed → silent commit on exit,
  /// no Save/Keep dialog) — settled by `prepareExit` on the back.
  void dwellReadTo(ReaderCubit cubit, int target) {
    cubit.onScrollOffset(target);
    now.advance(const Duration(milliseconds: 1600));
  }

  testWidgets(
      'C-2: system/hardware back commits confirmed progress exactly once + '
      'flushes bookmark, then pops (PopScope wires the exit sequence)',
      (tester) async {
    final readerCubit = await pumpReaderRoute(tester);

    // Dwell-read forward (confirmed) so the exit commits silently.
    dwellReadTo(readerCubit, 4500); // page 3

    // Drive a REAL system back (Android hardware/gesture back). This pops the
    // route through the framework's pop cycle — NOT via a direct cubit call.
    final popped = await tester.binding.handlePopRoute();
    expect(popped, isTrue, reason: 'back handled by the route PopScope');
    await tester.pumpAndSettle();

    // The reader popped → we are back on home.
    expect(find.text('open reader'), findsOneWidget);
    expect(find.byType(ReaderScreen), findsNothing);

    // The unchanged engine write ran EXACTLY once (confirmed page 3), and the
    // resume bookmark was flushed — NEITHER happens without the PopScope.
    verify(() => bookRepo.updateCurrentPage(7, 3, now: any(named: 'now')))
        .called(1);
    verify(() => repo.saveBookmark(7, any())).called(greaterThanOrEqualTo(1));

    await readerCubit.close();
  });

  testWidgets(
      'C-2: a racing background commit + system back still commit only once '
      '(the _committed guard holds across the system-back path)',
      (tester) async {
    final readerCubit = await pumpReaderRoute(tester);
    dwellReadTo(readerCubit, 4500);

    // A background signal races with the back (user backgrounds during the pop).
    // Both run the commit path; the cubit's `_committed` guard keeps it to ONE.
    await readerCubit.notifyExit(from: ReaderExitTrigger.background);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    verify(() => bookRepo.updateCurrentPage(7, 3, now: any(named: 'now')))
        .called(1);
    expect(find.byType(ReaderScreen), findsNothing);

    await readerCubit.close();
  });

  testWidgets(
      'C-2 regression: a THROWING on-exit bookmark write must NOT trap the '
      'user — system back still pops the reader (PopScope canPop:false)',
      (tester) async {
    // A DB fault (disk full / locked / corrupt) makes the on-exit bookmark
    // write throw. The exit sequence runs that write BEFORE the pop; with
    // `canPop: false` an unguarded throw leaves the user stuck on the reader
    // (back does nothing). The guard must let the pop proceed regardless.
    when(() => repo.saveBookmark(any(), any()))
        .thenThrow(StateError('disk full'));

    final readerCubit = await pumpReaderRoute(tester);
    dwellReadTo(readerCubit, 4500); // page 3

    // Drive a REAL system back (Android hardware/gesture back).
    final popped = await tester.binding.handlePopRoute();
    expect(popped, isTrue, reason: 'back handled by the route PopScope');
    await tester.pumpAndSettle();

    // The exit must STILL proceed: the reader is gone and we are back on home —
    // the throwing bookmark write did not trap the user.
    expect(find.byType(ReaderScreen), findsNothing);
    expect(find.text('open reader'), findsOneWidget);

    await readerCubit.close();
  });

  testWidgets(
      'R-P4 (publish-blocker): a system back while the settings endDrawer is '
      'open CLOSES the drawer only — the reader route does NOT pop and NO '
      'exit-commit fires; a SECOND back runs the normal exit/commit path',
      (tester) async {
    final readerCubit = await pumpReaderRoute(tester);

    // Dwell-read forward (confirmed page 3) so a REAL exit has progress to
    // commit — proving the difference between a drawer-close back and an
    // exit back.
    dwellReadTo(readerCubit, 4500); // page 3

    // Reveal the controls overlay (it starts hidden) so the ⚙ config button is
    // present, then open the right-side reading-settings panel (the Scaffold's
    // endDrawer) exactly as the user does.
    readerCubit.toggleOverlay();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reader_settings')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('reader_settings_panel')),
      findsOneWidget,
      reason: 'the settings endDrawer is open',
    );

    // FIRST system back: the open endDrawer registers a LocalHistoryEntry on the
    // route, so the framework consumes this back to CLOSE the drawer — it never
    // reaches the reader route's PopScope, so the exit sequence MUST NOT run.
    final firstPop = await tester.binding.handlePopRoute();
    expect(
      firstPop,
      isTrue,
      reason: 'back handled (drawer-close local history)',
    );
    await tester.pumpAndSettle();

    // The drawer closed, the reader is STILL the top route, and the exit-commit
    // engine write did NOT fire (the publish-blocker bug: bypassing this guard
    // would commit/pop on a drawer-close back).
    expect(find.byKey(const Key('reader_settings_panel')), findsNothing);
    expect(find.byType(ReaderScreen), findsOneWidget);
    verifyNever(
      () => bookRepo.updateCurrentPage(any(), any(), now: any(named: 'now')),
    );

    // SECOND system back: the drawer is gone, so this reaches the PopScope and
    // runs the normal settle→commit→pop path — confirmed page 3 commits once.
    final secondPop = await tester.binding.handlePopRoute();
    expect(secondPop, isTrue, reason: 'back handled by the route PopScope');
    await tester.pumpAndSettle();

    expect(find.byType(ReaderScreen), findsNothing);
    expect(find.text('open reader'), findsOneWidget);
    verify(() => bookRepo.updateCurrentPage(7, 3, now: any(named: 'now')))
        .called(1);

    await readerCubit.close();
  });

  // ===========================================================================
  // Task 2 — AC-2E / R-C: the bare-open Save/Keep misfire is closed. A
  // persisted bookmark > confirmed must NOT, by itself, pop the dialog or
  // commit anything new on an open→back with no scrolling. Only a real
  // user skim-ahead this session arms it (the positive control).
  // ===========================================================================
  group('TC-NAV-NODIALOG (AC-2E / R-C)', () {
    // A book seeded with a deep persisted bookmark (page 20) ABOVE confirmed
    // (page 5) — the exact seed that used to make exitNeedsDialog fire on open.
    const seededBook = ReaderBook(
      id: 7,
      title: 'The Long Night',
      author: 'Ada Lovelace',
      filePath: 'long.fb2',
      totalChars: 90000,
      bookmarkOffset: 30000, // page 20
      confirmedOffset: 7500, // page 5
    );

    final bigDoc = Fb2Parser.parseString(fb2MultiPage(pages: 40, sections: 6));

    ReaderCubit seededCubit() {
      when(() => repo.getReaderBook(any())).thenAnswer((_) async => seededBook);
      return ReaderCubit(
        repository: repo,
        settingsStore: settingsStore,
        controlsStore: stubbedControlsStore(),
        bookRepository: bookRepo,
        bookmarksRepository: stubbedBookmarksRepository(),
        parseRunner: (b, {required timeout}) async => bigDoc,
        clock: now.call,
        bookmarkThrottle: Duration.zero,
      )..open(7);
    }

    /// Pushes the reader over an arbitrary [cubit] (the shared helper hard-wires
    /// the default `book`; these cases need the deep-seeded one).
    Future<void> pushCubit(WidgetTester tester, ReaderCubit cubit) async {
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
      await tester.pumpAndSettle();
      await tester.tap(find.text('open reader'));
      await tester.pumpAndSettle();
    }

    testWidgets(
        'TC-NAV-NODIALOG-001: open→system-back with NO scroll shows NO '
        'Save/Keep dialog and commits nothing above confirmed', (tester) async {
      final cubit = seededCubit();
      await pushCubit(tester, cubit);

      // Do NOT scroll. Restore landed at page 20 (bookmark), confirmed page 5.
      final popped = await tester.binding.handlePopRoute();
      expect(popped, isTrue);
      await tester.pumpAndSettle();

      // No dialog appeared.
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.textContaining('Keep p.'), findsNothing);
      // The reader popped.
      expect(find.byType(ReaderScreen), findsNothing);

      // No commit raised progress above confirmed (page 5). If a silent commit
      // ran at all, it was the confirmed page — never the bookmark page 20.
      final pages = verify(
        () =>
            bookRepo.updateCurrentPage(7, captureAny(), now: any(named: 'now')),
      ).captured.cast<int>();
      for (final p in pages) {
        expect(
          p,
          lessThanOrEqualTo(5),
          reason: 'a bare open→back must not commit the restored bookmark',
        );
      }

      await cubit.close();
    });

    testWidgets(
        'TC-NAV-NODIALOG-002 (positive control): open→scroll-ahead→back DOES '
        'show the dialog; Keep commits confirmed', (tester) async {
      // Fresh book (bookmark 0, confirmed 0) so a user scroll this session is
      // unambiguously the thing that arms the dialog.
      const freshBook = ReaderBook(
        id: 7,
        title: 'The Long Night',
        author: 'Ada Lovelace',
        filePath: 'long.fb2',
        totalChars: 90000,
        bookmarkOffset: 0,
        confirmedOffset: 0,
      );
      when(() => repo.getReaderBook(any())).thenAnswer((_) async => freshBook);
      final cubit = ReaderCubit(
        repository: repo,
        settingsStore: settingsStore,
        controlsStore: stubbedControlsStore(),
        bookRepository: bookRepo,
        bookmarksRepository: stubbedBookmarksRepository(),
        parseRunner: (b, {required timeout}) async => bigDoc,
        clock: now.call,
        bookmarkThrottle: Duration.zero,
      )..open(7);
      await pushCubit(tester, cubit);

      // Dwell-read to page 3 (confirmed), then SKIM ahead to page 10 (peek) —
      // a user scroll this session that raises the bookmark above confirmed.
      cubit.onScrollOffset(4500); // page 3
      now.advance(const Duration(milliseconds: 1600)); // confirm
      cubit.onScrollOffset(15000); // page 10 (skim)
      now.advance(const Duration(milliseconds: 300)); // peek (no confirm)

      final popped = await tester.binding.handlePopRoute();
      expect(popped, isTrue);
      await tester.pumpAndSettle();

      // The dialog appeared; choose Keep.
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.byKey(const Key('exit_progress_keep')), findsOneWidget);
      await tester.tap(find.byKey(const Key('exit_progress_keep')));
      await tester.pumpAndSettle();

      // Keep committed the confirmed page (3), once; the reader popped.
      verify(() => bookRepo.updateCurrentPage(7, 3, now: any(named: 'now')))
          .called(1);
      expect(find.byType(ReaderScreen), findsNothing);

      await cubit.close();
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
