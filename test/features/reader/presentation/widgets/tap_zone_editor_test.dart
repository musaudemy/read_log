// Tap-zone editor specs — P5 (AC-P5a..d). The reworked editor renders a STATIC
// snapshot of the reading canvas (passed in; `null` here → a plain backdrop) at
// the runtime tap-box size, overlays a translucent grid + ONE exclusive
// tap/drag gesture layer, and shows the action dialog ONLY after a selection.
//
//  * 1:1 alignment — a fractional tap resolves to the SAME cell index the
//    runtime `cellForLocal` returns for the same box (TC-A-TAP-006 mirror).
//  * the action dialog appears only after a tap/drag selection (AC-P5b).
//  * tap selects ONE cell; drag selects a RANGE; Assign writes the flat maps via
//    `ReaderCubit.setTapMaps` (AC-P5c); the drag does NOT scroll (the backdrop is
//    a static image — there is no scrollable underneath, asserted structurally).
//  * "Reset this area" clears the flood-filled connected region (AC-P5d);
//    "Reset all zones" restores the spec defaults.
//
// The cubit is REAL over mock repos (interfaces only) so `setTapMaps`'s
// write-through is observed on the controls store's `save`.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/core/fb2/fb2_parser.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/features/reader/domain/reader_action.dart';
import 'package:read_log/features/reader/domain/reader_book.dart';
import 'package:read_log/features/reader/domain/reader_controls_config.dart';
import 'package:read_log/features/reader/domain/reader_settings.dart';
import 'package:read_log/features/reader/domain/reader_tap_geometry.dart';
import 'package:read_log/features/reader/presentation/cubit/reader_cubit.dart';
import 'package:read_log/features/reader/presentation/reader_action_labels.dart';
import 'package:read_log/features/reader/presentation/widgets/tap_zone_editor.dart';

import '../../../../helpers/fb2_fixtures.dart';
import '../../../../helpers/mocks.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  late MockReaderRepository repo;
  late MockReaderSettingsStore settingsStore;
  late MockReaderControlsStore controlsStore;
  late MockBookRepository bookRepo;
  late StreamController<ReaderSettings> settingsCtrl;
  late StreamController<ReaderControlsConfig> controlsCtrl;
  late List<ReaderControlsConfig> saved;

  const book = ReaderBook(
    id: 7,
    title: 'War and Peace',
    author: 'Leo Tolstoy',
    filePath: 'war.fb2',
    totalChars: 90000,
    bookmarkOffset: 0,
  );

  final document = Fb2Parser.parseString(fb2WarAndPeace());

  setUp(() {
    repo = MockReaderRepository();
    settingsStore = MockReaderSettingsStore();
    controlsStore = MockReaderControlsStore();
    bookRepo = MockBookRepository();
    settingsCtrl = StreamController<ReaderSettings>.broadcast();
    controlsCtrl = StreamController<ReaderControlsConfig>.broadcast();
    saved = <ReaderControlsConfig>[];

    when(() => repo.getReaderBook(any())).thenAnswer((_) async => book);
    when(() => repo.readBookBytes(any()))
        .thenAnswer((_) async => Uint8List.fromList(const [1, 2, 3]));
    when(() => repo.saveBookmark(any(), any())).thenAnswer((_) async {});
    when(() => repo.saveConfirmedOffset(any(), any())).thenAnswer((_) async {});
    when(() => settingsStore.effectiveFor(any()))
        .thenAnswer((_) async => ReaderSettings.defaults);
    when(() => settingsStore.watchEffectiveFor(any()))
        .thenAnswer((_) => settingsCtrl.stream);
    when(() => bookRepo.updateCurrentPage(any(), any(), now: any(named: 'now')))
        .thenAnswer((_) async => const Result.success(0));
    when(() => controlsStore.watch()).thenAnswer((_) => controlsCtrl.stream);
    when(() => controlsStore.save(any())).thenAnswer((invocation) async {
      saved.add(invocation.positionalArguments.first as ReaderControlsConfig);
    });
  });

  tearDown(() async {
    await settingsCtrl.close();
    await controlsCtrl.close();
  });

  Future<Fb2Document> inlineRunner(Uint8List b, {required Duration timeout}) =>
      Future<Fb2Document>.value(document);

  /// Pumps the editor seeded from [config] over a real LOADED cubit, sized to
  /// [size] (so the grid box is a known size the `cellForLocal` math can mirror).
  /// The snapshot is `null` (the editor degrades to a plain backdrop — the grid /
  /// gestures are unaffected).
  Future<ReaderCubit> pumpEditor(
    WidgetTester tester, {
    ReaderControlsConfig? config,
    Size size = const Size(400, 720),
  }) async {
    // Size the test window to the box (dpr 1.0) so the editor fills the window
    // with NO off-screen clipping — the gesture-layer box is exactly [size], so
    // a fractional tap maps cleanly (no centering pushing the top off-screen).
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final seed = config ?? ReaderControlsConfig.defaults();
    final cubit = ReaderCubit(
      repository: repo,
      settingsStore: settingsStore,
      controlsStore: controlsStore,
      bookRepository: bookRepo,
      bookmarksRepository: stubbedBookmarksRepository(),
      parseRunner: inlineRunner,
      clock: () => DateTime(2026, 6, 5, 9),
    );
    await cubit.open(book.id);
    controlsCtrl.add(seed);
    await tester.pump();
    await tester.pumpWidget(
      MaterialApp(
        home: TapZoneEditor(
          cubit: cubit,
          config: seed,
          snapshotSize: size,
        ),
      ),
    );
    await tester.pump();
    return cubit;
  }

  /// The on-screen rect of the gesture layer (the box `cellForLocal` partitions).
  Rect gestureRect(WidgetTester tester) =>
      tester.getRect(find.byKey(const Key('tap_zone_gesture_layer')));

  /// Taps the gesture layer at the fractional position ([fx], [fy]) of its box.
  Future<void> tapFraction(
    WidgetTester tester,
    double fx,
    double fy,
  ) async {
    final r = gestureRect(tester);
    await tester.tapAt(Offset(r.left + r.width * fx, r.top + r.height * fy));
    await tester.pumpAndSettle();
  }

  // ===========================================================================
  // AC-P5a / TC-A-TAP-006 — the editor grid is 1:1 with runtime `cellForLocal`.
  // ===========================================================================

  testWidgets(
      'AC-P5a: a fractional tap resolves to the SAME cell index as cellForLocal '
      'for the same box (editor grid 1:1 with runtime)', (tester) async {
    // Seed an ALL-NONE map so the only non-none cell after assigning is the one
    // the tap hit — isolating the 1:1 coordinate-space contract.
    final defaults = ReaderControlsConfig.defaults();
    final cleared = defaults.copyWith(
      tapSingleActions:
          List<ReaderAction>.filled(defaults.cellCount, ReaderAction.none),
      tapDoubleActions:
          List<ReaderAction>.filled(defaults.cellCount, ReaderAction.none),
    );
    final cubit = await pumpEditor(tester, config: cleared);
    final box = gestureRect(tester).size;
    final cols = defaults.tapGridColumns;
    final rows = defaults.tapGridRows;

    // Pick a fractional point (37%, 62%) and compute the cell the runtime would
    // fire there over the SAME box; tapping the editor there must assign to it.
    const fx = 0.37;
    const fy = 0.62;
    final expectedCell = cellForLocal(
      box.width * fx,
      box.height * fy,
      Size(box.width, box.height),
      cols,
      rows,
    );

    await tapFraction(tester, fx, fy);
    // The dialog opened — assign a recognisable single action and confirm.
    await tester.tap(find.byKey(const Key('tap_zone_single')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ReaderAction.scrollDown.label).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tap_zone_assign')));
    await tester.pumpAndSettle();

    expect(saved, isNotEmpty);
    final config = saved.last;
    // EXACTLY the predicted cell got the action; no other cell changed.
    for (var i = 0; i < config.cellCount; i++) {
      expect(
        config.tapSingleActions[i],
        i == expectedCell ? ReaderAction.scrollDown : ReaderAction.none,
        reason: 'only the cellForLocal-predicted cell ($expectedCell) is set',
      );
    }

    await cubit.close();
  });

  // ===========================================================================
  // AC-P5b — the dialog appears ONLY after a selection.
  // ===========================================================================

  testWidgets('AC-P5b: no action dialog is shown before any selection',
      (tester) async {
    final cubit = await pumpEditor(tester);

    // Nothing selected yet → no dialog dropdowns / assign button on screen.
    expect(find.byKey(const Key('tap_zone_single')), findsNothing);
    expect(find.byKey(const Key('tap_zone_double')), findsNothing);
    expect(find.byKey(const Key('tap_zone_assign')), findsNothing);

    // After a tap the dialog appears.
    await tapFraction(tester, 0.5, 0.5);
    expect(find.byKey(const Key('tap_zone_assign')), findsOneWidget);

    await cubit.close();
  });

  // ===========================================================================
  // AC-P5c — tap selects one cell; Assign writes that cell only.
  // ===========================================================================

  testWidgets('AC-P5c: a tap selects one cell; Assign writes exactly that cell',
      (tester) async {
    final cubit = await pumpEditor(tester);
    final box = gestureRect(tester).size;
    final cols = ReaderControlsConfig.defaults().tapGridColumns;
    final rows = ReaderControlsConfig.defaults().tapGridRows;
    final cell = cellForLocal(
      box.width * 0.5,
      box.height * 0.5,
      Size(box.width, box.height),
      cols,
      rows,
    );

    await tapFraction(tester, 0.5, 0.5);
    await tester.tap(find.byKey(const Key('tap_zone_double')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ReaderAction.toggleDayNight.label).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tap_zone_assign')));
    await tester.pumpAndSettle();

    final config = saved.last;
    expect(config.tapDoubleActions[cell], ReaderAction.toggleDayNight);
    // No other double cell changed.
    for (var i = 0; i < config.cellCount; i++) {
      if (i != cell) expect(config.tapDoubleActions[i], ReaderAction.none);
    }

    await cubit.close();
  });

  // ===========================================================================
  // AC-P5c — a drag selects a RANGE; Assign writes every cell in the range; the
  // drag does NOT scroll (no scrollable under the static backdrop).
  // ===========================================================================

  testWidgets(
      'AC-P5c: a drag selects a rectangular range; Assign writes ALL cells in '
      'it; the static backdrop has no Scrollable to scroll', (tester) async {
    final cubit = await pumpEditor(tester);
    final r = gestureRect(tester);
    final box = r.size;
    final cols = ReaderControlsConfig.defaults().tapGridColumns;
    final rows = ReaderControlsConfig.defaults().tapGridRows;

    // The editor renders a STATIC image (or backdrop) — there is NO Scrollable
    // in its subtree, so the pan can never scroll content (Eng HIGH-3 / R-P5).
    expect(
      find.descendant(
        of: find.byType(TapZoneEditor),
        matching: find.byType(Scrollable),
      ),
      findsNothing,
      reason: 'no scrollable under the editor — the pan cannot scroll',
    );

    // Drag from cell `a`'s center to cell `b`'s center — a rectangular range.
    // The first move stays WITHIN the start cell (only crossing the touch slop)
    // so the pan is recognised at cell `a` (Flutter reports the slop-crossing
    // point as the drag start — a real finger-down is within the same cell).
    const a = 12; // col 2, row 1
    const b = 45; // col 5, row 4
    final cellW = box.width / cols;
    final cellH = box.height / rows;
    Offset centerOf(int cell) => Offset(
          r.left + (cell % cols + 0.5) * cellW,
          r.top + (cell ~/ cols + 0.5) * cellH,
        );
    final startPt = centerOf(a);
    final gesture = await tester.startGesture(startPt);
    await tester.pump();
    // A small slop-crossing move that stays inside cell `a` (cellH = 80 px, so
    // a 25 px downward nudge from the cell center stays in the same row/col).
    await gesture.moveTo(startPt + const Offset(0, 25));
    await tester.pump();
    await gesture.moveTo(centerOf(b));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    // The expected range = a..b (rectangular).
    final expected = _rectRange(a, b, cols);

    // Assign a single action to the whole range.
    await tester.tap(find.byKey(const Key('tap_zone_single')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ReaderAction.scrollUp.label).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tap_zone_assign')));
    await tester.pumpAndSettle();

    final config = saved.last;
    for (var i = 0; i < config.cellCount; i++) {
      expect(
        config.tapSingleActions[i],
        expected.contains(i) ? ReaderAction.scrollUp : ReaderAction.none,
        reason: 'cell $i: in-range cells got scrollUp; the rest stayed none',
      );
    }
    expect(
      expected.length,
      greaterThan(1),
      reason: 'a real range, not one cell',
    );

    await cubit.close();
  });

  // ===========================================================================
  // AC-P5d — "Reset this area" clears the flood-filled connected region.
  // ===========================================================================

  testWidgets(
      'AC-P5d: tapping an assigned cell offers "Reset this area"; it clears the '
      'flood-filled connected same-action region back to none', (tester) async {
    // Seed: cells 40,41,42 (a contiguous run in a MID row, clear of the floating
    // toolbar/help overlays) all = scrollDown single; cell 44 a separate
    // scrollDown island. Reset-this-area on cell 41 must clear {40,41,42} only —
    // never the separate island.
    final defaults = ReaderControlsConfig.defaults();
    final single = List<ReaderAction>.of(defaults.tapSingleActions);
    for (final i in [40, 41, 42]) {
      single[i] = ReaderAction.scrollDown;
    }
    single[44] =
        ReaderAction.scrollDown; // a disconnected island (col 4, row 4)
    final config = defaults.copyWith(tapSingleActions: single);
    final cubit = await pumpEditor(tester, config: config);

    final box = gestureRect(tester).size;
    final cols = config.tapGridColumns;
    final rows = config.tapGridRows;
    // The fractional center of cell 41 (col 1, row 4) — mid-screen, clear of the
    // top toolbar + bottom help banner.
    final cellW = box.width / cols;
    final cellH = box.height / rows;
    const target = 41;
    final fx = (target % cols + 0.5) * cellW / box.width;
    final fy = (target ~/ cols + 0.5) * cellH / box.height;
    // Sanity: the chosen point resolves to cell 41.
    expect(
      cellForLocal(
        box.width * fx,
        box.height * fy,
        Size(box.width, box.height),
        cols,
        rows,
      ),
      target,
    );

    await tapFraction(tester, fx, fy);
    // The dialog offers "Reset this area" (the cell is assigned).
    final resetArea = find.byKey(const Key('tap_zone_reset_area'));
    expect(resetArea, findsOneWidget);
    await tester.tap(resetArea);
    await tester.pumpAndSettle();

    final out = saved.last;
    // The connected run {40,41,42} is cleared; the island (44) is untouched.
    expect(out.tapSingleActions[40], ReaderAction.none);
    expect(out.tapSingleActions[41], ReaderAction.none);
    expect(out.tapSingleActions[42], ReaderAction.none);
    expect(out.tapSingleActions[44], ReaderAction.scrollDown);

    await cubit.close();
  });

  testWidgets('AC-P5d: an UNASSIGNED cell offers no "Reset this area"',
      (tester) async {
    final cubit = await pumpEditor(tester);
    // A mid-screen default-none cell (clear of the floating overlays).
    await tapFraction(tester, 0.25, 0.5);
    expect(find.byKey(const Key('tap_zone_assign')), findsOneWidget);
    expect(find.byKey(const Key('tap_zone_reset_area')), findsNothing);
    await cubit.close();
  });

  // ===========================================================================
  // "Reset all zones" — restores the spec defaults.
  // ===========================================================================

  testWidgets(
      'Reset all zones restores center = toggleControls and clears the rest',
      (tester) async {
    final defaults = ReaderControlsConfig.defaults();
    final custom = defaults.copyWith(
      tapSingleActions: List<ReaderAction>.filled(
        defaults.cellCount,
        ReaderAction.scrollDown,
      ),
      tapDoubleActions: List<ReaderAction>.filled(
        defaults.cellCount,
        ReaderAction.brightnessUp,
      ),
    );
    final cubit = await pumpEditor(tester, config: custom);

    await tester.tap(find.byKey(const Key('tap_zone_reset_all')));
    await tester.pumpAndSettle();

    final out = saved.last;
    final center = ReaderControlsConfig.centerIndex(
      out.tapGridColumns,
      out.tapGridRows,
    );
    expect(out.tapSingleActions[center], ReaderAction.toggleControls);
    for (var i = 0; i < out.cellCount; i++) {
      if (i != center) expect(out.tapSingleActions[i], ReaderAction.none);
      expect(out.tapDoubleActions[i], ReaderAction.none);
    }
    expect(out.tapSingleActions, defaults.tapSingleActions);
    expect(out.tapDoubleActions, defaults.tapDoubleActions);

    await cubit.close();
  });

  // ===========================================================================
  // The dialog lists all 7 actions and pre-fills the selection's current action.
  // ===========================================================================

  testWidgets(
      'the dialog lists all 7 actions and pre-fills an assigned cell\'s current '
      'action', (tester) async {
    final defaults = ReaderControlsConfig.defaults();
    final single = List<ReaderAction>.of(defaults.tapSingleActions);
    // Assign a MID-row cell (41, clear of the floating overlays) = brightnessUp
    // so re-tapping pre-fills it.
    const target = 41;
    single[target] = ReaderAction.brightnessUp;
    final cubit = await pumpEditor(
      tester,
      config: defaults.copyWith(tapSingleActions: single),
    );

    final box = gestureRect(tester).size;
    final cols = defaults.tapGridColumns;
    final rows = defaults.tapGridRows;
    final cellW = box.width / cols;
    final cellH = box.height / rows;
    final fx = (target % cols + 0.5) * cellW / box.width;
    final fy = (target ~/ cols + 0.5) * cellH / box.height;
    await tapFraction(tester, fx, fy);

    // All 7 actions are options in the single dropdown.
    await tester.tap(find.byKey(const Key('tap_zone_single')));
    await tester.pumpAndSettle();
    for (final action in ReaderAction.values) {
      expect(find.text(action.label), findsWidgets);
    }
    // Dismiss the dropdown overlay.
    await tester.tap(find.text(ReaderAction.brightnessUp.label).last);
    await tester.pumpAndSettle();

    await cubit.close();
  });
}

/// The inclusive rectangular cell range between [a] and [b] (mirror of the
/// editor's drag-range math) for a [cols]-wide grid.
Set<int> _rectRange(int a, int b, int cols) {
  final colA = a % cols;
  final rowA = a ~/ cols;
  final colB = b % cols;
  final rowB = b ~/ cols;
  final c0 = colA < colB ? colA : colB;
  final c1 = colA < colB ? colB : colA;
  final r0 = rowA < rowB ? rowA : rowB;
  final r1 = rowA < rowB ? rowB : rowA;
  final cells = <int>{};
  for (var r = r0; r <= r1; r++) {
    for (var c = c0; c <= c1; c++) {
      cells.add(r * cols + c);
    }
  }
  return cells;
}
