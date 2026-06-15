// TC-LAZY (AC-NF4 headless surrogate) — REWRITE for the `ScrollablePositionedList`.
//
// The device p95-frame ship gate (TC-R9-INT-001) is deferred to the
// integration_test timeline (real frame timing can't run headless). Here we
// assert the structural invariant that makes that gate achievable on the NEW
// mechanism: the reader's `ScrollablePositionedList` over `doc.nodes` builds
// ONLY a small viewport's worth of nodes (never every node at once — the
// eager-build OOM/jank risk), keeps `itemCount == nodes.length` (R-F so Task 2's
// `nodes[index]` addressing holds), and does NOT balloon its build window across
// repeated fling-scrolls (AC-2C "no growing load delay").
//
// The OLD version built a raw `ListView.builder` and counted `built` — it would
// NOT catch a regression once the reader uses SPL. This drives the REAL reader.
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
import 'package:read_log/features/reader/presentation/widgets/reader_node_view.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../helpers/fb2_fixtures.dart';
import '../../../helpers/mocks.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  late MockReaderRepository repo;
  late MockReaderSettingsStore settingsStore;
  late MockBookRepository bookRepo;
  late StreamController<ReaderSettings> settingsCtrl;

  // A large body (~600 paragraphs → a multi-page synthetic book) so a non-lazy
  // build would materialise hundreds of nodes.
  final largeDoc = () {
    final paragraphs = StringBuffer('<body><section><title><p>Big</p></title>');
    for (var i = 0; i < 600; i++) {
      paragraphs.write(
        '<p>Paragraph $i — a sentence of reading content to fill the page.</p>',
      );
    }
    paragraphs.write('</section></body>');
    return Fb2Parser.parseString(
      fb2Envelope(
        description: titleInfo(bookTitle: 'Big Book', lastName: 'Author'),
        body: paragraphs.toString(),
      ),
    );
  }();
  final bytes = Uint8List.fromList(const [1, 2, 3]);

  setUp(() {
    repo = MockReaderRepository();
    settingsStore = MockReaderSettingsStore();
    bookRepo = MockBookRepository();
    settingsCtrl = StreamController<ReaderSettings>.broadcast();

    final book = ReaderBook(
      id: 7,
      title: 'Big Book',
      author: 'Author',
      filePath: 'big.fb2',
      totalChars: largeDoc.totalChars,
      bookmarkOffset: 0,
    );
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
      Future<Fb2Document>.value(largeDoc);

  Future<ReaderCubit> pumpReader(WidgetTester tester) async {
    final cubit = ReaderCubit(
      repository: repo,
      settingsStore: settingsStore,
      controlsStore: stubbedControlsStore(),
      bookRepository: bookRepo,
      bookmarksRepository: stubbedBookmarksRepository(),
      parseRunner: inlineRunner,
      bookmarkThrottle: Duration.zero,
    )..open(7);
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<ReaderCubit>.value(
          value: cubit,
          child: const ReaderScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return cubit;
  }

  testWidgets(
      'TC-LAZY: the reader renders a ScrollablePositionedList (not a bare '
      'ListView.builder) with itemCount == nodes.length and a lazy build window',
      (tester) async {
    expect(largeDoc.nodes.length, greaterThan(500));
    final cubit = await pumpReader(tester);

    // It is the real SPL, not a bare ListView.builder.
    expect(find.byType(ScrollablePositionedList), findsOneWidget);

    // R-F: itemCount == nodes.length (1:1 addressing for Task 2).
    final spl = tester.widget<ScrollablePositionedList>(
      find.byType(ScrollablePositionedList),
    );
    expect(spl.itemCount, largeDoc.nodes.length);

    // Lazy: only a small viewport's worth of node views are materialised.
    final built = find.byType(Fb2NodeView).evaluate().length;
    expect(
      built,
      lessThan(largeDoc.nodes.length),
      reason: 'must NOT build every node at once (AC-PERF lazy)',
    );
    expect(built, lessThan(100));

    await cubit.close();
  });

  testWidgets(
      'TC-LAZY: repeated fling-scrolls do not balloon the build window and '
      'throw nothing (no growing-jank surrogate — AC-2C)', (tester) async {
    final cubit = await pumpReader(tester);
    final scrollable = find.byType(Scrollable).first;

    for (var i = 0; i < 3; i++) {
      await tester.fling(scrollable, const Offset(0, -1200), 1000);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // The materialised-node count stays bounded after each fling (a deep
      // scroll must not balloon the build window).
      expect(find.byType(Fb2NodeView).evaluate().length, lessThan(100));
    }

    await cubit.close();
  });

  testWidgets('large image-heavy doc renders without exception (smoke)',
      (tester) async {
    final doc = Fb2Parser.parseString(fb2ImageHeavy(images: 20));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 600,
            child: ScrollablePositionedList.builder(
              itemCount: doc.nodes.length,
              itemBuilder: (context, i) => Fb2NodeView(
                node: doc.nodes[i],
                colors: ReadingThemeColors.night,
                family: ReadingFontFamily.sans,
                step: ReadingFontSizeStep.lg,
                binaries: doc.binaries,
                palette: ReadingPalette.night,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
