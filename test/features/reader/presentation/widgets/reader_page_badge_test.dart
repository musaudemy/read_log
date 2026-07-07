// Task 4 — the transient top-left page badge (AC-4A / AC-4B).
//
// TC-BADGE-001: the badge exists in the canvas Stack and is HIDDEN at rest
//   (AnimatedOpacity.opacity == 0); the persistent progress label is gone (AC-4A).
// TC-BADGE-002: on a FORWARD page-boundary crossing the badge appears (opacity >
//   0), top-left, showing `p.X / N`.
// TC-BADGE-003: it re-appears + updates on a BACKWARD crossing and on a JUMP
//   (driver is `pageChanges`, which carries direction + isJump).
// TC-BADGE-004: it auto-hides ~kReaderBadgeHoldDuration after the last change,
//   and a second change before the timer elapses RESETS the timer.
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
import 'package:read_log/features/reader/presentation/widgets/reader_page_badge.dart';

import '../../../../helpers/fb2_fixtures.dart';
import '../../../../helpers/mocks.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  late MockReaderRepository repo;
  late MockReaderSettingsStore settingsStore;
  late MockBookRepository bookRepo;
  late StreamController<ReaderSettings> settingsCtrl;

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
        clock: () => DateTime(2026, 6, 5, 9),
        bookmarkThrottle: Duration.zero,
      )..open(7);

  /// Pumps the real reader route (bounded pumps — the SPL re-notifies every
  /// frame, so `pumpAndSettle` would spin). Returns after the loaded canvas.
  Future<void> pumpReader(WidgetTester tester, ReaderCubit cubit) async {
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<ReaderCubit>.value(
          value: cubit,
          child: const ReaderScreen(),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  double badgeOpacity(WidgetTester tester) => tester
      .widget<AnimatedOpacity>(find.byKey(const Key('reader_page_badge')))
      .opacity;

  String badgeText(WidgetTester tester) => tester
      .widget<Text>(find.byKey(const Key('reader_page_badge_label')))
      .data!;

  testWidgets(
      'TC-BADGE-001: the badge exists in the canvas Stack, hidden at rest; the '
      'progress label is gone (AC-4A)', (tester) async {
    final cubit = makeCubit();
    await pumpReader(tester, cubit);

    // The badge widget is present but fully transparent (no change yet).
    expect(find.byKey(const Key('reader_page_badge')), findsOneWidget);
    expect(badgeOpacity(tester), 0);
    // AC-4A cross-check: no persistent progress label anywhere.
    expect(find.byKey(const Key('reader_progress_label')), findsNothing);

    await cubit.close();
  });

  testWidgets(
      'TC-BADGE-002: a forward page-boundary crossing shows the badge with '
      '`p.X / N`', (tester) async {
    final cubit = makeCubit();
    await pumpReader(tester, cubit);

    cubit.onScrollOffset(4500); // char 4500 → page index 1 → display "p.2"
    await tester.pump(); // animate the opacity in (start)
    await tester.pump(const Duration(milliseconds: 250)); // finish fade-in

    expect(badgeOpacity(tester), greaterThan(0));
    final loaded = cubit.state as ReaderLoaded;
    expect(badgeText(tester), 'p.2 / ${loaded.totalPages}');

    await cubit.close();
  });

  testWidgets(
      'TC-BADGE-003: the badge re-appears + updates on a BACKWARD crossing and '
      'on a JUMP', (tester) async {
    final cubit = makeCubit();
    await pumpReader(tester, cubit);
    final total = (cubit.state as ReaderLoaded).totalPages;

    // Forward to page index 3 first.
    cubit.onScrollOffset(7500); // page index 3
    await tester.pump(const Duration(milliseconds: 250));
    expect(badgeText(tester), 'p.4 / $total');

    // Backward crossing to page index 1.
    cubit.onScrollOffset(3000); // page index 1
    await tester.pump(const Duration(milliseconds: 250));
    expect(badgeOpacity(tester), greaterThan(0));
    expect(badgeText(tester), 'p.2 / $total');

    // A jump (isJump:true) — the badge still fires (driver is pageChanges).
    cubit.jumpToOffset(60000); // page index 26
    await tester.pump(const Duration(milliseconds: 250));
    expect(badgeOpacity(tester), greaterThan(0));
    expect(badgeText(tester), 'p.27 / $total');

    await cubit.close();
  });

  testWidgets(
      'TC-BADGE-004: the badge auto-hides after kReaderBadgeHoldDuration; a '
      'second change resets the hold timer', (tester) async {
    final cubit = makeCubit();
    await pumpReader(tester, cubit);

    cubit.onScrollOffset(4500); // page 1
    await tester.pump(const Duration(milliseconds: 250));
    expect(badgeOpacity(tester), greaterThan(0));

    // Let the hold elapse + the fade-out finish → hidden.
    await tester.pump(kReaderBadgeHoldDuration);
    await tester.pump(kReaderBadgeFadeDuration);
    expect(badgeOpacity(tester), 0);

    // Timer-reset: two changes 800 ms apart (each < the hold) keep it visible
    // past a single hold window, then it hides one hold after the LAST change.
    cubit.onScrollOffset(6000); // page 3
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 800));
    cubit.onScrollOffset(9000); // page 4 — resets the hold timer
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 800));
    expect(
      badgeOpacity(tester),
      greaterThan(0),
      reason: 'still visible — the 2nd change reset the hold timer',
    );

    await tester.pump(kReaderBadgeHoldDuration);
    await tester.pump(kReaderBadgeFadeDuration);
    expect(badgeOpacity(tester), 0);

    await cubit.close();
  });
}
