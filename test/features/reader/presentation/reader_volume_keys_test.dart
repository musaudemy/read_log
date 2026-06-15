// Volume-key specs — Epic A / A1 (TC-A-VOL-001..006 + AC-A1/A1b).
//
// The volume-key handler is a SINGLE high-level `HardwareKeyboard` handler
// (registered in `_LoadedCanvasState.initState`, removed in `dispose`), so it
// keeps working during selection mode and across sheet open/close (it is NOT
// gated on a focus node — that is the AC-A1b contract). The pure decision
// logic lives in the top-level, directly-unit-testable
// `handleReaderVolumeKey(event, controls:, dispatcher:)`: a `KeyEvent` in, a
// `bool` out (true → consumed → HUD suppressed). Volume keys route through the
// shared `ReaderActionDispatcher`, never a hard-wired scroll.
//
// We synthesize volume KeyDownEvents directly (the framework swallows the
// handler's bool for `tester.sendKeyEvent`, and volume keys are not deliverable
// through the test key-event path) and assert the EFFECT (dispatch ran / didn't)
// + the returned bool. The on-device HUD suppression itself is the device gate
// (TC-A-VOL-DEVICE in integration_test/reader_test.dart).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'package:read_log/features/reader/presentation/reader_action_dispatcher.dart';

import '../../../helpers/fb2_fixtures.dart';
import '../../../helpers/mocks.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  // A constructed volume KeyDownEvent (the test never relies on
  // `tester.sendKeyEvent` for volume keys — see the file header).
  KeyDownEvent volumeDown(LogicalKeyboardKey key) => KeyDownEvent(
        physicalKey: PhysicalKeyboardKey.audioVolumeUp,
        logicalKey: key,
        timeStamp: Duration.zero,
      );

  group('handleReaderVolumeKey (pure handler — directly invoked)', () {
    late List<ReaderAction> dispatched;
    late ReaderActionDispatcher dispatcher;

    setUp(() {
      // A dispatcher whose effects we capture by spying the scroll primitive and
      // routing every action through a fake cubit-less recorder is overkill; the
      // simplest faithful seam is a real dispatcher over a recorder. We capture
      // the dispatched action via the scroll spy for scroll actions, and for the
      // non-scroll cases we observe the dispatcher routed (the dispatcher itself
      // is exercised in reader_action_dispatcher_test). Here we only need to know
      // WHICH action the handler asked the dispatcher to run, so we record it.
      dispatched = <ReaderAction>[];
    });

    // A tiny dispatcher double that records the action it was asked to run.
    ReaderActionDispatcher recordingDispatcher() {
      // The handler calls dispatcher.dispatch(action); we record via a subclass.
      return _RecordingDispatcher(dispatched);
    }

    test(
        'TC-A-VOL-001: default up=scrollUp / down=scrollDown dispatch the right '
        'action; handler returns true (HUD suppressed)', () {
      dispatcher = recordingDispatcher();
      final controls = ReaderControlsConfig.defaults();

      final upHandled = handleReaderVolumeKey(
        volumeDown(LogicalKeyboardKey.audioVolumeUp),
        controls: controls,
        dispatcher: dispatcher,
      );
      final downHandled = handleReaderVolumeKey(
        volumeDown(LogicalKeyboardKey.audioVolumeDown),
        controls: controls,
        dispatcher: dispatcher,
      );

      expect(dispatched, [ReaderAction.scrollUp, ReaderAction.scrollDown]);
      expect(upHandled, isTrue, reason: 'consume → suppress the volume HUD');
      expect(downHandled, isTrue);
    });

    test(
        'TC-A-VOL-002: a remapped action dispatches THAT action (keys go '
        'through the dispatcher, not a hard-wired scroll)', () {
      dispatcher = recordingDispatcher();
      final controls = ReaderControlsConfig.defaults().copyWith(
        volumeUpAction: ReaderAction.toggleDayNight,
        volumeDownAction: ReaderAction.brightnessDown,
      );

      handleReaderVolumeKey(
        volumeDown(LogicalKeyboardKey.audioVolumeUp),
        controls: controls,
        dispatcher: dispatcher,
      );
      handleReaderVolumeKey(
        volumeDown(LogicalKeyboardKey.audioVolumeDown),
        controls: controls,
        dispatcher: dispatcher,
      );

      expect(
        dispatched,
        [ReaderAction.toggleDayNight, ReaderAction.brightnessDown],
      );
    });

    test(
        'TC-A-VOL-003: master OFF → no action, handler returns false (system '
        'handles the volume normally)', () {
      dispatcher = recordingDispatcher();
      final controls =
          ReaderControlsConfig.defaults().copyWith(volumeKeysEnabled: false);

      final up = handleReaderVolumeKey(
        volumeDown(LogicalKeyboardKey.audioVolumeUp),
        controls: controls,
        dispatcher: dispatcher,
      );
      final down = handleReaderVolumeKey(
        volumeDown(LogicalKeyboardKey.audioVolumeDown),
        controls: controls,
        dispatcher: dispatcher,
      );

      expect(dispatched, isEmpty, reason: 'master off → no reader action');
      expect(up, isFalse, reason: 'let the OS change the volume');
      expect(down, isFalse);
    });

    test('a non-volume key is ignored (returns false, no dispatch)', () {
      dispatcher = recordingDispatcher();
      final controls = ReaderControlsConfig.defaults();

      final handled = handleReaderVolumeKey(
        volumeDown(LogicalKeyboardKey.arrowDown),
        controls: controls,
        dispatcher: dispatcher,
      );

      expect(handled, isFalse);
      expect(dispatched, isEmpty);
    });

    test('a KeyUpEvent (not down) is ignored — only KeyDown/Repeat acts', () {
      dispatcher = recordingDispatcher();
      final controls = ReaderControlsConfig.defaults();

      final handled = handleReaderVolumeKey(
        const KeyUpEvent(
          physicalKey: PhysicalKeyboardKey.audioVolumeUp,
          logicalKey: LogicalKeyboardKey.audioVolumeUp,
          timeStamp: Duration.zero,
        ),
        controls: controls,
        dispatcher: dispatcher,
      );

      expect(handled, isFalse);
      expect(dispatched, isEmpty);
    });
  });

  // ===========================================================================
  // Widget-level: the handler is registered while the canvas is mounted and
  // keeps working across selection mode + sheet open/close (no focus
  // dependence), and is robust at content edges. These drive the REAL handler
  // registered on `HardwareKeyboard.instance` via `tester.sendKeyDownEvent`
  // (which routes through the framework to the registered `_handleHardwareKey`).
  // The framework swallows the handler's bool, so the tests assert the EFFECT
  // (the dispatched action's cubit state change) — per the spec §0 convention;
  // HUD suppression itself is the device gate (TC-A-VOL-DEVICE).
  // ===========================================================================
  group('registered handler (real ReaderScreen)', () {
    late MockReaderRepository repo;
    late MockReaderSettingsStore settingsStore;
    late MockReaderControlsStore controlsStore;
    late MockBookRepository bookRepo;
    late StreamController<ReaderSettings> settingsCtrl;
    late StreamController<ReaderControlsConfig> controlsCtrl;
    late _Now now;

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
      controlsStore = MockReaderControlsStore();
      bookRepo = MockBookRepository();
      settingsCtrl = StreamController<ReaderSettings>.broadcast();
      controlsCtrl = StreamController<ReaderControlsConfig>.broadcast();
      now = _Now(DateTime(2026, 6, 5, 9));

      when(() => repo.getReaderBook(any())).thenAnswer((_) async => book);
      when(() => repo.readBookBytes(any())).thenAnswer((_) async => bytes);
      when(() => repo.saveBookmark(any(), any())).thenAnswer((_) async {});
      when(() => repo.saveConfirmedOffset(any(), any()))
          .thenAnswer((_) async {});
      when(
        () => bookRepo.updateCurrentPage(any(), any(), now: any(named: 'now')),
      ).thenAnswer((_) async => const Result.success(0));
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

    Future<Fb2Document> inlineRunner(
      Uint8List b, {
      required Duration timeout,
    }) =>
        Future<Fb2Document>.value(document);

    ReaderCubit cubit() => ReaderCubit(
          repository: repo,
          settingsStore: settingsStore,
          controlsStore: controlsStore,
          bookRepository: bookRepo,
          bookmarksRepository: stubbedBookmarksRepository(),
          parseRunner: inlineRunner,
          clock: now.call,
        )..open(book.id);

    /// Pumps the reader and seeds [controls] (default = defaults) on the watch
    /// stream. The reader is the top route so its global `HardwareKeyboard`
    /// handler is live.
    Future<ReaderCubit> pumpReader(
      WidgetTester tester, {
      ReaderControlsConfig? controls,
    }) async {
      final readerCubit = cubit();
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<ReaderCubit>.value(
            value: readerCubit,
            child: const ReaderScreen(),
          ),
        ),
      );
      // Drain open()'s async + the Loaded rebuild + the first watch tick.
      controlsCtrl.add(controls ?? ReaderControlsConfig.defaults());
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 30));
      }
      return readerCubit;
    }

    /// Drives a REAL volume key through the framework (`sendKeyDownEvent` routes
    /// to `HardwareKeyboard.instance`, invoking the registered
    /// `_handleHardwareKey`). The framework swallows the handler's bool, so the
    /// tests assert the EFFECT (a dispatched action's cubit state change), per the
    /// spec's §0 convention — HUD suppression itself is the device gate.
    Future<void> sendVolume(WidgetTester tester, LogicalKeyboardKey key) async {
      await tester.sendKeyDownEvent(key);
      await tester.sendKeyUpEvent(key);
      await tester.pump();
    }

    testWidgets(
        'volume keys still dispatch during selection mode (no focus '
        'dependence — AC-A1b)', (tester) async {
      // Map volume-down → toggleDayNight so the effect is an easy-to-assert
      // palette flip (the handler routes through the dispatcher, not a scroll).
      final readerCubit = await pumpReader(
        tester,
        controls: ReaderControlsConfig.defaults()
            .copyWith(volumeDownAction: ReaderAction.toggleDayNight),
      );
      expect(
        (readerCubit.state as ReaderLoaded).settings.palette,
        ReadingPalette.paper,
      );

      // Enter selection mode (focus may move to SelectionArea).
      readerCubit.enterSelectionMode();
      await tester.pump();
      expect((readerCubit.state as ReaderLoaded).selectionMode, isTrue);

      // The handler must still run its mapped action in selection mode.
      await sendVolume(tester, LogicalKeyboardKey.audioVolumeDown);
      await tester.pump();
      expect(
        (readerCubit.state as ReaderLoaded).settings.palette,
        ReadingPalette.night,
        reason: 'volume keys remain active (not focus-gated) in selection mode',
      );

      unawaited(readerCubit.close());
      await tester.pump();
    });

    testWidgets(
        'volume keys keep working after a sheet open + close (no focus theft '
        '— AC-A1b)', (tester) async {
      // volume-up → toggleControls so the effect is the overlay toggling.
      final readerCubit = await pumpReader(
        tester,
        controls: ReaderControlsConfig.defaults()
            .copyWith(volumeUpAction: ReaderAction.toggleControls),
      );

      // Baseline: volume-up toggles the overlay on.
      await sendVolume(tester, LogicalKeyboardKey.audioVolumeUp);
      expect((readerCubit.state as ReaderLoaded).overlayVisible, isTrue);
      // Toggle it back off so the next press is a clean on-toggle.
      await sendVolume(tester, LogicalKeyboardKey.audioVolumeUp);
      expect((readerCubit.state as ReaderLoaded).overlayVisible, isFalse);

      // Open then close a sheet (a focus-scope push/pop) — the handler is global,
      // not in the sheet's focus tree, so it survives.
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(
        showModalBottomSheet<void>(
          context: navigator.context,
          builder: (_) => const SizedBox(height: 100),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      navigator.pop();
      await tester.pump(const Duration(milliseconds: 300));

      // Post-close the handler still runs its action (overlay toggles on).
      await sendVolume(tester, LogicalKeyboardKey.audioVolumeUp);
      expect(
        (readerCubit.state as ReaderLoaded).overlayVisible,
        isTrue,
        reason: 'handler reinstated after the sheet focus scope pops',
      );

      unawaited(readerCubit.close());
      await tester.pump();
    });

    testWidgets(
        'TC-A-VOL-006: repeated volume-down at a content edge does not crash; '
        'confirmed offset unchanged immediately', (tester) async {
      // Default controls (volume-down = scrollDown). A short fixture has little
      // to scroll — repeated presses must not crash.
      final readerCubit = await pumpReader(tester);
      final confirmedBefore = readerCubit.confirmedOffset;

      for (var i = 0; i < 5; i++) {
        await sendVolume(tester, LogicalKeyboardKey.audioVolumeDown);
        await tester.pump(const Duration(milliseconds: 20));
      }

      expect(tester.takeException(), isNull);
      // No dwell elapsed → confirmed is unchanged immediately after the scrolls
      // (it advances only via the normal dwell pipeline — the 2026-06-11
      // OVERRIDE; we assert only the instantaneous post-scroll state).
      expect(readerCubit.confirmedOffset, confirmedBefore);

      unawaited(readerCubit.close());
      await tester.pump();
    });

    testWidgets(
        'the handler is detached on dispose (no cross-session effect after '
        'tear-down)', (tester) async {
      // volume-down → toggleDayNight (the easy-to-assert effect).
      final readerCubit = await pumpReader(
        tester,
        controls: ReaderControlsConfig.defaults()
            .copyWith(volumeDownAction: ReaderAction.toggleDayNight),
      );
      // While mounted, the key flips the palette (handler is live).
      await sendVolume(tester, LogicalKeyboardKey.audioVolumeDown);
      expect(
        (readerCubit.state as ReaderLoaded).settings.palette,
        ReadingPalette.night,
      );
      final paletteAtTearDown =
          (readerCubit.state as ReaderLoaded).settings.palette;

      // Tear the reader down (replace the tree → _LoadedCanvasState.dispose).
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pump();

      // A volume key after tear-down must NOT reach the (now detached) handler:
      // no further palette flip on the cubit, no exception.
      await sendVolume(tester, LogicalKeyboardKey.audioVolumeDown);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(
        (readerCubit.state as ReaderLoaded).settings.palette,
        paletteAtTearDown,
        reason: 'dispose removed the handler — no cross-session leak',
      );

      unawaited(readerCubit.close());
      await tester.pump();
    });
  });
}

/// A [ReaderActionDispatcher] double that records the action it was asked to run
/// (the handler's only observable interaction with the dispatcher). Constructed
/// with a throwaway no-op scroll primitive and no cubit interaction — `dispatch`
/// is overridden to record only.
class _RecordingDispatcher implements ReaderActionDispatcher {
  _RecordingDispatcher(this._recorded);

  final List<ReaderAction> _recorded;

  @override
  void dispatch(ReaderAction action) => _recorded.add(action);
}

/// A mutable fake clock (mirrors the reader suite): `call()` returns now,
/// [advance] moves it forward so dwell is deterministic.
class _Now {
  _Now(this._now);

  DateTime _now;

  DateTime call() => _now;

  void advance(Duration d) => _now = _now.add(d);
}
