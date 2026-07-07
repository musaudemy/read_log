// TC-ORIENT-001/002/003 (AC-7A + reader-polish-4 Fix B / AC-R3 +
// reader-polish-5 Fix B / AC-S2) — the reader FORCES the chosen orientation via
// SystemChrome.setPreferredOrientations, regardless of OS auto-rotate, and on
// exit RELEASES it to the system default.
//
// Headless surrogate for the device gate (AC-7B / TC-ORIENT-DEVICE): we capture
// the `SystemChrome.setPreferredOrientations` platform-channel call and assert
// the exact DeviceOrientation list per enum value (auto → all four; portrait →
// portraitUp/Down; landscape → landscapeLeft/Right) and that `dispose` releases
// the lock to an EMPTY list (reader-polish-4 Fix B / AC-R3 — Android
// `SCREEN_ORIENTATION_UNSPECIFIED`, defer to the system; the old all-four
// `FULL_USER` kept the reader's forced landscape on exit with auto-rotate OFF).
// The actual physical rotation with auto-rotate OFF is the device test.
//
// TC-ORIENT-003 (reader-polish-5 Fix B / AC-S2 — flash-on-return): on a REAL
// back-exit the empty-list orientation release now also fires INSIDE the exit
// sequence (`_settleAndCommitOnExit`), BEFORE `commitOnExit` runs and before the
// reader disposes — so the OS starts reverting while the reader is still on top
// (the dispose-only reset in polish-4 ran after the home repainted in landscape
// → the flash). Headless proves only the call ORDERING; the on-device flash
// reduction is owner-confirmed (brief async OS rotation may remain — the
// accepted Option-B caveat).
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
  /// of captured `setPreferredOrientations` calls (each as a list of the encoded
  /// `'DeviceOrientation.<name>'` strings the channel carries).
  Future<(ReaderCubit, List<List<String>>)> pumpReader(
    WidgetTester tester,
  ) async {
    final calls = <List<String>>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemChrome.setPreferredOrientations') {
          calls.add(List<String>.from(call.arguments as List));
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
    return (cubit, calls);
  }

  testWidgets(
      'TC-ORIENT-001: each orientation applies the correct '
      'setPreferredOrientations list (forces rotation)', (tester) async {
    final (cubit, calls) = await pumpReader(tester);

    calls.clear();
    await cubit.setOrientation(ReaderOrientation.portrait);
    await tester.pump();
    expect(calls.last, const [
      'DeviceOrientation.portraitUp',
      'DeviceOrientation.portraitDown',
    ]);

    calls.clear();
    await cubit.setOrientation(ReaderOrientation.landscape);
    await tester.pump();
    expect(calls.last, const [
      'DeviceOrientation.landscapeLeft',
      'DeviceOrientation.landscapeRight',
    ]);

    calls.clear();
    await cubit.setOrientation(ReaderOrientation.auto);
    await tester.pump();
    // auto → all four DeviceOrientation.values (order as the framework lists).
    expect(
      calls.last,
      containsAll(const [
        'DeviceOrientation.portraitUp',
        'DeviceOrientation.portraitDown',
        'DeviceOrientation.landscapeLeft',
        'DeviceOrientation.landscapeRight',
      ]),
    );
    expect(calls.last.length, 4);

    await cubit.close();
  });

  testWidgets(
      'TC-ORIENT-002 (AC-R3): dispose releases the orientation to the SYSTEM '
      'default (empty list), not all four — so a forced landscape does not '
      'strand the app', (tester) async {
    final (cubit, calls) = await pumpReader(tester);

    await cubit.setOrientation(ReaderOrientation.landscape);
    await tester.pump();
    // Precondition: the reader did force landscape (the orientation we must not
    // leak past exit).
    expect(calls.last, const [
      'DeviceOrientation.landscapeLeft',
      'DeviceOrientation.landscapeRight',
    ]);

    // Replace the reader with a blank page so the ReaderScreen disposes.
    calls.clear();
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    await tester.pumpAndSettle();

    // reader-polish-4 Fix B / AC-R3: the dispose apply releases the lock to an
    // EMPTY list (defer to the system), NOT all four DeviceOrientation.values.
    // With OS auto-rotate OFF, the old all-four (`FULL_USER`) would have kept
    // the forced landscape; the empty list reverts to the phone's orientation.
    expect(
      calls,
      isNotEmpty,
      reason: 'dispose must apply an orientation release',
    );
    expect(
      calls.last,
      isEmpty,
      reason: 'exit releases orientation to the system default (AC-R3)',
    );

    await cubit.close();
  });

  // ===========================================================================
  // TC-ORIENT-003 (reader-polish-5 Fix B / AC-S2): the orientation release to
  // the system default ([]) now ALSO fires inside the on-exit sequence, BEFORE
  // the confirmed-progress commit — i.e. while the reader is still the top route
  // — not only in dispose (which runs after the back-transition has revealed the
  // home in landscape → the flash). We prove the ORDERING headlessly: the commit
  // stub records a sentinel into the SAME capture timeline, and we assert an
  // EMPTY-list orientation call precedes that commit sentinel. The dispose-`[]`
  // reset runs after the pop (well after commit), so an empty reset before the
  // commit can ONLY come from `_settleAndCommitOnExit` (Fix B). The on-device
  // flash reduction itself is owner-confirmed (Option-B async caveat).
  // ===========================================================================
  testWidgets(
      'TC-ORIENT-003 (AC-S2): a real back-exit releases orientation to [] '
      'DURING the exit sequence (before commit), not only in dispose',
      (tester) async {
    final clock = _Now(DateTime(2026, 6, 9, 9));
    // Records BOTH orientation calls and a commit sentinel into one ordered
    // timeline, so we can assert the []-reset happens before the commit.
    final timeline = <List<String>>[];

    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemChrome.setPreferredOrientations') {
          timeline.add(List<String>.from(call.arguments as List));
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );
    // The commit stub drops a sentinel into the same timeline when it runs.
    when(() => bookRepo.updateCurrentPage(any(), any(), now: any(named: 'now')))
        .thenAnswer((_) async {
      timeline.add(const ['__COMMIT__']);
      return const Result.success(0);
    });

    final cubit = ReaderCubit(
      repository: repo,
      settingsStore: settingsStore,
      controlsStore: stubbedControlsStore(),
      bookRepository: bookRepo,
      bookmarksRepository: stubbedBookmarksRepository(),
      parseRunner: inlineRunner,
      clock: clock.call,
      bookmarkThrottle: Duration.zero,
    )..open(7);

    // Push the reader as a real MaterialPageRoute (the pushed-route shape
    // `context.push` makes), so a system back pops it through the framework's
    // route-pop cycle — the path that runs `_onPopInvoked` → exit sequence.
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

    // Force landscape, then dwell-read forward so the exit commits confirmed
    // progress silently (bookmark == confirmed → no Save/Keep dialog).
    await cubit.setOrientation(ReaderOrientation.landscape);
    await tester.pump();
    cubit.onScrollOffset(4500); // page 1
    clock.advance(const Duration(milliseconds: 1600)); // confirm

    timeline.clear();

    // Drive a REAL system/hardware back (the dominant exit path).
    final popped = await tester.binding.handlePopRoute();
    expect(popped, isTrue, reason: 'back handled by the route PopScope');
    await tester.pumpAndSettle();

    // The reader popped (back on home) — don't regress C-2 navigation.
    expect(find.byType(ReaderScreen), findsNothing);
    expect(find.text('open reader'), findsOneWidget);
    // C-2: confirmed progress committed exactly once (the commit sentinel).
    verify(() => bookRepo.updateCurrentPage(7, 1, now: any(named: 'now')))
        .called(1);

    final commitIndex = timeline.indexOf(const ['__COMMIT__']);
    expect(
      commitIndex,
      greaterThanOrEqualTo(0),
      reason: 'the confirmed-progress commit ran on exit',
    );
    // An EMPTY-list orientation release fired BEFORE the commit sentinel — i.e.
    // inside `_settleAndCommitOnExit` while the reader was still on top, not in
    // dispose (which runs after the pop, after the commit). This is the Fix B
    // hand-off that lets the OS revert before the home is revealed (AC-S2).
    final emptyBeforeCommit =
        timeline.sublist(0, commitIndex).any((c) => c.isEmpty);
    expect(
      emptyBeforeCommit,
      isTrue,
      reason: 'orientation released to [] during the exit sequence, '
          'before the commit (reader-polish-5 Fix B / AC-S2)',
    );

    await cubit.close();
  });
}

/// A mutable fake clock: `call()` returns the current instant; [advance] moves
/// it forward so the cubit's dwell measurement is deterministic (no real
/// timer), used by TC-ORIENT-003 to confirm a page before the back-exit.
class _Now {
  _Now(this._now);

  DateTime _now;

  DateTime call() => _now;

  void advance(Duration d) => _now = _now.add(d);
}
