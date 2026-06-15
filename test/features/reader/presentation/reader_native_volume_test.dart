// Reader ↔ native volume-key interception wiring — P1 / AC-P1 (the
// headless-testable half). The native `dispatchKeyEvent` consume itself is the
// on-device gate; here we prove the reader drives the VolumeKeyChannel seam:
//   * arms interception (setInterception(true)) on init WHEN volumeKeysEnabled;
//   * a forwarded native onVolumeKey dispatches the MAPPED up/down action;
//   * disables interception (setInterception(false)) on dispose;
//   * stays OFF when the master switch is off, and arms live when it flips on.
//
// The seam is injected into the locator (the reader resolves it via
// `getIt.isRegistered`), bound to the real `readlog/volume_keys` MethodChannel
// whose Dart→native calls we capture through the test binary messenger and whose
// native→Dart `onVolumeKey` we push in via `handlePlatformMessage`.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/di/locator.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/core/fb2/fb2_parser.dart';
import 'package:read_log/core/reader/volume_key_channel.dart';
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

  const channel = MethodChannel(VolumeKeyChannel.channelName);
  late TestDefaultBinaryMessenger messenger;
  late List<bool> interceptionCalls;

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
    interceptionCalls = <bool>[];
    messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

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

    // Capture Dart→native setInterception(bool) calls.
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'setInterception') {
        interceptionCalls.add(call.arguments as bool);
      }
      return null;
    });

    // Inject the seam (Android path forced) bound to the real channel so the
    // reader resolves it from the locator.
    getIt.registerSingleton<VolumeKeyChannel>(
      VolumeKeyChannel.test(channel),
    );
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(channel, null);
    if (getIt.isRegistered<VolumeKeyChannel>()) {
      await getIt<VolumeKeyChannel>().dispose();
      await getIt.unregister<VolumeKeyChannel>();
    }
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

  /// Pushes a native→Dart `onVolumeKey` call onto the channel as the host would.
  Future<void> sendNativeVolumeKey(String arg) async {
    final data = const StandardMethodCodec()
        .encodeMethodCall(MethodCall('onVolumeKey', arg));
    await messenger.handlePlatformMessage(
      VolumeKeyChannel.channelName,
      data,
      (_) {},
    );
  }

  ReaderLoaded loaded(ReaderCubit cubit) => cubit.state as ReaderLoaded;

  testWidgets(
      'enables native interception on init when the master switch is on',
      (tester) async {
    final cubit = await pumpReader(tester);

    expect(
      interceptionCalls,
      contains(true),
      reason: 'reader armed native interception on init (volumeKeysEnabled)',
    );

    await cubit.close();
    await tester.pump();
  });

  testWidgets(
      'with the master switch OFF, native interception settles DISABLED',
      (tester) async {
    // The cubit's first Loaded state carries the default (master-ON) controls,
    // so the reader briefly arms interception before the persisted master-OFF
    // controls arrive on the watch stream; the device-meaningful invariant is
    // the SETTLED state — interception ends disabled (volume normal).
    final cubit = await pumpReader(
      tester,
      controls:
          ReaderControlsConfig.defaults().copyWith(volumeKeysEnabled: false),
    );

    expect(interceptionCalls, isNotEmpty);
    expect(
      interceptionCalls.last,
      isFalse,
      reason: 'master off → interception settles disabled',
    );

    await cubit.close();
    await tester.pump();
  });

  testWidgets(
      'a forwarded native onVolumeKey dispatches the MAPPED action through the '
      'dispatcher', (tester) async {
    // Map volume-down → toggleDayNight so the effect is an easy-to-assert flip.
    final cubit = await pumpReader(
      tester,
      controls: ReaderControlsConfig.defaults()
          .copyWith(volumeDownAction: ReaderAction.toggleDayNight),
    );
    expect(loaded(cubit).settings.palette, ReadingPalette.paper);

    await sendNativeVolumeKey('down');
    await tester.pump();

    expect(
      loaded(cubit).settings.palette,
      ReadingPalette.night,
      reason: 'the native press routed through the shared dispatcher',
    );

    await cubit.close();
    await tester.pump();
  });

  testWidgets(
      'disables native interception on dispose (volume normal outside '
      'the reader)', (tester) async {
    final cubit = await pumpReader(tester);
    interceptionCalls.clear();

    // Tear the reader down → _LoadedCanvasState.dispose.
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    await tester.pump();

    expect(
      interceptionCalls,
      contains(false),
      reason: 'dispose disarmed native interception',
    );

    await cubit.close();
    await tester.pump();
  });

  testWidgets(
      'P1 hardening (Eng MEDIUM-4): with native interception ARMED, a single '
      'physical press dispatches EXACTLY once — the pure-Dart HardwareKeyboard '
      'handler stands down (locks the _nativeInterceptionActive gate)',
      (tester) async {
    // Map volume-down → toggleDayNight (paper⇄night) so a dispatch is a single
    // observable palette flip. Master ON → native interception armed.
    final cubit = await pumpReader(
      tester,
      controls: ReaderControlsConfig.defaults()
          .copyWith(volumeDownAction: ReaderAction.toggleDayNight),
    );
    expect(loaded(cubit).settings.palette, ReadingPalette.paper);

    // Simulate ONE physical volume-down press as a real device delivers it while
    // native interception is on: BOTH (a) the native host forwards the consumed
    // press via the channel AND (b) Flutter still emits a HardwareKeyboard
    // KeyDownEvent for the same key. The gate must let ONLY the native path act.
    await sendNativeVolumeKey('down'); // native path → ONE dispatch
    await tester.pump();
    final handled =
        await simulateKeyDownEvent(LogicalKeyboardKey.audioVolumeDown);
    await tester.pump();

    // The pure-Dart handler stood down (returned false → not handled) while
    // native is armed, so it did NOT also dispatch.
    expect(
      handled,
      isFalse,
      reason: 'the pure-Dart handler stands down while native is armed',
    );
    // Net effect of ONE press = ONE flip (paper → night), NOT two (which would
    // round-trip back to paper if both paths dispatched).
    expect(
      loaded(cubit).settings.palette,
      ReadingPalette.night,
      reason: 'exactly one dispatch — the gate prevented a double-fire',
    );

    await cubit.close();
    await tester.pump();
  });

  testWidgets(
      'flipping the master switch ON at runtime arms native interception live',
      (tester) async {
    // Start with the master OFF; settle, then ignore the init-time churn so the
    // assertion isolates the live flip.
    final cubit = await pumpReader(
      tester,
      controls:
          ReaderControlsConfig.defaults().copyWith(volumeKeysEnabled: false),
    );
    expect(interceptionCalls.last, isFalse, reason: 'settled disabled');
    interceptionCalls.clear();

    // The controls stream re-emits with the master ON → didUpdateWidget re-syncs.
    controlsCtrl.add(
      ReaderControlsConfig.defaults().copyWith(volumeKeysEnabled: true),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }

    expect(
      interceptionCalls,
      contains(true),
      reason: 'a live master-switch flip armed native interception',
    );

    await cubit.close();
    await tester.pump();
  });
}
