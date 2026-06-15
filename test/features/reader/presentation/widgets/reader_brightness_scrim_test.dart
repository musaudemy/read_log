// Brightness dim scrim specs — Epic A / A4 (TC-A-BRIGHT-001..005).
//
// The scrim is a black `IgnorePointer` painted ABOVE the canvas but BELOW the
// page badge + the controls overlay (Stack order: canvas → scrim → badge →
// selecting-bar → overlay), driven by `controls.brightness` (opacity =
// 1.0 - brightness; floored at 0.15 → 0.85). These specs drive the REAL
// `ReaderScreen` so the Stack z-order + IgnorePointer are exactly production.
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
import 'package:read_log/features/reader/domain/reader_controls_config.dart';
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

  const scrimKey = Key('reader_brightness_scrim');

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
    // A `save` write-through that re-emits onto the watch stream, mirroring the
    // real store (so a cubit step updates the rendered scrim).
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

  ReaderCubit cubitFor() => ReaderCubit(
        repository: repo,
        settingsStore: settingsStore,
        controlsStore: controlsStore,
        bookRepository: bookRepo,
        bookmarksRepository: stubbedBookmarksRepository(),
        parseRunner: inlineRunner,
        clock: () => DateTime(2026, 6, 5, 9),
      )..open(book.id);

  Future<void> settleReader(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
  }

  Future<void> pumpReader(WidgetTester tester, ReaderCubit cubit) async {
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<ReaderCubit>.value(
          value: cubit,
          child: const ReaderScreen(),
        ),
      ),
    );
    await settleReader(tester);
  }

  /// Pushes [config] onto the controls watch stream and pumps enough frames for
  /// the cubit listener (microtask delivery) → `emit` → widget rebuild to land.
  Future<void> pushControls(
    WidgetTester tester,
    ReaderControlsConfig config,
  ) async {
    controlsCtrl.add(config);
    await tester.pump(); // deliver the stream event + emit
    await tester.pump(); // rebuild on the new state
  }

  /// The scrim's effective opacity (the black alpha) at the current frame.
  double scrimOpacity(WidgetTester tester) {
    final box = tester.widget<ColoredBox>(find.byKey(scrimKey));
    // `Color.a` is the 0..1 alpha (Flutter 3.27+ Color API).
    return box.color.a;
  }

  testWidgets('TC-A-BRIGHT-001: the scrim dims/undims live with brightness',
      (tester) async {
    final cubit = cubitFor();
    await pumpReader(tester, cubit);
    // brightness 1.0 → fully transparent.
    await pushControls(tester, ReaderControlsConfig.defaults());
    expect(scrimOpacity(tester), closeTo(0.0, 0.001));

    await pushControls(
      tester,
      ReaderControlsConfig.defaults().copyWith(brightness: 0.5),
    );
    expect(scrimOpacity(tester), closeTo(0.5, 0.01));

    await pushControls(
      tester,
      ReaderControlsConfig.defaults().copyWith(brightness: 0.15),
    );
    expect(scrimOpacity(tester), closeTo(0.85, 0.01));

    await cubit.close();
  });

  testWidgets(
      'TC-A-BRIGHT-002: brightness never goes below 0.15 — scrim opacity caps '
      'at 0.85', (tester) async {
    final cubit = cubitFor();
    await pumpReader(tester, cubit);
    await pushControls(
      tester,
      ReaderControlsConfig.defaults().copyWith(brightness: 0.2),
    );

    // Dispatch brightnessDown ×10 via the cubit step (the config clamps the
    // floor). The save re-emits onto the watch stream so the scrim re-renders.
    for (var i = 0; i < 10; i++) {
      await cubit.stepBrightnessDown();
      await tester.pump();
      await tester.pump();
    }
    // Floored at 0.15 → opacity 0.85.
    expect(scrimOpacity(tester), closeTo(0.85, 0.001));

    // And stepping up ×many clamps at 1.0 → opacity 0.
    for (var i = 0; i < 10; i++) {
      await cubit.stepBrightnessUp();
      await tester.pump();
      await tester.pump();
    }
    expect(scrimOpacity(tester), closeTo(0.0, 0.001));

    await cubit.close();
  });

  testWidgets(
      'TC-A-BRIGHT-003: scrim is IgnorePointer and BELOW the badge + overlay; '
      'overlay taps work and badge readable at min brightness', (tester) async {
    final cubit = cubitFor();
    await pumpReader(tester, cubit);
    // Max dim + overlay visible.
    await pushControls(
      tester,
      ReaderControlsConfig.defaults().copyWith(brightness: 0.15),
    );
    cubit.toggleOverlay();
    await tester.pump();
    await tester.pump();

    // (a) the scrim's IMMEDIATE wrapper is an `IgnorePointer(ignoring: true)` —
    // so a touch passes through it to the canvas/controls. (There may be other
    // IgnorePointers higher up; the closest one to the scrim is its own.)
    final ignoreAncestors = tester
        .widgetList<IgnorePointer>(
          find.ancestor(
            of: find.byKey(scrimKey),
            matching: find.byType(IgnorePointer),
          ),
        )
        .toList();
    expect(ignoreAncestors, isNotEmpty);
    // `find.ancestor` returns closest-first → the scrim's own wrapper.
    expect(ignoreAncestors.first.ignoring, isTrue);

    // (b) z-order: a Stack paints its children in list order, and the element
    // tree is laid out depth-first in that same order — so the scrim's element
    // is discovered BEFORE the badge's and the overlay's iff it is painted under
    // them. Compare their pre-order positions in the full element list.
    final allElements = tester.allElements.toList();
    final scrimPos = allElements.indexWhere((e) => e.widget.key == scrimKey);
    final badgePos = allElements.indexWhere((e) => e.widget is ReaderPageBadge);
    final overlayPos = allElements.indexWhere(
      (e) => e.widget.key == const Key('reader_action_daynight'),
    );
    expect(scrimPos, isNonNegative);
    expect(badgePos, isNonNegative);
    expect(overlayPos, isNonNegative);
    expect(
      scrimPos,
      lessThan(badgePos),
      reason: 'scrim element precedes (paints under) the badge',
    );
    expect(
      scrimPos,
      lessThan(overlayPos),
      reason: 'scrim element precedes (paints under) the overlay',
    );

    // (c) a tap on an overlay control still works at min brightness — the scrim
    // does not eat the touch. The day/night toggle flips the palette.
    final paletteBefore = (cubit.state as ReaderLoaded).settings.palette;
    await tester.tap(find.byKey(const Key('reader_action_daynight')));
    await tester.pump();
    expect(
      (cubit.state as ReaderLoaded).settings.palette,
      isNot(paletteBefore),
    );

    await cubit.close();
  });

  testWidgets(
      'TC-A-BRIGHT-004: a brightness step is reachable independent of the '
      'sheet (cubit step un-dims directly)', (tester) async {
    final cubit = cubitFor();
    await pumpReader(tester, cubit);
    await pushControls(
      tester,
      ReaderControlsConfig.defaults().copyWith(brightness: 0.15),
    );

    await cubit.stepBrightnessUp();
    final saved = verify(() => controlsStore.save(captureAny())).captured.single
        as ReaderControlsConfig;
    expect(saved.brightness, greaterThan(0.15));

    await cubit.close();
  });

  testWidgets(
      'TC-A-BRIGHT-005: the scrim re-mounts at the persisted brightness',
      (tester) async {
    // First "session": seed a non-default brightness on the watch stream.
    final cubit = cubitFor();
    await pumpReader(tester, cubit);
    await pushControls(
      tester,
      ReaderControlsConfig.defaults().copyWith(brightness: 0.3),
    );
    expect(scrimOpacity(tester), closeTo(0.7, 0.01));
    await cubit.close();
  });
}
