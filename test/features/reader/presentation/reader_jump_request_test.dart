// TC-NAV-TOC-002 (AC-2D) — the latent "TOC doesn't scroll" bug, end-to-end.
//
// Before Task 2 `cubit.jumpToOffset` (TOC tap) moved only the page counter /
// tracker bookmark; the `ScrollController` never moved, so the canvas stayed
// put. Now `jumpToOffset` emits on `ReaderCubit.jumpRequests`, the page
// subscribes and runs `itemScrollController.scrollTo(index:)`, and the canvas
// actually scrolls to the chapter — while the `_programmaticJump` guard keeps
// the landing from ever advancing confirmed progress (a jump is navigation).
//
// (TC-NAV-TOC-001 — the cubit-level "a TOC tap emits a jump request" — lives in
// reader_cubit_test.dart; TC-NAV-RESTORE-003 — the pure topVisibleIndex rule —
// lives in reader_offset_mapping_test.dart.)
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

  Future<Fb2Document> inlineRunner(Uint8List b, {required Duration timeout}) =>
      Future<Fb2Document>.value(document);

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
      'TC-NAV-TOC-002 (AC-2D): tapping a TOC chapter scrolls the canvas to it; '
      'confirmed never advances (the jump is navigation)', (tester) async {
    final cubit = await pumpReader(tester);

    // Top of the book: Chapter 1 visible, Chapter 4 not yet.
    expect(find.text('Chapter 1'), findsOneWidget);
    expect(find.text('Chapter 4'), findsNothing);

    // Reveal the overlay, open the TOC, tap the last chapter.
    cubit.toggleOverlay();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reader_action_toc')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chapter 4').last);
    await tester.pumpAndSettle();

    // The canvas actually scrolled: Chapter 4 is now in the viewport and
    // Chapter 1 has scrolled away.
    expect(find.text('Chapter 4'), findsOneWidget);
    expect(find.text('Chapter 1'), findsNothing);

    // The logical position advanced to (≈) that chapter, but as a JUMP — so
    // confirmed progress never moved.
    final chapter4 = document.nodes.firstWhere(
      (n) => n is Fb2Heading && n.text.trim() == 'Chapter 4',
    );
    expect(cubit.currentCharOffset, chapter4.charOffset);
    expect(cubit.confirmedOffset, 0);

    await cubit.close();
  });
}
