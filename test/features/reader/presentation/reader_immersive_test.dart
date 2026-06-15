// TC-IMM-* (reader-polish-2 Task A / AC-P1/P2 + reader-polish-4 Fix A / AC-R1) —
// the reader stays FULLY immersive for the whole loaded session, applies
// immersive only AFTER the open transition completes, and only returns to
// edge-to-edge on exit (dispose).
//
// Headless surrogate for the device gate (AC-P2 open-flash + AC-R1 transition
// feel are device-tuned): we capture the `SystemChrome.setEnabledSystemUIMode`
// platform-channel calls (each carries the `SystemUiMode.<name>` string) and
// assert:
//  * TC-IMM-001 (AC-P1): toggling the controls overlay on/off NEVER switches to
//    `edgeToEdge` — every mode applied while loaded is `immersiveSticky`. The
//    overlay still toggles (its own chrome is unaffected).
//  * TC-IMM-002 (AC-P1): the per-build re-assert keeps applying `immersiveSticky`
//    after an overlay toggle (so a sticky-mode swipe-reveal is re-hidden).
//  * TC-IMM-EXIT-001 (AC-P2): dispose restores `edgeToEdge` (the rest of the app
//    is unaffected; immersive is scoped to the reader).
//  * TC-IMM-OPEN-001 (reader-polish-4 Fix A / AC-R1): pushed as a real route,
//    the reader does NOT go immersive WHILE the open transition is running — it
//    applies `immersiveSticky` only once the transition completes (the per-build
//    re-assert is gated so it can't fire mid-slide). The fully flash-free feel
//    is the device gate; this proves the route-animation-complete gating.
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

  final document = Fb2Parser.parseString(fb2WarAndPeace());
  final bytes = Uint8List.fromList(const [1, 2, 3]);

  const book = ReaderBook(
    id: 7,
    title: 'War and Peace',
    author: 'Leo Tolstoy',
    filePath: 'war.fb2',
    totalChars: 90000,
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

  /// Pushes the real ReaderScreen route and returns the cubit + a growing list
  /// of captured `setEnabledSystemUIMode` calls (each the encoded
  /// `'SystemUiMode.<name>'` string the channel carries).
  Future<(ReaderCubit, List<String>)> pumpReader(WidgetTester tester) async {
    final modes = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemChrome.setEnabledSystemUIMode') {
          modes.add(call.arguments as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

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
    return (cubit, modes);
  }

  testWidgets(
      'TC-IMM-001 (AC-P1): toggling the overlay NEVER switches to edgeToEdge; '
      'every applied mode while loaded is immersiveSticky', (tester) async {
    final (cubit, modes) = await pumpReader(tester);

    // The session started immersive.
    expect(
      modes,
      contains('SystemUiMode.immersiveSticky'),
      reason: 'reader enters immersive on load',
    );

    // Show the overlay, then hide it, pumping the per-build re-assert each time.
    modes.clear();
    cubit.toggleOverlay();
    await tester.pumpAndSettle();
    expect(
      (cubit.state as ReaderLoaded).overlayVisible,
      isTrue,
      reason: 'overlay toggled ON (its own chrome is unaffected)',
    );

    cubit.toggleOverlay();
    await tester.pumpAndSettle();
    expect((cubit.state as ReaderLoaded).overlayVisible, isFalse);

    // The crux of AC-P1: across both overlay toggles, the reader NEVER switched
    // the system UI back to edge-to-edge (the old "restore bars while overlay
    // shows" behaviour). Every mode it applied is immersiveSticky.
    expect(
      modes,
      isNot(contains('SystemUiMode.edgeToEdge')),
      reason: 'system bars must stay hidden while the overlay shows/hides',
    );
    for (final m in modes) {
      expect(m, 'SystemUiMode.immersiveSticky', reason: 'all=$modes');
    }

    await cubit.close();
  });

  testWidgets(
      'TC-IMM-002 (AC-P1): immersiveSticky is RE-ASSERTED after an overlay '
      'toggle (re-hides a sticky swipe-reveal)', (tester) async {
    final (cubit, modes) = await pumpReader(tester);

    modes.clear();
    cubit.toggleOverlay();
    await tester.pumpAndSettle();

    // The per-build post-frame callback re-applied immersiveSticky after the
    // overlay-driven rebuild (so a transient swipe-reveal of the bars is hidden
    // again). It is applied at least once and only ever immersiveSticky.
    expect(modes, contains('SystemUiMode.immersiveSticky'));
    expect(modes, isNot(contains('SystemUiMode.edgeToEdge')));

    await cubit.close();
  });

  testWidgets(
      'TC-IMM-EXIT-001 (AC-P2): dispose restores edgeToEdge (immersive is '
      'scoped to the reader)', (tester) async {
    final (cubit, modes) = await pumpReader(tester);

    // Replace the reader with a blank page so the ReaderScreen disposes.
    modes.clear();
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    await tester.pumpAndSettle();

    // The dispose path returned the rest of the app to normal edge-to-edge.
    expect(
      modes.last,
      'SystemUiMode.edgeToEdge',
      reason: 'leaving the reader must restore the normal system UI',
    );

    await cubit.close();
  });

  testWidgets(
      'TC-IMM-OPEN-001 (AC-R1): immersive is NOT applied while the open '
      'transition runs — only after it completes', (tester) async {
    final modes = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemChrome.setEnabledSystemUIMode') {
          modes.add(call.arguments as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

    final cubit = ReaderCubit(
      repository: repo,
      settingsStore: settingsStore,
      controlsStore: stubbedControlsStore(),
      bookRepository: bookRepo,
      bookmarksRepository: stubbedBookmarksRepository(),
      parseRunner: inlineRunner,
      bookmarkThrottle: Duration.zero,
    )..open(7);

    // A home screen that PUSHES the reader as a real MaterialPageRoute, so the
    // reader route has a genuine reveal animation (the thing Fix A gates on).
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

    // Start the push and step the transition WITHOUT settling it. After one
    // build frame + a short pump the route's reveal animation is mid-flight
    // (status == forward, not completed), so Fix A must NOT have hidden the bars
    // yet — neither from the deferred _scheduleImmersive listener nor from the
    // per-build re-assert (which is gated on _immersiveApplied — AC-R1).
    modes.clear();
    await tester.tap(find.text('open reader'));
    await tester
        .pump(); // build the pushed route (initState schedules the hook)
    await tester.pump(const Duration(milliseconds: 50)); // mid-transition
    expect(
      modes,
      isEmpty,
      reason: 'no system-UI change during the open transition (AC-R1) — bars '
          'stay visible until the slide completes',
    );

    // Let the transition finish: now immersive is applied exactly once.
    await tester.pumpAndSettle();
    expect(
      modes,
      contains('SystemUiMode.immersiveSticky'),
      reason: 'immersive is applied once the open transition completes (AC-R1)',
    );
    expect(
      modes,
      isNot(contains('SystemUiMode.edgeToEdge')),
      reason: 'opening the reader never restores the bars',
    );

    await cubit.close();
  });
}
