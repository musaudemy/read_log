// Reading-settings PANEL specs (P4 / AC-P4 — replaces the former bottom sheet).
//
// The settings now live in a RIGHT-SIDE slide-over panel ([ReaderSettingsPanel],
// mounted as the reader Scaffold's `endDrawer`), grouped into labelled sections
// (Display / Orientation / Controls / Navigation / Reset). These specs verify,
// over a REAL ReaderCubit (mock repos + fake parse runner), that:
//  * every section header renders with its grouped controls;
//  * each control still drives the cubit (orientation/margin persist; brightness
//    + volume-master write through the controls store; go-to-page jumps);
//  * the "Customize tap zones" entry is present;
//  * NO settings bottom sheet is used (the panel is a Drawer, not a
//    `showModalBottomSheet`).
//
// The panel is hosted in a Scaffold as its `endDrawer` and opened via the
// scaffold key (mirroring the reader's runtime wiring), so close-on-jump and
// the section layout are exercised end-to-end.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/fb2/fb2_parser.dart';
import 'package:read_log/core/fb2/synthetic_pages.dart';
import 'package:read_log/core/theme/reading_theme.dart';
import 'package:read_log/features/reader/domain/reader_action.dart';
import 'package:read_log/features/reader/domain/reader_book.dart';
import 'package:read_log/features/reader/domain/reader_controls_config.dart';
import 'package:read_log/features/reader/domain/reader_settings.dart';
import 'package:read_log/features/reader/presentation/cubit/reader_cubit.dart';
import 'package:read_log/features/reader/presentation/widgets/reader_settings_panel.dart';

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

  final document = Fb2Parser.parseString(fb2WarAndPeace());
  final bytes = Uint8List.fromList(const [1, 2, 3]);

  const book = ReaderBook(
    id: 7,
    title: 'War and Peace',
    author: 'Leo Tolstoy',
    filePath: 'war.fb2',
    totalChars: 90000, // → 40 pages
    bookmarkOffset: 0,
  );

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
    when(() => settingsStore.effectiveFor(any()))
        .thenAnswer((_) async => ReaderSettings.defaults);
    when(() => settingsStore.watchEffectiveFor(any()))
        .thenAnswer((_) => settingsCtrl.stream);
    when(() => settingsStore.saveForBook(any(), any()))
        .thenAnswer((_) async {});
    when(() => settingsStore.saveGlobal(any())).thenAnswer((_) async {});
    when(() => controlsStore.watch()).thenAnswer((_) => controlsCtrl.stream);
    when(() => controlsStore.save(any())).thenAnswer((invocation) async {
      controlsCtrl.add(
        invocation.positionalArguments.first as ReaderControlsConfig,
      );
    });
  });

  tearDown(() async {
    await settingsCtrl.close();
    await controlsCtrl.close();
  });

  /// Sizes the test surface tall enough that the whole panel (all five
  /// sections) lays out without the lower controls being clipped, and wide
  /// enough that the ~85%-width panel has room.
  void useTallSurface(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  /// Builds the cubit, kicks off `open` INSIDE the widget tree (NOT awaited
  /// before `pumpWidget`), pumps frames to drain the load to Loaded, then opens
  /// the settings panel via the host Scaffold's `endDrawer` (the SAME wiring the
  /// reader uses), and settles. Returns the cubit.
  Future<ReaderCubit> openPanel(
    WidgetTester tester, {
    VoidCallback? onCustomizeTapZones,
  }) async {
    useTallSurface(tester);
    final cubit = ReaderCubit(
      repository: repo,
      settingsStore: settingsStore,
      controlsStore: controlsStore,
      bookRepository: bookRepo,
      bookmarksRepository: stubbedBookmarksRepository(),
      parseRunner: (b, {required timeout}) async => document,
      clock: () => DateTime(2026, 6, 5, 9),
    )..open(7);

    final scaffoldKey = GlobalKey<ScaffoldState>();

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<ReaderCubit>.value(
          value: cubit,
          child: Builder(
            builder: (context) => Scaffold(
              key: scaffoldKey,
              endDrawer: ReaderSettingsPanel(
                cubit: cubit,
                onCustomizeTapZones: onCustomizeTapZones ?? () {},
              ),
              endDrawerEnableOpenDragGesture: false,
              body: Center(
                child: ElevatedButton(
                  onPressed: () => scaffoldKey.currentState?.openEndDrawer(),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await settle(tester);
    await tester.tap(find.text('open'));
    await settle(tester);
    return cubit;
  }

  testWidgets(
      'TC-P4-PANEL-001 (AC-P4): the ⚙ opens a right-side Drawer panel (NOT a '
      'bottom sheet) with all labelled sections + grouped controls',
      (tester) async {
    final cubit = await openPanel(tester);

    // The panel is a right-anchored Drawer (an endDrawer) — NOT a modal bottom
    // sheet (the former path is gone).
    expect(find.byKey(const Key('reader_settings_panel')), findsOneWidget);
    expect(find.byType(Drawer), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);

    // Each section header renders.
    expect(
      find.byKey(const Key('reader_settings_section_display')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('reader_settings_section_orientation')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('reader_settings_section_controls')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('reader_settings_section_navigation')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('reader_settings_section_reset')),
      findsOneWidget,
    );

    // …and a representative control from each group is present.
    expect(find.byKey(const Key('reader_settings_palette')), findsOneWidget);
    expect(find.byKey(const Key('reader_settings_family')), findsOneWidget);
    expect(find.byKey(const Key('reader_settings_margin')), findsOneWidget);
    // reader-display-2: the two new display controls are present too.
    expect(
      find.byKey(const Key('reader_settings_font_weight')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('reader_settings_line_spacing')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('reader_settings_brightness_slider')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('reader_settings_orientation')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('reader_settings_volume_keys')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('reader_settings_tap_zones')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('reader_goto_field')), findsOneWidget);
    expect(find.byKey(const Key('reader_settings_reset')), findsOneWidget);
    expect(
      find.byKey(const Key('reader_settings_use_default')),
      findsOneWidget,
    );

    unawaited(cubit.close());
    await settle(tester);
  });

  testWidgets(
      'TC-P4-PANEL-002 (AC-P4): day/night palette toggle still drives the cubit '
      'from inside the panel', (tester) async {
    final cubit = await openPanel(tester);

    expect(
      (cubit.state as ReaderLoaded).settings.palette,
      ReadingPalette.paper,
    );

    // Tap the "Night" palette segment.
    await tester.tap(find.text('Night'));
    await settle(tester);

    expect(
      (cubit.state as ReaderLoaded).settings.palette,
      ReadingPalette.night,
    );
    verify(() => settingsStore.saveForBook(7, any())).called(1);

    unawaited(cubit.close());
    await settle(tester);
  });

  testWidgets(
      'TC-GOTO-004 (AC-5): a valid page jumps (emits the offset) and closes the '
      'panel', (tester) async {
    final cubit = await openPanel(tester);
    final jumps = <int>[];
    final sub = cubit.jumpRequests.listen(jumps.add);

    // The current position label is shown.
    expect(find.text('p.1 / 40'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('reader_goto_field')), '10');
    await tester.tap(find.byKey(const Key('reader_goto_button')));
    await settle(tester);

    // goToPage(9) → offsetForPage(9); the panel closed.
    expect(jumps, [SyntheticPages.offsetForPage(9)]);
    expect(find.byKey(const Key('reader_goto_field')), findsNothing);

    unawaited(sub.cancel());
    unawaited(cubit.close());
    await settle(tester);
  });

  testWidgets(
      'TC-GOTO-SLIDER-001 (BUG C): dragging the page slider only live-updates '
      'the field text — it does NOT navigate on drag OR on release; pressing Go '
      'is the only thing that jumps', (tester) async {
    final cubit = await openPanel(tester);
    final jumps = <int>[];
    final sub = cubit.jumpRequests.listen(jumps.add);

    final slider = find.byKey(const Key('reader_goto_slider'));
    expect(slider, findsOneWidget, reason: '40 pages → the slider is shown');
    // Field starts empty; nothing has jumped yet.
    expect(_fieldText(tester), isEmpty);
    expect(jumps, isEmpty);

    // Drag the thumb to the right (toward higher pages). The live drag rewrites
    // the field text but does NOT jump.
    final gesture = await tester.startGesture(tester.getCenter(slider));
    await gesture.moveBy(const Offset(120, 0));
    await tester.pump();

    final draggedText = _fieldText(tester);
    final draggedPage = int.parse(draggedText);
    expect(
      draggedPage,
      inInclusiveRange(1, 40),
      reason: 'the live field text mirrors the slider value (1..totalPages)',
    );
    expect(
      jumps,
      isEmpty,
      reason: 'dragging is live-only — it never navigates',
    );

    // Release the slider → STILL no jump (the release no longer navigates).
    await gesture.up();
    await settle(tester);
    expect(
      jumps,
      isEmpty,
      reason: 'releasing the slider must NOT navigate — only Go does',
    );
    // The panel is still open (no navigation happened).
    expect(slider, findsOneWidget);
    // The slider value persisted into the field for the Go press.
    expect(_fieldText(tester), '$draggedPage');

    // Press Go → exactly one jump, to the slider-picked page (0-based).
    await tester.tap(find.byKey(const Key('reader_goto_button')));
    await settle(tester);
    expect(jumps, [SyntheticPages.offsetForPage(draggedPage - 1)]);
    // The panel closed on the Go jump.
    expect(slider, findsNothing);

    unawaited(sub.cancel());
    unawaited(cubit.close());
    await settle(tester);
  });

  testWidgets(
      'TC-GOTO-SLIDER-002: a single-page book hides the slider (typed Go still '
      'works)', (tester) async {
    // A 1-page book: totalChars small enough that totalPages == 1.
    when(() => repo.getReaderBook(any())).thenAnswer(
      (_) async => const ReaderBook(
        id: 7,
        title: 'War and Peace',
        author: 'Leo Tolstoy',
        filePath: 'war.fb2',
        totalChars: 100, // < pageSize → exactly 1 page
        bookmarkOffset: 0,
      ),
    );
    final cubit = await openPanel(tester);

    expect((cubit.state as ReaderLoaded).totalPages, 1);
    expect(
      find.byKey(const Key('reader_goto_slider')),
      findsNothing,
      reason: 'a single-page book makes the slider a no-op → hidden',
    );
    // The field + Go are still present (typed navigation remains available).
    expect(find.byKey(const Key('reader_goto_field')), findsOneWidget);
    expect(find.byKey(const Key('reader_goto_button')), findsOneWidget);

    unawaited(cubit.close());
    await settle(tester);
  });

  testWidgets(
      'TC-GOTO-004 (AC-5): out-of-range / non-numeric input is rejected — no '
      'jump, an inline error shows, the panel stays open', (tester) async {
    final cubit = await openPanel(tester);
    final jumps = <int>[];
    final sub = cubit.jumpRequests.listen(jumps.add);

    // Above totalPages (40) → rejected.
    await tester.enterText(find.byKey(const Key('reader_goto_field')), '999');
    await tester.tap(find.byKey(const Key('reader_goto_button')));
    await settle(tester);
    expect(jumps, isEmpty, reason: 'out-of-range must not jump');
    expect(find.textContaining('1 to 40'), findsOneWidget);
    expect(find.byKey(const Key('reader_goto_field')), findsOneWidget);

    // 0 (below the 1..totalPages range) → rejected.
    await tester.enterText(find.byKey(const Key('reader_goto_field')), '0');
    await tester.tap(find.byKey(const Key('reader_goto_button')));
    await settle(tester);
    expect(jumps, isEmpty);

    // Empty/non-numeric (the field strips non-digits) → rejected.
    await tester.enterText(find.byKey(const Key('reader_goto_field')), 'abc');
    await tester.tap(find.byKey(const Key('reader_goto_button')));
    await settle(tester);
    expect(jumps, isEmpty);

    unawaited(sub.cancel());
    unawaited(cubit.close());
    await settle(tester);
  });

  testWidgets(
      'TC-ORIENT-SHEET-001 (AC-7A): the 3-way orientation SegmentedButton '
      'selects + persists (Landscape)', (tester) async {
    final cubit = await openPanel(tester);

    expect(
      (cubit.state as ReaderLoaded).settings.orientation,
      ReaderOrientation.auto,
    );

    await tester.tap(find.text('Landscape'));
    await settle(tester);

    expect(
      (cubit.state as ReaderLoaded).settings.orientation,
      ReaderOrientation.landscape,
    );
    verify(() => settingsStore.saveForBook(7, any())).called(1);

    unawaited(cubit.close());
    await settle(tester);
  });

  testWidgets(
      'TC-MARGIN-SHEET-001 (AC-P3): the Margins SegmentedButton selects + '
      'persists (Large)', (tester) async {
    final cubit = await openPanel(tester);

    expect(
      (cubit.state as ReaderLoaded).settings.readingMargin,
      ReadingMargin.none,
    );
    expect(find.byKey(const Key('reader_settings_margin')), findsOneWidget);

    await tester.tap(find.text('Large'));
    await settle(tester);

    expect(
      (cubit.state as ReaderLoaded).settings.readingMargin,
      ReadingMargin.large,
    );
    verify(() => settingsStore.saveForBook(7, any())).called(1);

    unawaited(cubit.close());
    await settle(tester);
  });

  testWidgets(
      'reader-display-2: the Font weight SegmentedButton selects + persists '
      '(Bold = semibold)', (tester) async {
    final cubit = await openPanel(tester);

    expect(
      (cubit.state as ReaderLoaded).settings.fontWeight,
      ReadingFontWeight.regular,
    );
    expect(
      find.byKey(const Key('reader_settings_font_weight')),
      findsOneWidget,
    );

    await tester.tap(find.text('Bold'));
    await settle(tester);

    expect(
      (cubit.state as ReaderLoaded).settings.fontWeight,
      ReadingFontWeight.semibold,
    );
    verify(() => settingsStore.saveForBook(7, any())).called(1);

    unawaited(cubit.close());
    await settle(tester);
  });

  testWidgets(
      'the Line spacing −/+ stepper steps + persists, and reaches the new '
      'Compact floor (− disabled there)', (tester) async {
    final cubit = await openPanel(tester);

    expect(
      (cubit.state as ReaderLoaded).settings.lineSpacing,
      ReadingLineSpacing.normal,
    );
    expect(
      find.byKey(const Key('reader_settings_line_spacing')),
      findsOneWidget,
    );

    // − steps one notch tighter each tap: normal → tight → compact.
    await tester
        .tap(find.byKey(const Key('reader_settings_line_spacing_down')));
    await settle(tester);
    expect(
      (cubit.state as ReaderLoaded).settings.lineSpacing,
      ReadingLineSpacing.tight,
    );

    await tester
        .tap(find.byKey(const Key('reader_settings_line_spacing_down')));
    await settle(tester);
    expect(
      (cubit.state as ReaderLoaded).settings.lineSpacing,
      ReadingLineSpacing.compact,
    );

    // At the tightest step (compact) the − button is disabled (anti-underflow).
    final downBtn = tester.widget<IconButton>(
      find.byKey(const Key('reader_settings_line_spacing_down')),
    );
    expect(downBtn.onPressed, isNull);

    verify(() => settingsStore.saveForBook(7, any())).called(2);

    unawaited(cubit.close());
    await settle(tester);
  });

  testWidgets(
      'the Line spacing stepper renders all 5 steps as dots (no overflow — a '
      'Row+Expanded, unlike a 5-segment SegmentedButton)', (tester) async {
    final cubit = await openPanel(tester);

    // Exactly 5 step dots (one per ReadingLineSpacing) inside the stepper.
    final dots = find.descendant(
      of: find.byKey(const Key('reader_settings_line_spacing')),
      matching: find.byWidgetPredicate(
        (w) =>
            w is Icon &&
            (w.icon == Icons.circle || w.icon == Icons.circle_outlined),
      ),
    );
    expect(dots, findsNWidgets(5));
    // No render overflow (the Expanded dot row flexes — a SegmentedButton of 5
    // text segments would overflow the narrow panel).
    expect(tester.takeException(), isNull);

    unawaited(cubit.close());
    await settle(tester);
  });

  testWidgets(
      'TC-A-BRIGHT-SHEET-001 (A4): the brightness −/+ stepper steps + persists '
      'the global brightness', (tester) async {
    final cubit = await openPanel(tester);
    controlsCtrl.add(ReaderControlsConfig.defaults().copyWith(brightness: 0.6));
    await settle(tester);

    expect(
      find.byKey(const Key('reader_settings_brightness_down')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('reader_settings_brightness_up')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('reader_settings_brightness_down')));
    await settle(tester);
    final saved = verify(() => controlsStore.save(captureAny())).captured.last
        as ReaderControlsConfig;
    expect(saved.brightness, closeTo(0.6 - ReaderCubit.kBrightnessStep, 0.001));

    unawaited(cubit.close());
    await settle(tester);
  });

  testWidgets(
      'TC-A-BRIGHT-SHEET-002 (A4): brightness-down is disabled at the 0.15 '
      'floor (anti-lock-out boundary)', (tester) async {
    final cubit = await openPanel(tester);
    controlsCtrl
        .add(ReaderControlsConfig.defaults().copyWith(brightness: 0.15));
    await settle(tester);

    final downButton = tester.widget<IconButton>(
      find.byKey(const Key('reader_settings_brightness_down')),
    );
    expect(
      downButton.onPressed,
      isNull,
      reason: 'at the floor, brightness-down is disabled',
    );

    unawaited(cubit.close());
    await settle(tester);
  });

  testWidgets(
      'TC-A-VOL-SHEET-001 (A1): the master switch toggles volumeKeysEnabled '
      '(persists through the store)', (tester) async {
    final cubit = await openPanel(tester);
    controlsCtrl.add(ReaderControlsConfig.defaults()); // master ON by default
    await settle(tester);

    final sw = find.byKey(const Key('reader_settings_volume_keys'));
    expect(sw, findsOneWidget);
    expect(
      tester.widget<SwitchListTile>(sw).value,
      isTrue,
      reason: 'master is ON by default',
    );

    await tester.tap(sw);
    await settle(tester);

    final saved = verify(() => controlsStore.save(captureAny())).captured.last
        as ReaderControlsConfig;
    expect(saved.volumeKeysEnabled, isFalse);

    unawaited(cubit.close());
    await settle(tester);
  });

  testWidgets(
      'TC-A-VOL-SHEET-002 (A1): the Volume up / Volume down pickers call the '
      'setters (default up=Scroll up, down=Scroll down)', (tester) async {
    final cubit = await openPanel(tester);
    controlsCtrl.add(ReaderControlsConfig.defaults());
    await settle(tester);

    expect(find.byKey(const Key('reader_settings_volume_up')), findsOneWidget);
    expect(
      find.byKey(const Key('reader_settings_volume_down')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('reader_settings_volume_up')));
    await settle(tester);
    await tester.tap(find.text('Day / night').last);
    await settle(tester);

    final saved = verify(() => controlsStore.save(captureAny())).captured.last
        as ReaderControlsConfig;
    expect(saved.volumeUpAction, ReaderAction.toggleDayNight);

    unawaited(cubit.close());
    await settle(tester);
  });

  testWidgets(
      'TC-P4-TAPZONES-001 (AC-P4): the "Customize tap zones" entry is present '
      'and invokes the reader-owned launch callback (P5: the reader snapshots '
      'the canvas + pushes the editor, so the panel only delegates)',
      (tester) async {
    var launched = 0;
    final cubit = await openPanel(
      tester,
      onCustomizeTapZones: () => launched++,
    );
    controlsCtrl.add(ReaderControlsConfig.defaults());
    await settle(tester);

    final entry = find.byKey(const Key('reader_settings_tap_zones'));
    expect(entry, findsOneWidget);

    await tester.tap(entry);
    await settle(tester);

    // The tile delegates the launch up to the reader (which snapshots + pushes
    // the editor — see reader_page.dart); the panel itself does not push.
    expect(launched, 1);

    unawaited(cubit.close());
    await settle(tester);
  });
}

/// The current text in the "Go to page" numeric field.
String _fieldText(WidgetTester tester) => tester
    .widget<TextField>(find.byKey(const Key('reader_goto_field')))
    .controller!
    .text;

/// Pumps a handful of bounded frames to drain finite animations (drawer
/// open/close, SegmentedButton selection) without `pumpAndSettle`, which hangs
/// on a stray ink ripple / modal barrier in this suite. The count covers the
/// end-drawer slide-out (~350 ms to fully unmount the panel widgets) so the
/// "panel closed" assertions are stable.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}
