// M-1 (AC-R10 / C4): the scroll → char-offset mapping must be CONTENT-ANCHORED
// — the same content position resolves to the SAME char offset regardless of
// font size / screen / orientation. The old mapping was layout-based
// (`pixels / maxScrollExtent * totalChars`): a larger font grows
// `maxScrollExtent`, so the SAME scroll-pixel reported a DIFFERENT offset →
// the saved bookmark drifted across devices/fonts. The fix anchors to the
// **top visible node's `charOffset`** (a value baked into the parsed document,
// independent of how it is laid out), so the reported offset is one of the
// node offsets and is font-independent.
//
// This drives the REAL `ReaderScreen` (real `ListView`, real scroll/layout) at
// two very different font sizes, scrolls so the SAME content node is at the
// viewport top, and asserts the cubit was handed the SAME char offset both
// times — and that the offset is always one of the document's node offsets (a
// content anchor), never an interpolated pixel ratio. A layout-based mapping
// would FAIL this: the larger-font run would report a smaller offset for the
// same node.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/core/fb2/fb2_parser.dart';
import 'package:read_log/core/theme/reading_theme.dart';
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

  // A multi-page book so there is real content to scroll through and several
  // distinct heading nodes (each carries a known `charOffset`).
  final document = Fb2Parser.parseString(fb2MultiPage(pages: 12, sections: 4));
  final bytes = Uint8List.fromList(const [1, 2, 3]);

  final book = ReaderBook(
    id: 7,
    title: 'The Long Night',
    author: 'Ada Lovelace',
    filePath: 'long.fb2',
    totalChars: document.totalChars,
    bookmarkOffset: 0,
  );

  // The set of every node char offset — the only values a content-anchored
  // mapping is allowed to report (it picks the top visible node's offset).
  final nodeOffsets = document.nodes.map((n) => n.charOffset).toSet();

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
    when(() => settingsStore.saveForBook(any(), any()))
        .thenAnswer((_) async {});
    when(() => settingsStore.saveGlobal(any())).thenAnswer((_) async {});
  });

  tearDown(() async {
    await settingsCtrl.close();
  });

  Future<Fb2Document> inlineRunner(Uint8List b, {required Duration timeout}) =>
      Future<Fb2Document>.value(document);

  ReaderCubit cubit(ReaderSettings settings) {
    when(() => settingsStore.effectiveFor(any()))
        .thenAnswer((_) async => settings);
    when(() => settingsStore.watchEffectiveFor(any()))
        .thenAnswer((_) => settingsCtrl.stream);
    return ReaderCubit(
      repository: repo,
      settingsStore: settingsStore,
      bookRepository: bookRepo,
      parseRunner: inlineRunner,
      // Persist on EVERY distinct offset (no throttle) so the test reads the
      // mapping's output directly rather than the 3s-throttled subset.
      bookmarkThrottle: Duration.zero,
    )..open(book.id);
  }

  /// Pumps the real reader at [settings] (which fixes the font size), waits for
  /// the loaded canvas, then returns the cubit so the test can scroll.
  Future<ReaderCubit> pumpReader(
    WidgetTester tester,
    ReaderSettings settings,
  ) async {
    final readerCubit = cubit(settings);
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<ReaderCubit>.value(
          value: readerCubit,
          child: const ReaderScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return readerCubit;
  }

  /// The char offset the cubit was last handed via `saveBookmark` (the value the
  /// content-anchored `_onScroll` reported). A jump forces a persist, so this is
  /// a faithful read of the mapping's output.
  int lastReportedOffset(MockReaderRepository repo) {
    final calls = verify(() => repo.saveBookmark(7, captureAny())).captured;
    return calls.last as int;
  }

  /// Scrolls the reader so the heading whose text is [headingText] is pinned to
  /// the **leading edge (top)** of the viewport — deterministically, via
  /// [Scrollable.ensureVisible] with `alignment: 0.0` (no fragile pixel nudge).
  /// After this the heading is the top-visible node, so `_onScroll` reports ITS
  /// `charOffset` regardless of font size. Returns after the listener settles.
  Future<void> scrollHeadingToTop(
    WidgetTester tester,
    String headingText,
  ) async {
    final finder = find.text(headingText);
    // Bring it into the build window first (it is lazily built), then pin it.
    await tester.scrollUntilVisible(
      finder,
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await Scrollable.ensureVisible(
      tester.element(finder),
      alignment: 0, // leading edge of the item to leading edge of the viewport
      duration: Duration.zero,
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
      'M-1: every reported scroll offset is a NODE char offset (content '
      'anchor, not a pixel-ratio interpolation)', (tester) async {
    final readerCubit = await pumpReader(tester, ReaderSettings.defaults);

    // Scroll forward a few times; each settle fires `_onScroll`.
    for (var i = 0; i < 3; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
      await tester.pumpAndSettle();
    }

    final reported =
        verify(() => repo.saveBookmark(7, captureAny())).captured.cast<int>();
    expect(reported, isNotEmpty, reason: 'scrolling must report offsets');
    for (final offset in reported) {
      expect(
        nodeOffsets.contains(offset),
        isTrue,
        reason: 'reported offset $offset must be a node charOffset (content '
            'anchor) — a pixel-ratio mapping would land between nodes',
      );
    }

    await readerCubit.close();
  });

  testWidgets(
      'M-1: the SAME content node yields the SAME char offset across font '
      'sizes (device/font-independent — AC-R10/C4)', (tester) async {
    // Find a heading node deep enough to require scrolling (Chapter 3).
    const targetHeading = 'Chapter 3';
    final targetNode = document.nodes.firstWhere(
      (n) => n is Fb2Heading && n.text.trim() == targetHeading,
    );

    // --- Run A: smallest font ------------------------------------------------
    final cubitSmall = await pumpReader(
      tester,
      ReaderSettings.defaults.copyWith(fontSizeStep: ReadingFontSizeStep.xs),
    );
    await scrollHeadingToTop(tester, targetHeading);
    final offsetSmall = lastReportedOffset(repo);
    await cubitSmall.close();

    // --- Run B: largest font (very different layout / maxScrollExtent) -------
    reset(repo);
    when(() => repo.getReaderBook(any())).thenAnswer((_) async => book);
    when(() => repo.readBookBytes(any())).thenAnswer((_) async => bytes);
    when(() => repo.saveBookmark(any(), any())).thenAnswer((_) async {});
    when(() => repo.saveConfirmedOffset(any(), any())).thenAnswer((_) async {});

    final cubitLarge = await pumpReader(
      tester,
      ReaderSettings.defaults.copyWith(fontSizeStep: ReadingFontSizeStep.xxl),
    );
    await scrollHeadingToTop(tester, targetHeading);
    final offsetLarge = lastReportedOffset(repo);
    await cubitLarge.close();

    // The mapping is content-anchored: the same node at the top reports its own
    // `charOffset` on BOTH font sizes — identical, and equal to the node's
    // offset. A layout-based mapping would report two different (pixel-ratio)
    // values here.
    expect(offsetSmall, targetNode.charOffset);
    expect(offsetLarge, targetNode.charOffset);
    expect(offsetSmall, offsetLarge);
  });
}
