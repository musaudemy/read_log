// Runtime tap-dispatch specs — Epic A / A2 (TC-A-TAP-001..003, AC-A2b) + the
// P2 unconfigured-tap fallback (TC-P2-001..003).
//
// The bare canvas-tap `toggleOverlay` is replaced by a cell-based dispatch: a
// tap at local (dx,dy) → `cellForLocal` over the FULL canvas tap box →
// `config.actionForCell(index, isDouble:)` → `dispatcher.dispatch`. The double-
// tap recognizer is armed ONLY when some cell has a non-none double action (so
// the default single-tap stays INSTANT). Selection mode suppresses ALL tap
// actions. The user can never be locked out of the overlay: a single tap on any
// UNCONFIGURED cell falls back to `toggleControls` (the P2 fallback), so the
// controls are always summonable even when no cell maps to show-controls.
//
// These drive the REAL `ReaderScreen` (pumped in a MaterialApp) so the
// GestureDetector + Stack are exactly production. The default 800×600 surface
// makes the canvas tap box 800×600 (no SafeArea inset in tests), so for a 10×9
// grid each cell is 80×66.67; the center cell (col 5, row 4 → index 45) spans
// x∈[400,480), y∈[266.67,333.33) → a tap at (440, 300) hits it.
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
import 'package:read_log/features/reader/domain/reader_action.dart';
import 'package:read_log/features/reader/domain/reader_book.dart';
import 'package:read_log/features/reader/domain/reader_controls_config.dart';
import 'package:read_log/features/reader/domain/reader_settings.dart';
import 'package:read_log/features/reader/presentation/cubit/reader_cubit.dart';
import 'package:read_log/features/reader/presentation/pages/reader_page.dart';

import '../../../helpers/fb2_fixtures.dart';
import '../../../helpers/mocks.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  late MockReaderRepository repo;
  late MockReaderSettingsStore settingsStore;
  late MockReaderControlsStore controlsStore;
  late MockBookRepository bookRepo;
  late StreamController<ReaderSettings> settingsCtrl;
  late StreamController<ReaderControlsConfig> controlsCtrl;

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

  // The center cell of the default 10×9 grid over an 800×600 tap box.
  const Offset centerTap = Offset(440, 300);

  setUp(() {
    repo = MockReaderRepository();
    settingsStore = MockReaderSettingsStore();
    controlsStore = MockReaderControlsStore();
    bookRepo = MockBookRepository();
    settingsCtrl = StreamController<ReaderSettings>.broadcast();
    controlsCtrl = StreamController<ReaderControlsConfig>.broadcast();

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
    when(() => controlsStore.watch()).thenAnswer((_) => controlsCtrl.stream);
    when(() => controlsStore.save(any())).thenAnswer((invocation) async {
      controlsCtrl
          .add(invocation.positionalArguments.first as ReaderControlsConfig);
    });
  });

  tearDown(() async {
    await settingsCtrl.close();
    await controlsCtrl.close();
  });

  Future<Fb2Document> inlineRunner(Uint8List b, {required Duration timeout}) =>
      Future<Fb2Document>.value(document);

  ReaderCubit makeCubit() => ReaderCubit(
        repository: repo,
        settingsStore: settingsStore,
        controlsStore: controlsStore,
        bookRepository: bookRepo,
        bookmarksRepository: stubbedBookmarksRepository(),
        parseRunner: inlineRunner,
        clock: () => DateTime(2026, 6, 5, 9),
      )..open(book.id);

  /// Pumps the real reader and seeds [controls] on the watch stream.
  Future<ReaderCubit> pumpReader(
    WidgetTester tester, {
    ReaderControlsConfig? controls,
  }) async {
    final cubit = makeCubit();
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<ReaderCubit>.value(
          value: cubit,
          child: const ReaderScreen(),
        ),
      ),
    );
    controlsCtrl.add(controls ?? ReaderControlsConfig.defaults());
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 30));
    }
    return cubit;
  }

  ReaderLoaded loaded(ReaderCubit cubit) => cubit.state as ReaderLoaded;

  /// Pumps a couple of frames so a cubit state mutation propagates through the
  /// `BlocConsumer` rebuild (the listener fires on a microtask; the reader also
  /// schedules post-frame callbacks each build).
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump();
  }

  // A config where the center cell single = [single], double = [double].
  ReaderControlsConfig centerCell({
    required ReaderAction single,
    ReaderAction double = ReaderAction.none,
  }) {
    final defaults = ReaderControlsConfig.defaults();
    final center = ReaderControlsConfig.centerIndex(
      defaults.tapGridColumns,
      defaults.tapGridRows,
    );
    final singles = List<ReaderAction>.of(defaults.tapSingleActions)
      ..[center] = single;
    final doubles = List<ReaderAction>.of(defaults.tapDoubleActions)
      ..[center] = double;
    return defaults.copyWith(
      tapSingleActions: singles,
      tapDoubleActions: doubles,
    );
  }

  // ===========================================================================
  // Single vs double dispatch + armed-only latency.
  // ===========================================================================

  testWidgets(
      'TC-A-TAP-001: a single-action cell fires INSTANTLY (no double-tap '
      'delay) — default center tap reveals controls on the first tap',
      (tester) async {
    // Default config: center single = toggleControls, every double = none → the
    // detector arms only onTapUp (no onDoubleTap), so the tap is instant.
    final cubit = await pumpReader(tester);
    expect(loaded(cubit).overlayVisible, isFalse);

    await tester.tapAt(centerTap);
    await tester.pump(); // a SINGLE pump — NOT waiting out a double-tap timer.

    expect(
      loaded(cubit).overlayVisible,
      isTrue,
      reason: 'single-only cell fires on onTapUp, not after a ~300ms timeout',
    );

    await cubit.close();
    await tester.pump();
  });

  testWidgets(
      'TC-A-TAP-002: a double-armed cell distinguishes single vs double action',
      (tester) async {
    // Center single = scrollDown (a no-op on overlay/palette), double =
    // toggleDayNight. The cell has a non-none double → onDoubleTap is armed.
    final cubit = await pumpReader(
      tester,
      controls: centerCell(
        single: ReaderAction.scrollDown,
        double: ReaderAction.toggleDayNight,
      ),
    );
    expect(loaded(cubit).settings.palette, ReadingPalette.paper);

    // (a) A lone tap, after the double-tap window elapses → the SINGLE action
    // (scrollDown) runs; the palette is untouched (no day/night flip).
    await tester.tapAt(centerTap);
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      loaded(cubit).settings.palette,
      ReadingPalette.paper,
      reason: 'a lone tap runs the single action, never the double',
    );

    // (b) Two quick taps → the DOUBLE action (toggleDayNight) flips the palette.
    await tester.tapAt(centerTap);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(centerTap);
    await tester.pump(const Duration(milliseconds: 50));
    expect(
      loaded(cubit).settings.palette,
      ReadingPalette.night,
      reason: 'a quick double-tap runs the double action (day↔night)',
    );

    await cubit.close();
    await tester.pump();
  });

  // ===========================================================================
  // Selection mode suppresses ALL taps.
  // ===========================================================================

  testWidgets('TC-A-TAP-003: selection mode suppresses ALL tap actions',
      (tester) async {
    final cubit = await pumpReader(tester);
    cubit.enterSelectionMode();
    await settle(tester);
    expect(loaded(cubit).selectionMode, isTrue);
    expect(loaded(cubit).overlayVisible, isFalse);

    // The center cell maps to toggleControls; a tap in selection mode is inert.
    await tester.tapAt(centerTap);
    await settle(tester);
    expect(
      loaded(cubit).overlayVisible,
      isFalse,
      reason: 'taps do nothing while selecting text',
    );

    await cubit.close();
    await tester.pump();
  });

  // ===========================================================================
  // P2 / AC-P2: an UNCONFIGURED single-tap toggles the bar (restoring the
  // pre-Epic-A "tap anywhere" behaviour); assigned actions still run; a
  // double-tap `none` stays a true no-op.
  // ===========================================================================

  testWidgets(
      'TC-P2-001: a single tap on an UNCONFIGURED (none) cell toggles the bar',
      (tester) async {
    // Every cell is none → with the default map only the center toggles, but
    // here even an off-center cell (no assignment) toggles via the P2 fallback.
    final defaults = ReaderControlsConfig.defaults();
    final allNone = defaults.copyWith(
      tapSingleActions: ReaderControlsConfig.defaultDoubleMap(
        defaults.tapGridColumns,
        defaults.tapGridRows,
      ),
      tapDoubleActions: ReaderControlsConfig.defaultDoubleMap(
        defaults.tapGridColumns,
        defaults.tapGridRows,
      ),
    );
    final cubit = await pumpReader(tester, controls: allNone);
    expect(loaded(cubit).overlayVisible, isFalse);

    // A tap on a left-edge cell well BELOW the top bar (unconfigured) toggles
    // the bar ON via the P2 fallback. (Kept below the bar so the second tap also
    // lands on the canvas, not the revealed overlay chrome.)
    const bodyTap = Offset(20, 300);
    await tester.tapAt(bodyTap);
    await settle(tester);
    expect(
      loaded(cubit).overlayVisible,
      isTrue,
      reason: 'an unconfigured single tap falls back to toggleControls',
    );

    // Tapping again toggles it back OFF (a genuine toggle).
    await tester.tapAt(bodyTap);
    await settle(tester);
    expect(loaded(cubit).overlayVisible, isFalse);

    await cubit.close();
    await tester.pump();
  });

  testWidgets(
      'TC-P2-002: an ASSIGNED single-tap action still runs (no fallback)',
      (tester) async {
    // Center single = toggleDayNight (an explicit assignment) → it runs, NOT the
    // toggleControls fallback (the overlay stays hidden, the palette flips).
    final cubit = await pumpReader(
      tester,
      controls: centerCell(single: ReaderAction.toggleDayNight),
    );
    expect(loaded(cubit).settings.palette, ReadingPalette.paper);
    expect(loaded(cubit).overlayVisible, isFalse);

    await tester.tapAt(centerTap);
    await settle(tester);

    expect(
      loaded(cubit).settings.palette,
      ReadingPalette.night,
      reason: 'the assigned action runs',
    );
    expect(
      loaded(cubit).overlayVisible,
      isFalse,
      reason: 'no toggleControls fallback for an assigned cell',
    );

    await cubit.close();
    await tester.pump();
  });

  testWidgets(
      'TC-P2-003: a double-tap on a `none` double cell stays a true no-op '
      '(the fallback is single-tap only)', (tester) async {
    // Center single = scrollDown (a no-op on overlay/palette), double = none.
    // Arming a non-none double elsewhere so the double recognizer is live, but
    // the CENTER double stays none → a double-tap there does nothing (no
    // toggleControls fallback for double).
    final defaults = ReaderControlsConfig.defaults();
    final center = ReaderControlsConfig.centerIndex(
      defaults.tapGridColumns,
      defaults.tapGridRows,
    );
    final singles = List<ReaderAction>.of(defaults.tapSingleActions)
      ..[center] = ReaderAction.scrollDown;
    final doubles = List<ReaderAction>.of(defaults.tapDoubleActions)
      ..[0] = ReaderAction.toggleDayNight; // arm the double recognizer
    final controls = defaults.copyWith(
      tapSingleActions: singles,
      tapDoubleActions: doubles,
    );
    final cubit = await pumpReader(tester, controls: controls);
    expect(loaded(cubit).overlayVisible, isFalse);

    // A quick double-tap on the CENTER (double = none) → no overlay toggle.
    await tester.tapAt(centerTap);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(centerTap);
    await tester.pump(const Duration(milliseconds: 50));
    await settle(tester);

    expect(
      loaded(cubit).overlayVisible,
      isFalse,
      reason: 'double-tap none does NOT fall back to toggleControls',
    );

    await cubit.close();
    await tester.pump();
  });
}
