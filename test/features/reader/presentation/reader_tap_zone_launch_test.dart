// P5 launch-path spec (publish-blocker): opening the tap-zone editor from the
// settings panel must actually PUSH the editor route.
//
// The existing coverage stops at the seam: `reader_settings_panel_test.dart`
// only asserts the panel tile fires its `onCustomizeTapZones` callback, and
// `tap_zone_editor_test.dart` constructs `TapZoneEditor` directly. NEITHER
// exercises the real launch flow — open the ⚙ settings endDrawer → tap
// "Customize tap zones" → `_openTapZoneEditor` (close the drawer, capture the
// canvas snapshot, push the editor). This spec pumps the WHOLE `ReaderScreen`
// (as a real pushed route, the runtime shape) and drives that exact path,
// asserting the `TapZoneEditor` is on screen afterwards — the end-to-end gap the
// device bug fell through.
//
// ROOT CAUSE of the device bug (proven): `_captureCanvasImage` read
// `RenderRepaintBoundary.debugNeedsPaint`. That getter only assigns its result
// inside an `assert`, so with asserts STRIPPED (a release/profile device build)
// reading it throws a `LateInitializationError`. The throw escaped the method's
// `try/catch` (which wrapped only `toImage`), propagated out of
// `_openTapZoneEditor`, and aborted the launch AFTER the drawer had already
// closed — so the user saw the panel close and nothing else. Headless tests run
// with asserts ON, so they never hit it; the fix removes the `debugNeedsPaint`
// probe and makes the whole capture degrade to `null` (never blocking the push).
// The `TC-P5-LAUNCH-GUARD` source guard below pins that the unsafe getter is gone.
import 'dart:async';
import 'dart:io';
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
import 'package:read_log/features/reader/presentation/widgets/tap_zone_editor.dart';

import '../../../helpers/fb2_fixtures.dart';
import '../../../helpers/mocks.dart';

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

  /// Parse inline (no isolate) so the load completes deterministically.
  Future<Fb2Document> inlineRunner(Uint8List b, {required Duration timeout}) =>
      Future<Fb2Document>.value(document);

  ReaderCubit cubit() => ReaderCubit(
        repository: repo,
        settingsStore: settingsStore,
        controlsStore: stubbedControlsStore(),
        bookRepository: bookRepo,
        bookmarksRepository: stubbedBookmarksRepository(),
        parseRunner: inlineRunner,
        clock: () => DateTime(2026, 6, 5, 9),
      )..open(book.id);

  /// Sizes the test surface tall enough that the whole settings panel (all five
  /// sections) lays out without the lower controls being clipped — so the
  /// "Customize tap zones" tile (in the Controls section) is on-screen.
  void useTallSurface(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  /// Pumps a home Scaffold and **pushes** the reader as a real
  /// `MaterialPageRoute` — the same pushed-route shape `context.push` makes — so
  /// `Navigator.of(context, rootNavigator: true)` inside `_openTapZoneEditor`
  /// resolves to the SAME navigator the editor is pushed onto (the runtime
  /// shape). Returns the cubit.
  Future<ReaderCubit> pumpReaderRoute(WidgetTester tester) async {
    useTallSurface(tester);
    final readerCubit = cubit();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => BlocProvider<ReaderCubit>.value(
                      value: readerCubit,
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
    return readerCubit;
  }

  testWidgets(
      'TC-P5-LAUNCH-DEFAULT: on a default phone surface, scroll the panel to the '
      'tile and tap it — the TapZoneEditor must push', (tester) async {
    // Deliberately do NOT use the tall surface — model the real phone where the
    // panel scrolls and the tile is reached by scrolling.
    final readerCubit = cubit();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => BlocProvider<ReaderCubit>.value(
                      value: readerCubit,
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

    readerCubit.toggleOverlay();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reader_settings')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reader_settings_panel')), findsOneWidget);

    // Scroll the panel ListView down so the Controls section's tile is built +
    // on-screen (as the user does on a phone), then tap it.
    await tester.dragUntilVisible(
      find.byKey(const Key('reader_settings_tap_zones')),
      find.byKey(const Key('reader_settings_panel')),
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reader_settings_tap_zones')));
    await tester.pumpAndSettle();

    expect(
      find.byType(TapZoneEditor),
      findsOneWidget,
      reason: 'the tap-zone editor must open after tapping the tile',
    );

    await readerCubit.close();
  });

  testWidgets(
      'TC-P5-LAUNCH-001 (publish-blocker): the panel "Customize tap zones" tile '
      'PUSHES the TapZoneEditor (the full panel→_openTapZoneEditor→push path)',
      (tester) async {
    final readerCubit = await pumpReaderRoute(tester);

    // Reveal the overlay (it starts hidden) so the ⚙ config button is present,
    // then open the right-side reading-settings panel (the Scaffold's endDrawer)
    // exactly as the user does.
    readerCubit.toggleOverlay();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reader_settings')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('reader_settings_panel')),
      findsOneWidget,
      reason: 'the settings endDrawer is open',
    );

    // Tap "Customize tap zones": closes the drawer, captures the canvas snapshot,
    // pushes the editor. THIS is the path that silently no-ops on device.
    await tester.tap(find.byKey(const Key('reader_settings_tap_zones')));
    await tester.pumpAndSettle();

    // The editor must be on screen — not the drawer-just-closed reading canvas —
    // and VISIBLE (its grid gesture layer + help banner are painted), so a push
    // that landed an invisible/empty screen would still fail this.
    expect(
      find.byType(TapZoneEditor),
      findsOneWidget,
      reason: 'the tap-zone editor must open after tapping the tile',
    );
    expect(find.byKey(const Key('tap_zone_gesture_layer')), findsOneWidget);
    expect(find.byKey(const Key('tap_zone_help')), findsOneWidget);

    await readerCubit.close();
  });

  test(
      'TC-P5-LAUNCH-GUARD: the canvas-capture path does NOT read '
      'debugNeedsPaint (it throws a LateInitializationError in a release/profile '
      'build — asserts off — and that aborts the editor launch)', () {
    final src = File(
      'lib/features/reader/presentation/pages/reader_page.dart',
    ).readAsStringSync();
    // The proven root cause: a release-unsafe `.debugNeedsPaint` READ in the
    // snapshot path. The fix removed it; reintroducing it would resurrect the
    // device-only "panel closes, editor never opens" publish bug. Match the code
    // access (`.debugNeedsPaint`) only, so the explanatory doc comment is allowed.
    expect(
      src.contains('.debugNeedsPaint'),
      isFalse,
      reason:
          'debugNeedsPaint only assigns inside an assert, so reading it in a '
          'release/profile build throws LateInitializationError and silently '
          'aborts the tap-zone editor launch. Keep it out of the capture path.',
    );
  });
}
