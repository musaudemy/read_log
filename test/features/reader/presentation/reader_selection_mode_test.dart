// Task 1 — opt-in text selection (AC-1A/1B/1C + R-E).
//
// TC-SELECT-TAP-002: in normal mode a SINGLE tap toggles the controls overlay on
//   the first try (the SelectableText recognizer no longer eats the tap).
// TC-SELECT-MODE-001: the "Select text" overlay action enters a mode that wraps
//   the body in a SelectionArea, hides the overlay, and shows the slim bar.
// TC-SELECT-MODE-002: copy actually works — a SelectableRegion is present in the
//   reader's selection mode AND a real Clipboard.setData round-trip succeeds for
//   an identical standalone SelectionArea over the same paragraph (the spec's
//   documented fallback for the fiddly programmatic selection).
// TC-SELECT-BACK-001: a system/gesture back EXITS selection mode (not the
//   reader) and commits nothing (R-E).
// TC-SELECT-BACK-002: two-step back — exit mode, then a SECOND back commits +
//   pops (the C-2 commit-on-system-back guard stays intact).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  late _Now now;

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

  Future<Fb2Document> inlineRunner(Uint8List b, {required Duration timeout}) =>
      Future<Fb2Document>.value(document);

  ReaderCubit makeCubit() => ReaderCubit(
        repository: repo,
        settingsStore: settingsStore,
        controlsStore: stubbedControlsStore(),
        bookRepository: bookRepo,
        bookmarksRepository: stubbedBookmarksRepository(),
        parseRunner: inlineRunner,
        clock: now.call,
        bookmarkThrottle: Duration.zero,
      )..open(7);

  /// Bounded pumps (never pumpAndSettle — the SPL re-notifies every frame).
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump(const Duration(milliseconds: 60));
  }

  /// Pushes the reader as a real MaterialPageRoute so system-back behaves as in
  /// production. Returns the cubit.
  Future<ReaderCubit> pushReader(WidgetTester tester) async {
    final cubit = makeCubit();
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
    await settle(tester);
    return cubit;
  }

  Future<void> pumpUntilGone(
    WidgetTester tester,
    Finder finder, {
    int maxFrames = 40,
  }) async {
    for (var i = 0; i < maxFrames && finder.evaluate().isNotEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  // ---------------------------------------------------------------------------
  // TC-SELECT-TAP-002 — a single tap reliably toggles the overlay.
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-SELECT-TAP-002 (AC-1A): a SINGLE tap toggles the controls overlay on '
      'the first try', (tester) async {
    final cubit = await pushReader(tester);

    // Overlay starts hidden.
    expect((cubit.state as ReaderLoaded).overlayVisible, isFalse);
    expect(find.byKey(const Key('reader_back')), findsNothing);

    // A single tap on the body region reveals the overlay on the FIRST try
    // (pre-fix the SelectableText recognizer swallowed it).
    await tester.tap(find.byType(ReaderScreen));
    await settle(tester);
    expect((cubit.state as ReaderLoaded).overlayVisible, isTrue);
    expect(find.byKey(const Key('reader_back')), findsOneWidget);

    await cubit.close();
  });

  // ---------------------------------------------------------------------------
  // TC-SELECT-MODE-001 — entering the mode wraps content in a SelectionArea.
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-SELECT-MODE-001 (AC-1B): the Select-text action enters selection mode '
      '(SelectionArea + slim bar + overlay hidden)', (tester) async {
    final cubit = await pushReader(tester);

    // Reveal the overlay, then tap the direct "Select text" bar button (P3 /
    // AC-P3: the select-text action is now a direct bar button, no ⋮ overflow).
    await tester.tap(find.byType(ReaderScreen));
    await settle(tester);
    await tester.tap(find.byKey(const Key('reader_action_select')));
    await settle(tester);

    expect((cubit.state as ReaderLoaded).selectionMode, isTrue);
    expect(find.byType(SelectionArea), findsOneWidget);
    // The overlay hid on entering (its back button is gone).
    expect(find.byKey(const Key('reader_back')), findsNothing);
    // Epic C / C-S2: the selection-mode TOP BAR is shown (the old slim
    // `reader_selecting_bar` was replaced — TC-C-BAR-001).
    expect(find.byKey(const Key('reader_selection_bar')), findsOneWidget);
    expect(find.byKey(const Key('reader_selection_back')), findsOneWidget);
    expect(find.byKey(const Key('reader_selecting_bar')), findsNothing);

    await cubit.close();
  });

  // ---------------------------------------------------------------------------
  // TC-SELECT-MODE-002 — copy actually works.
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-SELECT-MODE-002 (AC-1B): selection mode has a SelectableRegion AND a '
      'Clipboard.setData round-trip copies the text', (tester) async {
    // Capture Clipboard.setData via the platform channel.
    final clipboardWrites = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          final args = call.arguments as Map<Object?, Object?>;
          clipboardWrites.add(args['text'] as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

    final cubit = await pushReader(tester);
    await tester.tap(find.byType(ReaderScreen));
    await settle(tester);
    // P3 / AC-P3: select-text is now a direct top-bar button (no ⋮ overflow).
    await tester.tap(find.byKey(const Key('reader_action_select')));
    await settle(tester);

    // The reader's selection mode installs a SelectableRegion (the engine that
    // makes the Text.rich selectable + copyable).
    expect(find.byType(SelectableRegion), findsWidgets);

    // Prove copy works end-to-end on an identical standalone SelectionArea over
    // the same paragraph text (the spec's documented headless fallback — driving
    // the live reader's drag-selection toolbar is platform-fiddly). `selectAll`
    // then `copySelection` are the exact calls the real selection toolbar makes;
    // `copySelection` is deprecated in production UI (use the context menu) but
    // remains the canonical headless "copy the selection" entry point, so we use
    // it test-only to assert the Text.rich inside the SelectionArea is genuinely
    // copyable (not merely that a SelectionArea widget exists).
    const para =
        'Well, Prince, so Genoa and Lucca are now just family estates.';
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SelectionArea(child: Text(para)),
        ),
      ),
    );
    await tester.pump();

    final region = tester.state<SelectableRegionState>(
      find.byType(SelectableRegion),
    );
    region.selectAll(SelectionChangedCause.toolbar);
    await tester.pump();
    // ignore: deprecated_member_use
    region.copySelection(SelectionChangedCause.toolbar);
    await tester.pump();

    expect(
      clipboardWrites.any((t) => t.contains('Genoa and Lucca')),
      isTrue,
      reason: 'the selected text was copied to the clipboard',
    );

    await cubit.close();
  });

  // ---------------------------------------------------------------------------
  // TC-SELECT-BACK-001 — back exits the mode, not the reader (R-E).
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-SELECT-BACK-001 (AC-1C/R-E): system back exits selection mode, NOT '
      'the reader, and commits nothing', (tester) async {
    final cubit = await pushReader(tester);
    cubit.enterSelectionMode();
    await settle(tester);
    expect((cubit.state as ReaderLoaded).selectionMode, isTrue);

    final popped = await tester.binding.handlePopRoute();
    expect(popped, isTrue, reason: 'PopScope handled the back');
    await settle(tester);

    // Mode exited; the reader is still mounted; the selection bar is gone.
    expect((cubit.state as ReaderLoaded).selectionMode, isFalse);
    expect(find.byType(ReaderScreen), findsOneWidget);
    expect(find.byKey(const Key('reader_selection_bar')), findsNothing);
    // No commit on this back — it only exited the mode.
    verifyNever(
      () => bookRepo.updateCurrentPage(any(), any(), now: any(named: 'now')),
    );

    await cubit.close();
  });

  // ---------------------------------------------------------------------------
  // TC-SELECT-BACK-002 — two-step back: exit mode, then commit + pop.
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-SELECT-BACK-002 (AC-1C/R-E): exit mode then a SECOND back commits + '
      'pops (C-2 guard intact)', (tester) async {
    final cubit = await pushReader(tester);

    // Dwell-read to page 1 so there is confirmed progress to commit.
    cubit.onScrollOffset(4500);
    now.advance(const Duration(milliseconds: 1600));

    cubit.enterSelectionMode();
    await settle(tester);

    // First back: exits the mode (no commit, still on the reader).
    expect(await tester.binding.handlePopRoute(), isTrue);
    await settle(tester);
    expect((cubit.state as ReaderLoaded).selectionMode, isFalse);
    expect(find.byType(ReaderScreen), findsOneWidget);
    verifyNever(
      () => bookRepo.updateCurrentPage(any(), any(), now: any(named: 'now')),
    );

    // Second back: the normal settle→commit→pop runs.
    expect(await tester.binding.handlePopRoute(), isTrue);
    await pumpUntilGone(tester, find.byType(ReaderScreen));

    verify(() => bookRepo.updateCurrentPage(7, 1, now: any(named: 'now')))
        .called(1);
    verify(() => repo.saveBookmark(7, any())).called(greaterThanOrEqualTo(1));
    expect(find.byType(ReaderScreen), findsNothing);

    await cubit.close();
  });
}

class _Now {
  _Now(this._now);

  DateTime _now;

  DateTime call() => _now;

  void advance(Duration d) => _now = _now.add(d);
}
