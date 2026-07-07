// Bookmarks-sheet specs — Epic C / C-S1b (page bookmarks) + C-S4 (highlights).
//
// Drives a REAL ReaderCubit (mock repos + a StreamController-backed
// MockBookmarksRepository) so the sheet's list / create / jump / delete are
// verified end-to-end against the live watch stream, exactly as in production.
//
// C-S1b shipped PAGE bookmarks only; C-S4 adds the **Highlights section**
// beneath Bookmarks (a color dot + snippet, tap → close + jumpToHighlight,
// trailing/swipe delete → deleteHighlight) and the **combined empty-state** (one
// message when BOTH lists are empty; the Highlights header is shown only when
// there ARE highlights). Per the owner decision the sheet itself hosts the
// "➕ Bookmark this page" create action (`Key('bookmark_create')`); the reading
// bar has ONE bookmarks icon (`Key('reader_action_bookmarks')`) that opens it.
//
// Covers TC-C-SHEET-001 (two sections + dot color), TC-C-SHEET-002 (tap → close
// + jump), TC-C-SHEET-003 (highlight jump), TC-C-SHEET-004 (swipe delete +
// highlight delete), TC-C-SHEET-005 (combined empty state), TC-C-SHEET-006 (live
// rebuild), plus the create-in-sheet action (owner's S1b refinement of
// TC-C-OVL-001/002).
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/fb2/fb2_parser.dart';
import 'package:read_log/core/theme/reading_theme.dart';
import 'package:read_log/features/reader/domain/highlight.dart';
import 'package:read_log/features/reader/domain/reader_book.dart';
import 'package:read_log/features/reader/domain/reader_settings.dart';
import 'package:read_log/features/reader/domain/user_bookmark.dart';
import 'package:read_log/features/reader/presentation/cubit/reader_cubit.dart';
import 'package:read_log/features/reader/presentation/widgets/reader_bookmarks_sheet.dart';

import '../../../../helpers/fb2_fixtures.dart';
import '../../../../helpers/mocks.dart';
import '../../../../helpers/pump_app.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  late MockReaderRepository repo;
  late MockReaderSettingsStore settingsStore;
  late MockBookRepository bookRepo;
  late MockBookmarksRepository bookmarksRepo;
  late StreamController<List<UserBookmark>> bookmarksCtrl;
  late StreamController<List<Highlight>> highlightsCtrl;
  final document = Fb2Parser.parseString(fb2WarAndPeace());

  const book = ReaderBook(
    id: 7,
    title: 'War and Peace',
    author: 'Leo Tolstoy',
    filePath: 'war.fb2',
    totalChars: 90000,
    bookmarkOffset: 0,
  );

  UserBookmark bm(int id, int offset, String title) => UserBookmark(
        id: id,
        bookId: 7,
        charOffset: offset,
        title: title,
        createdAt: DateTime(2026, 6, 12, 9, id),
      );

  Highlight hl(int id, int start, int end, int colorId, String snippet) =>
      Highlight(
        id: id,
        bookId: 7,
        startOffset: start,
        endOffset: end,
        colorId: colorId,
        snippet: snippet,
        createdAt: DateTime(2026, 6, 12, 9, id),
      );

  setUp(() {
    repo = MockReaderRepository();
    settingsStore = MockReaderSettingsStore();
    bookRepo = MockBookRepository();
    bookmarksRepo = MockBookmarksRepository();
    bookmarksCtrl = StreamController<List<UserBookmark>>.broadcast();
    highlightsCtrl = StreamController<List<Highlight>>.broadcast();

    when(() => repo.getReaderBook(any())).thenAnswer((_) async => book);
    when(() => repo.readBookBytes(any()))
        .thenAnswer((_) async => Uint8List.fromList(const [1]));
    when(() => repo.saveBookmark(any(), any())).thenAnswer((_) async {});
    when(() => repo.saveConfirmedOffset(any(), any())).thenAnswer((_) async {});
    when(() => settingsStore.effectiveFor(any()))
        .thenAnswer((_) async => ReaderSettings.defaults);
    when(() => settingsStore.watchEffectiveFor(any()))
        .thenAnswer((_) => const Stream<ReaderSettings>.empty());
    when(() => settingsStore.saveForBook(any(), any()))
        .thenAnswer((_) async {});

    when(() => bookmarksRepo.watchBookmarks(any()))
        .thenAnswer((_) => bookmarksCtrl.stream);
    when(() => bookmarksRepo.watchHighlights(any()))
        .thenAnswer((_) => highlightsCtrl.stream);
    when(() => bookmarksRepo.addBookmark(any(), any(), any(), any()))
        .thenAnswer((_) async {});
    when(() => bookmarksRepo.deleteBookmark(any())).thenAnswer((_) async {});
    when(() => bookmarksRepo.deleteHighlight(any())).thenAnswer((_) async {});
  });

  tearDown(() {
    bookmarksCtrl.close();
    highlightsCtrl.close();
  });

  ReaderCubit makeCubit() => ReaderCubit(
        repository: repo,
        settingsStore: settingsStore,
        controlsStore: stubbedControlsStore(),
        bookRepository: bookRepo,
        bookmarksRepository: bookmarksRepo,
        parseRunner: (b, {required timeout}) async => document,
        clock: () => DateTime(2026, 6, 12, 9),
      );

  /// Opens [cubit] on the book, then pumps a host that exposes a button which
  /// opens the bookmarks sheet (mirrors the bar button wiring) — so each spec
  /// taps to open, exactly like production.
  Future<void> pumpHost(WidgetTester tester, ReaderCubit cubit) async {
    cubit.open(7);
    await tester.pumpAppWithCubit<ReaderCubit>(
      cubit,
      BlocBuilder<ReaderCubit, ReaderState>(
        builder: (context, state) {
          if (state is! ReaderLoaded) return const SizedBox.shrink();
          return Center(
            child: ElevatedButton(
              key: const Key('open_sheet'),
              onPressed: () => showReaderBookmarksSheet(context, cubit, state),
              child: const Text('open'),
            ),
          );
        },
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('open_sheet')));
    // Bounded pumps drive the modal-open transition + the DraggableScrollable
    // sheet's settle without pumpAndSettle (a stray ink ripple / the sheet's
    // continuous controller can keep pumpAndSettle from ever returning — the
    // reader-suite convention).
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets(
      'TC-C-SHEET-001 (S1b): the sheet lists the book\'s bookmarks by title '
      'with a Page-N position subtitle', (tester) async {
    final cubit = makeCubit();
    await pumpHost(tester, cubit);
    // Snippet-style titles (a selection bookmark label) so the row TITLE never
    // collides with the auto-derived "Page N" position SUBTITLE.
    bookmarksCtrl
        .add([bm(1, 1500, 'the quick brown'), bm(2, 6000, 'lazy dog')]);
    await tester.pump();

    await openSheet(tester);

    expect(find.text('the quick brown'), findsOneWidget);
    expect(find.text('lazy dog'), findsOneWidget);
    // The subtitle shows the 1-based page (offset 1500 → page 1; 6000 → page 3).
    expect(find.text('Page 1'), findsOneWidget);
    expect(find.text('Page 3'), findsOneWidget);
    // No highlights pushed → the Highlights header is omitted (C-S4: shown only
    // when there ARE highlights — no lone empty block under a populated list).
    expect(find.text('Highlights'), findsNothing);
    await cubit.close();
  });

  testWidgets(
      'TC-C-SHEET-005 (C-S4): a single combined empty state shows when there '
      'are no bookmarks AND no highlights', (tester) async {
    final cubit = makeCubit();
    await pumpHost(tester, cubit);
    bookmarksCtrl.add(const []);
    highlightsCtrl.add(const []);
    await tester.pump();

    await openSheet(tester);

    // ONE combined empty state (not two stacked "nothing here" blocks). The
    // create action row is still present (it's the only ListTile besides the
    // empty card). Neither section header is shown — there's nothing to head.
    expect(find.byKey(const Key('bookmarks_empty')), findsOneWidget);
    expect(find.byKey(const Key('bookmark_create')), findsOneWidget);
    expect(find.byType(Dismissible), findsNothing);
    // No second empty block, and no lone section headers over emptiness.
    expect(find.byKey(const Key('highlights_empty')), findsNothing);
    expect(find.text('Highlights'), findsNothing);
    await cubit.close();
  });

  testWidgets(
      'create (bookmark_create): "➕ Bookmark this page" calls '
      'bookmarkCurrentPage and the sheet stays open', (tester) async {
    final cubit = makeCubit();
    await pumpHost(tester, cubit);
    bookmarksCtrl.add(const []);
    await tester.pump();
    // Scroll so the current offset maps to page 2 (offset 3000 / 2285).
    cubit.onScrollOffset(3000);
    await tester.pump();

    await openSheet(tester);
    await tester.tap(find.byKey(const Key('bookmark_create')));
    await tester.pump();

    verify(() => bookmarksRepo.addBookmark(7, 3000, 'Page 2', any())).called(1);
    // The sheet stays open (so the new bookmark can appear in the list).
    expect(find.byKey(const Key('bookmark_create')), findsOneWidget);
    await cubit.close();
  });

  testWidgets(
      'create then live add: a new bookmark appears in the open sheet '
      '(TC-C-SHEET-006 live rebuild)', (tester) async {
    final cubit = makeCubit();
    await pumpHost(tester, cubit);
    bookmarksCtrl.add([bm(1, 1500, 'first mark')]);
    await tester.pump();

    await openSheet(tester);
    expect(find.text('first mark'), findsOneWidget);
    expect(find.text('second mark'), findsNothing);

    // The watch stream re-emits with a second bookmark (as a real add would).
    bookmarksCtrl.add([bm(1, 1500, 'first mark'), bm(2, 6000, 'second mark')]);
    await tester.pump(); // deliver the stream event (microtask) → cubit emit
    await tester.pump(); // rebuild the sheet's BlocBuilder

    expect(find.text('second mark'), findsOneWidget);
    await cubit.close();
  });

  testWidgets(
      'TC-C-SHEET-002 (S1b): tapping a bookmark closes the sheet and jumps',
      timeout: const Timeout(Duration(seconds: 20)), (tester) async {
    final cubit = makeCubit();
    await pumpHost(tester, cubit);
    bookmarksCtrl.add([bm(1, 6000, 'jump here')]);
    await tester.pump();

    final jumps = <int>[];
    final sub = cubit.jumpRequests.listen(jumps.add);

    await openSheet(tester);
    await tester.tap(find.text('jump here'));
    // Bounded pumps (not pumpAndSettle): the row's ink ripple + the modal-pop
    // animation never let pumpAndSettle return (the codebase convention).
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    // Sheet closed (no list row in the tree) and the jump fired to the offset.
    expect(find.text('jump here'), findsNothing);
    expect(jumps, contains(6000));
    // Fire-and-forget the teardown: awaiting a broadcast-stream cancel /
    // cubit.close() outside a pump deadlocks under the widget-test FakeAsync
    // zone (the same reason ReaderCubit.close() itself unawaits its cancels).
    unawaited(sub.cancel());
    unawaited(cubit.close());
  });

  testWidgets(
      'TC-C-SHEET-004 (S1b): the trailing delete affordance removes a bookmark',
      (tester) async {
    final cubit = makeCubit();
    await pumpHost(tester, cubit);
    bookmarksCtrl.add([bm(1, 1500, 'delete me'), bm(2, 6000, 'keep me')]);
    await tester.pump();

    await openSheet(tester);
    // The trailing delete icon directly removes the bookmark (the same
    // onDelete the swipe runs) — deterministic in a headless widget test.
    await tester.tap(find.byKey(const ValueKey('delete_bookmark_1')));
    await tester.pump();

    verify(() => bookmarksRepo.deleteBookmark(1)).called(1);
    unawaited(cubit.close());
  });

  testWidgets('TC-C-SHEET-004b (S1b): swipe-to-delete also removes a bookmark',
      (tester) async {
    final cubit = makeCubit();
    await pumpHost(tester, cubit);
    bookmarksCtrl.add([bm(1, 1500, 'swipe me'), bm(2, 6000, 'keep me')]);
    await tester.pump();

    await openSheet(tester);
    // Fling the first row out (endToStart) — velocity carries it past the
    // dismiss threshold, then bounded pumps run the dismiss animation.
    await tester.fling(find.text('swipe me'), const Offset(-500, 0), 1500);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    verify(() => bookmarksRepo.deleteBookmark(1)).called(1);
    unawaited(cubit.close());
  });

  // ----- C-S4: the Highlights section -------------------------------------

  /// Reads the fill color of the keyed highlight color dot (a `Container` with a
  /// circular `BoxDecoration`) so a spec can assert it matches `paletteColor`.
  Color dotColor(WidgetTester tester, int id) {
    final container = tester.widget<Container>(
      find.byKey(ValueKey('highlight_dot_$id')),
    );
    final decoration = container.decoration! as BoxDecoration;
    return decoration.color!;
  }

  testWidgets(
      'TC-C-SHEET-001 (C-S4): the sheet lists bookmarks + highlights in two '
      'sections, each highlight with a color dot via paletteColor',
      (tester) async {
    final cubit = makeCubit();
    await pumpHost(tester, cubit);
    bookmarksCtrl
        .add([bm(1, 1500, 'the quick brown'), bm(2, 6000, 'lazy dog')]);
    highlightsCtrl.add([
      hl(1, 2000, 2050, 0, 'quick brown'), // yellow
      hl(2, 5000, 5040, 2, 'jumps over'), // blue
    ]);
    await tester.pump();

    await openSheet(tester);

    // Both section headers present.
    expect(find.text('Bookmarks'), findsOneWidget);
    expect(find.text('Highlights'), findsOneWidget);
    // The two bookmark labels + the first highlight snippet render up-front.
    expect(find.text('the quick brown'), findsOneWidget);
    expect(find.text('lazy dog'), findsOneWidget);
    expect(find.text('quick brown'), findsOneWidget);

    // The first highlight's dot uses the single paletteColor source for the
    // active palette (default = paper / day). colorId 0 → yellow.
    const palette = ReadingPalette.paper;
    expect(dotColor(tester, 1), HighlightPalette.paletteColor(0, palette));

    // The second highlight (last row) is below the fold of the 0.6-height sheet
    // — scroll its label into view, then assert it + its colorId-2 (blue) dot.
    await tester.scrollUntilVisible(
      find.text('jumps over'),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pump();
    expect(find.text('jumps over'), findsOneWidget);
    expect(dotColor(tester, 2), HighlightPalette.paletteColor(2, palette));
    await cubit.close();
  });

  testWidgets(
      'TC-C-SHEET-003 (C-S4): tapping a highlight closes the sheet and jumps to '
      'its start offset',
      timeout: const Timeout(Duration(seconds: 20)), (tester) async {
    final cubit = makeCubit();
    await pumpHost(tester, cubit);
    highlightsCtrl.add([hl(1, 2000, 2050, 1, 'jump to me')]);
    await tester.pump();

    final jumps = <int>[];
    final sub = cubit.jumpRequests.listen(jumps.add);

    await openSheet(tester);
    await tester.tap(find.text('jump to me'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    // Sheet closed + the jump fired to the highlight's START offset (2000).
    expect(find.text('jump to me'), findsNothing);
    expect(jumps, contains(2000));
    unawaited(sub.cancel());
    unawaited(cubit.close());
  });

  testWidgets(
      'TC-C-SHEET-004 (C-S4): the trailing delete affordance removes a '
      'highlight (live)', (tester) async {
    final cubit = makeCubit();
    await pumpHost(tester, cubit);
    highlightsCtrl.add([
      hl(1, 2000, 2050, 0, 'delete me'),
      hl(2, 5000, 5040, 1, 'keep me'),
    ]);
    await tester.pump();

    await openSheet(tester);
    await tester.tap(find.byKey(const ValueKey('delete_highlight_1')));
    await tester.pump();

    verify(() => bookmarksRepo.deleteHighlight(1)).called(1);
    unawaited(cubit.close());
  });

  testWidgets(
      'TC-C-SHEET-004c (C-S4): swipe-to-delete also removes a highlight',
      (tester) async {
    final cubit = makeCubit();
    await pumpHost(tester, cubit);
    highlightsCtrl.add([
      hl(1, 2000, 2050, 0, 'swipe me'),
      hl(2, 5000, 5040, 1, 'keep me'),
    ]);
    await tester.pump();

    await openSheet(tester);
    await tester.fling(find.text('swipe me'), const Offset(-500, 0), 1500);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    verify(() => bookmarksRepo.deleteHighlight(1)).called(1);
    unawaited(cubit.close());
  });

  testWidgets(
      'TC-C-SHEET-006b (C-S4): a populated bookmarks list + empty highlights '
      'shows NO lone empty highlights block', (tester) async {
    final cubit = makeCubit();
    await pumpHost(tester, cubit);
    bookmarksCtrl.add([bm(1, 1500, 'a bookmark')]);
    highlightsCtrl.add(const []);
    await tester.pump();

    await openSheet(tester);

    // The bookmark renders; the combined empty card is NOT shown (bookmarks are
    // present); and there's no lone "no highlights" block or header.
    expect(find.text('a bookmark'), findsOneWidget);
    expect(find.byKey(const Key('bookmarks_empty')), findsNothing);
    expect(find.byKey(const Key('highlights_empty')), findsNothing);
    expect(find.text('Highlights'), findsNothing);
    await cubit.close();
  });

  testWidgets(
      'TC-C-SHEET-006c (C-S4): highlights only (no bookmarks) shows the '
      'Highlights section and no combined empty card', (tester) async {
    final cubit = makeCubit();
    await pumpHost(tester, cubit);
    bookmarksCtrl.add(const []);
    highlightsCtrl.add([hl(1, 2000, 2050, 3, 'only highlight')]);
    await tester.pump();

    await openSheet(tester);

    expect(find.text('only highlight'), findsOneWidget);
    expect(find.text('Highlights'), findsOneWidget);
    // No combined/empty bookmarks block (a highlight exists, so the sheet is not
    // empty), but the Bookmarks section is still headed (its create action is up
    // top) — only the lone empty card is suppressed.
    expect(find.byKey(const Key('bookmarks_empty')), findsNothing);
    await cubit.close();
  });
}
