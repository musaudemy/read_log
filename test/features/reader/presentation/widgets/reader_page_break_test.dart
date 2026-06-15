// Task 3 — page-break delimiters (AC-3) + the R-F 1:1 invariant.
//
// TC-DELIM-001: a node that STARTS a new synthetic page renders a ReaderPageBreak
//   inside its list item (ReaderListItem); a non-boundary node does not.
// TC-DELIM-002: ReaderPageBreak shows the divider (readingDivider) + the correct
//   "Page N" label; renders under both palettes without exception.
// TC-DELIM-003: the reader's ScrollablePositionedList has itemCount ==
//   nodes.length — the break never becomes its own list item (R-F).
// TC-DELIM-004: the first node (index 0) renders NO page break above it.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/core/fb2/fb2_parser.dart';
import 'package:read_log/core/fb2/synthetic_pages.dart';
import 'package:read_log/core/theme/reading_theme.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/features/reader/domain/reader_book.dart';
import 'package:read_log/features/reader/domain/reader_settings.dart';
import 'package:read_log/features/reader/presentation/cubit/reader_cubit.dart';
import 'package:read_log/features/reader/presentation/pages/reader_page.dart';
import 'package:read_log/features/reader/presentation/widgets/reader_list_item.dart';
import 'package:read_log/features/reader/presentation/widgets/reader_page_break.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../../helpers/fb2_fixtures.dart';
import '../../../../helpers/mocks.dart';
import '../../../../helpers/pump_app.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  // A multi-page book so adjacent nodes straddle synthetic-page boundaries.
  final document = Fb2Parser.parseString(fb2MultiPage(pages: 8, sections: 4));
  final nodes = document.nodes;
  final totalChars = document.totalChars;

  int pageOf(int i) =>
      SyntheticPages.pageForOffset(nodes[i].charOffset, totalChars: totalChars);

  /// Pumps a single [ReaderListItem] for node [index].
  Future<void> pumpItem(WidgetTester tester, int index) async {
    await tester.pumpApp(
      SizedBox(
        height: 600,
        child: SingleChildScrollView(
          child: ReaderListItem(
            nodes: nodes,
            index: index,
            totalChars: totalChars,
            colors: ReadingThemeColors.paper,
            family: ReadingFontFamily.serif,
            step: ReadingFontSizeStep.md,
            binaries: document.binaries,
            palette: ReadingPalette.paper,
          ),
        ),
      ),
    );
  }

  testWidgets(
      'TC-DELIM-001: a page-boundary node renders a ReaderPageBreak; a '
      'non-boundary node does not', (tester) async {
    // Find a boundary index i (page rose vs i-1) and a non-boundary index j.
    var boundary = -1;
    var nonBoundary = -1;
    for (var i = 1; i < nodes.length; i++) {
      if (boundary == -1 && pageOf(i) > pageOf(i - 1)) boundary = i;
      if (nonBoundary == -1 && pageOf(i) == pageOf(i - 1)) nonBoundary = i;
    }
    expect(boundary, greaterThan(0), reason: 'fixture must have a boundary');
    expect(nonBoundary, greaterThan(0), reason: 'fixture must have a non-bnd');

    await pumpItem(tester, boundary);
    expect(find.byType(ReaderPageBreak), findsOneWidget);
    // The label is the 1-based page of the boundary node.
    expect(find.text('Page ${pageOf(boundary) + 1}'), findsOneWidget);

    await pumpItem(tester, nonBoundary);
    expect(find.byType(ReaderPageBreak), findsNothing);
  });

  testWidgets(
      'TC-DELIM-002: ReaderPageBreak shows a readingDivider rule + the correct '
      '"Page N" label and renders under both palettes', (tester) async {
    for (final colors in const [
      ReadingThemeColors.paper,
      ReadingThemeColors.night,
    ]) {
      // 0-based page 7 → label "Page 8" (the 8th page).
      await tester.pumpApp(ReaderPageBreak(page: 7, colors: colors));
      expect(find.text('Page 8'), findsOneWidget);
      // A Divider using the reading-divider token is present.
      final dividers = tester.widgetList<Divider>(find.byType(Divider));
      expect(dividers, isNotEmpty);
      expect(
        dividers.every((d) => d.color == colors.readingDivider),
        isTrue,
        reason: 'divider uses the readingDivider token',
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('TC-DELIM-004: the first node (index 0) renders NO page break',
      (tester) async {
    await pumpItem(tester, 0);
    expect(find.byType(ReaderPageBreak), findsNothing);
  });

  // ---------------------------------------------------------------------------
  // fb2-rich-formatting Round 2 — the no-indent RULE (AC-F1). ReaderListItem is
  // the one place with nodes[index] AND nodes[index-1], so it computes whether a
  // body paragraph's first-line indent is suppressed (opening paragraph). The
  // indent surfaces as a leading WidgetSpan on the body Text.rich; suppression
  // drops it. (The indent mechanics themselves are in reader_node_widgets_test.)
  // ---------------------------------------------------------------------------
  group('No-indent rule (TC-FMT-BODY-INDENT-RULE / AC-F1)', () {
    /// Whether the body paragraph rendered for [index] carries a leading
    /// first-line-indent WidgetSpan (true) or is suppressed (false).
    Future<bool> hasIndent(
      WidgetTester tester,
      List<Fb2Node> ns,
      int index,
      int total,
      Map<String, Uint8List> bins,
    ) async {
      await tester.pumpApp(
        SizedBox(
          height: 600,
          child: SingleChildScrollView(
            child: ReaderListItem(
              nodes: ns,
              index: index,
              totalChars: total,
              colors: ReadingThemeColors.paper,
              family: ReadingFontFamily.serif,
              step: ReadingFontSizeStep.md,
              binaries: bins,
              palette: ReadingPalette.paper,
            ),
          ),
        ),
      );
      // The body paragraph is the Text carrying a rich textSpan.
      final rich = tester
          .widgetList<Text>(find.byType(Text))
          .firstWhere((t) => t.textSpan != null);
      final first = (rich.textSpan! as TextSpan).children!.first;
      return first is WidgetSpan;
    }

    testWidgets(
        'index 0 (book start) + the body paragraph after a heading are '
        'NOT indented; a mid-block body paragraph IS', (tester) async {
      // fb2MultiPage: each section is Heading then 3 body <p>s. So index 0 is a
      // heading; index 1 is the body right after it (suppress); index 2/3 are
      // mid-block body (indent).
      expect(nodes[0], isA<Fb2Heading>());
      expect(nodes[1], isA<Fb2Paragraph>());

      // After a heading → suppressed.
      expect(
        await hasIndent(tester, nodes, 1, totalChars, document.binaries),
        isFalse,
        reason: 'the first body paragraph after a heading is not indented',
      );

      // A later body paragraph in the same block → indented. Find two
      // consecutive body paragraphs (neither preceded by a heading/empty-line).
      var mid = -1;
      for (var i = 2; i < nodes.length; i++) {
        if (nodes[i] is Fb2Paragraph &&
            (nodes[i] as Fb2Paragraph).runs.isNotEmpty &&
            nodes[i - 1] is Fb2Paragraph &&
            (nodes[i - 1] as Fb2Paragraph).runs.isNotEmpty) {
          mid = i;
          break;
        }
      }
      expect(mid, greaterThan(0), reason: 'fixture has a mid-block paragraph');
      expect(
        await hasIndent(tester, nodes, mid, totalChars, document.binaries),
        isTrue,
        reason: 'a mid-block body paragraph keeps its first-line indent',
      );
    });

    testWidgets('the body paragraph after an <empty-line> is NOT indented',
        (tester) async {
      // fb2Degradations has an <empty-line/> (an empty-runs body paragraph)
      // followed by content; find the first non-empty body paragraph whose
      // predecessor is an empty-runs paragraph.
      final doc = Fb2Parser.parseString(fb2Degradations());
      final ns = doc.nodes;
      var after = -1;
      for (var i = 1; i < ns.length; i++) {
        final prev = ns[i - 1];
        if (ns[i] is Fb2Paragraph &&
            (ns[i] as Fb2Paragraph).runs.isNotEmpty &&
            prev is Fb2Paragraph &&
            prev.runs.isEmpty) {
          after = i;
          break;
        }
      }
      expect(after, greaterThan(0), reason: 'fixture has an empty-line break');
      expect(
        await hasIndent(tester, ns, after, doc.totalChars, doc.binaries),
        isFalse,
        reason: 'the paragraph after an <empty-line> separator is not indented',
      );
    });
  });

  // ---------------------------------------------------------------------------
  // TC-DELIM-003 — itemCount == nodes.length on the REAL reader list (R-F).
  // ---------------------------------------------------------------------------
  group('TC-DELIM-003 (R-F): itemCount == nodes.length', () {
    late MockReaderRepository repo;
    late MockReaderSettingsStore settingsStore;
    late MockBookRepository bookRepo;
    late StreamController<ReaderSettings> settingsCtrl;

    setUp(() {
      repo = MockReaderRepository();
      settingsStore = MockReaderSettingsStore();
      bookRepo = MockBookRepository();
      settingsCtrl = StreamController<ReaderSettings>.broadcast();

      when(() => repo.getReaderBook(any())).thenAnswer(
        (_) async => ReaderBook(
          id: 7,
          title: 'The Long Night',
          author: 'Ada Lovelace',
          filePath: 'long.fb2',
          totalChars: totalChars,
          bookmarkOffset: 0,
        ),
      );
      when(() => repo.readBookBytes(any()))
          .thenAnswer((_) async => Uint8List.fromList(const [1, 2, 3]));
      when(() => repo.saveBookmark(any(), any())).thenAnswer((_) async {});
      when(() => repo.saveConfirmedOffset(any(), any()))
          .thenAnswer((_) async {});
      when(
        () => bookRepo.updateCurrentPage(any(), any(), now: any(named: 'now')),
      ).thenAnswer((_) async => const Result.success(0));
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

    Future<Fb2Document> inlineRunner(
      Uint8List b, {
      required Duration timeout,
    }) =>
        Future<Fb2Document>.value(document);

    testWidgets('the SPL itemCount equals nodes.length', (tester) async {
      final cubit = ReaderCubit(
        repository: repo,
        settingsStore: settingsStore,
        controlsStore: stubbedControlsStore(),
        bookRepository: bookRepo,
        bookmarksRepository: stubbedBookmarksRepository(),
        parseRunner: inlineRunner,
        clock: () => DateTime(2026, 6, 5, 9),
      )..open(7);

      await tester.pumpApp(
        BlocProvider<ReaderCubit>.value(
          value: cubit,
          child: const ReaderScreen(),
        ),
        wrapInScaffold: false,
      );
      // Bounded pumps (the SPL re-notifies every frame; never pumpAndSettle).
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      final spl = tester.widget<ScrollablePositionedList>(
        find.byType(ScrollablePositionedList),
      );
      expect(
        spl.itemCount,
        document.nodes.length,
        reason: 'the page break must be INSIDE a node item, not its own item',
      );

      await cubit.close();
    });
  });
}
