// C-S2 — the selection-mode top bar (replaces `_SelectingTextBar`).
//
//  * TC-C-BAR-001 — the bar shows back · copy · highlight · add-bookmark; the
//    old `reader_selecting_bar` is gone.
//  * TC-C-BAR-002 — back exits selection mode (returns to reading, no commit).
//  * TC-C-BAR-003 — copy puts the reconstructed selected text on the clipboard.
//  * TC-C-BAR-004 — actions DISABLED on an empty selection, enabled when non-empty.
//  * TC-C-BAR-005 — highlight applies last-used color + a 4-swatch row recolors.
//  * TC-C-BAR-006 — the default floating selection toolbar is suppressed.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/core/fb2/fb2_parser.dart';
import 'package:read_log/core/theme/reading_theme.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/features/reader/domain/highlight.dart';
import 'package:read_log/features/reader/domain/reader_book.dart';
import 'package:read_log/features/reader/domain/reader_settings.dart';
import 'package:read_log/features/reader/presentation/cubit/reader_cubit.dart';
import 'package:read_log/features/reader/presentation/pages/reader_page.dart';
import 'package:read_log/features/reader/presentation/reader_selection_tracker.dart';
import 'package:read_log/features/reader/presentation/widgets/reader_selection_bar.dart';

import '../../../../helpers/fb2_fixtures.dart';
import '../../../../helpers/mocks.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  late MockReaderRepository repo;
  late MockReaderSettingsStore settingsStore;
  late MockBookRepository bookRepo;
  late MockBookmarksRepository bookmarksRepo;
  late StreamController<ReaderSettings> settingsCtrl;
  late StreamController<List<Highlight>> highlightsCtrl;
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
    bookmarksRepo = MockBookmarksRepository();
    settingsCtrl = StreamController<ReaderSettings>.broadcast();
    highlightsCtrl = StreamController<List<Highlight>>.broadcast();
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

    when(() => bookmarksRepo.watchBookmarks(any()))
        .thenAnswer((_) => const Stream.empty());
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
    await settingsCtrl.close();
    await highlightsCtrl.close();
  });

  Future<Fb2Document> inlineRunner(Uint8List b, {required Duration timeout}) =>
      Future<Fb2Document>.value(document);

  ReaderCubit makeCubit() => ReaderCubit(
        repository: repo,
        settingsStore: settingsStore,
        controlsStore: stubbedControlsStore(),
        bookRepository: bookRepo,
        bookmarksRepository: bookmarksRepo,
        parseRunner: inlineRunner,
        clock: now.call,
        bookmarkThrottle: Duration.zero,
      )..open(7);

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump(const Duration(milliseconds: 60));
  }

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

  /// Pumps the [ReaderSelectionBar] in isolation over a real [ReaderCubit] +
  /// a [ReaderSelectionTracker] the test drives via `debugSetSelection`, so the
  /// enable/dispatch contract is exercised without a fiddly live gesture.
  Future<ReaderSelectionTracker> pumpBar(
    WidgetTester tester,
    ReaderCubit cubit, {
    required ReaderSelection selection,
  }) async {
    final tracker = ReaderSelectionTracker()..debugSetSelection(selection);
    addTearDown(tracker.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              ReaderSelectionBar(
                cubit: cubit,
                tracker: tracker,
                palette: ReadingPalette.paper,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    return tracker;
  }

  // ---------------------------------------------------------------------------
  // TC-C-BAR-001 — the bar shows back · copy · highlight · add-bookmark.
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-C-BAR-001 (AC-C5): the selection-mode bar shows back/copy/highlight/'
      'add-bookmark; the old reader_selecting_bar is gone', (tester) async {
    final cubit = await pushReader(tester);
    cubit.enterSelectionMode();
    await settle(tester);

    expect(find.byKey(const Key('reader_selection_back')), findsOneWidget);
    expect(find.byKey(const Key('reader_selection_copy')), findsOneWidget);
    expect(find.byKey(const Key('reader_selection_highlight')), findsOneWidget);
    expect(find.byKey(const Key('reader_selection_bookmark')), findsOneWidget);
    // The old slim bar is gone.
    expect(find.byKey(const Key('reader_selecting_bar')), findsNothing);

    await cubit.close();
  });

  // ---------------------------------------------------------------------------
  // TC-C-BAR-002 — back exits selection mode (returns to reading).
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-C-BAR-002 (AC-C5): tapping back exits selection mode, no commit/pop',
      (tester) async {
    final cubit = await pushReader(tester);
    cubit.enterSelectionMode();
    await settle(tester);
    expect((cubit.state as ReaderLoaded).selectionMode, isTrue);

    await tester.tap(find.byKey(const Key('reader_selection_back')));
    await settle(tester);

    expect((cubit.state as ReaderLoaded).selectionMode, isFalse);
    expect(find.byType(ReaderScreen), findsOneWidget); // did NOT pop the reader
    verifyNever(
      () => bookRepo.updateCurrentPage(any(), any(), now: any(named: 'now')),
    );

    await cubit.close();
  });

  // ---------------------------------------------------------------------------
  // TC-C-BAR-003 — copy puts the reconstructed selected text on the clipboard.
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-C-BAR-003 (AC-C5): copy puts the reconstructed model text on the '
      'clipboard', (tester) async {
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

    final cubit = makeCubit();
    await settle(tester);
    await pumpBar(
      tester,
      cubit,
      selection: const ReaderSelection(
        startOffset: 2000,
        endOffset: 2011,
        isCollapsed: false,
        text: 'quick brown',
      ),
    );

    await tester.tap(find.byKey(const Key('reader_selection_copy')));
    await tester.pump();

    expect(clipboardWrites, contains('quick brown'));
    await cubit.close();
  });

  // ---------------------------------------------------------------------------
  // TC-C-BAR-004 — actions disabled on an empty selection, enabled when non-empty.
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-C-BAR-004 (AC-C5): actions are disabled on an empty selection, '
      'enabled when non-empty', (tester) async {
    final cubit = makeCubit();
    await settle(tester);

    // Empty (collapsed) selection → the three action buttons are disabled.
    final tracker = await pumpBar(
      tester,
      cubit,
      selection: ReaderSelection.empty,
    );
    IconButton btn(String key) =>
        tester.widget<IconButton>(find.byKey(Key(key)));
    expect(btn('reader_selection_copy').onPressed, isNull);
    expect(btn('reader_selection_highlight').onPressed, isNull);
    expect(btn('reader_selection_bookmark').onPressed, isNull);

    // A tap does nothing (no cubit call).
    await tester.tap(find.byKey(const Key('reader_selection_bookmark')));
    await tester.pump();
    verifyNever(() => bookmarksRepo.addBookmark(any(), any(), any(), any()));

    // Now make a non-empty selection → the actions enable + fire.
    tracker.debugSetSelection(
      const ReaderSelection(
        startOffset: 2000,
        endOffset: 2011,
        isCollapsed: false,
        text: 'quick brown',
      ),
    );
    await tester.pump();
    expect(btn('reader_selection_bookmark').onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('reader_selection_bookmark')));
    await tester.pump();
    verify(() => bookmarksRepo.addBookmark(7, 2000, 'quick brown', any()))
        .called(1);

    await cubit.close();
  });

  // ---------------------------------------------------------------------------
  // TC-C-BAR-005 — highlight applies last-used color + a 4-swatch row recolors.
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-C-BAR-005 (AC-C2/C5): highlight applies last-used color; the 4-swatch '
      'row recolors', (tester) async {
    final cubit = makeCubit();
    await settle(tester);
    // Seed last-used color = 2 (blue) via a prior highlight on the watch stream.
    highlightsCtrl.add([
      Highlight(
        id: 1,
        bookId: 7,
        startOffset: 10,
        endOffset: 20,
        colorId: 2,
        snippet: 'prior',
        createdAt: now.call(),
      ),
    ]);
    await settle(tester);
    expect(cubit.lastUsedColorId, 2);

    await pumpBar(
      tester,
      cubit,
      selection: const ReaderSelection(
        startOffset: 2000,
        endOffset: 2050,
        isCollapsed: false,
        text: 'quick brown',
      ),
    );

    // Tapping highlight uses the LAST-USED color (2).
    await tester.tap(find.byKey(const Key('reader_selection_highlight')));
    await tester.pump();
    verify(
      () => bookmarksRepo.addHighlight(7, 2000, 2050, 2, 'quick brown', any()),
    ).called(1);

    // The swatch row exposes exactly 4 colors (0..3); picking yellow (0) recolors.
    for (var i = 0; i < 4; i++) {
      expect(
        find.byKey(Key('reader_selection_swatch_$i')),
        findsOneWidget,
      );
    }
    expect(find.byKey(const Key('reader_selection_swatch_4')), findsNothing);

    await tester.tap(find.byKey(const Key('reader_selection_swatch_0')));
    await tester.pump();
    verify(
      () => bookmarksRepo.addHighlight(7, 2000, 2050, 0, 'quick brown', any()),
    ).called(1);

    await cubit.close();
  });

  // ---------------------------------------------------------------------------
  // TC-C-BAR-006 — the default floating selection toolbar is suppressed.
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-C-BAR-006 (AC-C5/R-C5): the default floating selection toolbar is '
      'suppressed', (tester) async {
    final cubit = await pushReader(tester);
    cubit.enterSelectionMode();
    await settle(tester);

    // Even after a selection would normally pop the platform toolbar, the
    // SelectionArea.contextMenuBuilder returns a shrunk box → no toolbar.
    final region = tester.state<SelectableRegionState>(
      find.byType(SelectableRegion).first,
    );
    region.selectAll(SelectionChangedCause.toolbar);
    await tester.pump();

    expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);

    await cubit.close();
  });
}

class _Now {
  _Now(this._now);

  DateTime _now;

  DateTime call() => _now;

  void advance(Duration d) => _now = _now.add(d);
}
