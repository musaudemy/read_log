// ReaderActionDispatcher specs — Epic A / A0c (TC-A-DISP-001/002/003).
//
// The dispatcher is the SINGLE runtime home that turns a `ReaderAction` into an
// effect (ADR-A1). These specs assert the dispatch table: each action triggers
// exactly its one effect, `none` is a guaranteed no-op, and `scrollUp/Down`
// route through the ONE `scrollByViewport` primitive (a captured spy here; the
// real SPL pixel scroll is exercised at the page level in
// `reader_scroll_primitive_test.dart`).
//
// The cubit is REAL over mock repos (interfaces only — AC-R19); the brightness
// effect is observed on the controls store's `save`; the scroll effect on a spy
// `scrollByViewport` callback (the view owns the controller, A0c).
import 'dart:async';
import 'dart:typed_data';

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
import 'package:read_log/features/reader/presentation/reader_action_dispatcher.dart';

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

  // The captured scroll-spy fractions (the view-owned primitive the dispatcher
  // routes scroll actions to).
  late List<double> scrolls;

  setUp(() {
    repo = MockReaderRepository();
    settingsStore = MockReaderSettingsStore();
    controlsStore = MockReaderControlsStore();
    bookRepo = MockBookRepository();
    settingsCtrl = StreamController<ReaderSettings>.broadcast();
    controlsCtrl = StreamController<ReaderControlsConfig>.broadcast();
    scrolls = <double>[];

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
    when(() => controlsStore.save(any())).thenAnswer((_) async {});
  });

  tearDown(() async {
    await settingsCtrl.close();
    await controlsCtrl.close();
  });

  Future<Fb2Document> inlineRunner(Uint8List b, {required Duration timeout}) =>
      Future<Fb2Document>.value(document);

  /// A loaded cubit (with [initialControls] seeded onto the watch stream) plus a
  /// dispatcher wired to the scroll spy.
  Future<(ReaderCubit, ReaderActionDispatcher)> loaded({
    ReaderControlsConfig? initialControls,
  }) async {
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
    // Seed the controls watch (the open() subscription is now live).
    controlsCtrl.add(initialControls ?? ReaderControlsConfig.defaults());
    await Future<void>.delayed(Duration.zero);
    final dispatcher = ReaderActionDispatcher(
      cubit: cubit,
      scrollByViewport: scrolls.add,
    );
    return (cubit, dispatcher);
  }

  group('TC-A-DISP-001: each action triggers exactly its one effect', () {
    test('toggleControls flips overlay visibility', () async {
      final (cubit, dispatcher) = await loaded();
      final before = (cubit.state as ReaderLoaded).overlayVisible;
      dispatcher.dispatch(ReaderAction.toggleControls);
      expect((cubit.state as ReaderLoaded).overlayVisible, !before);
      await cubit.close();
    });

    test('scrollUp scrolls toward the top; confirmed unchanged immediately',
        () async {
      final (cubit, dispatcher) = await loaded();
      final confirmedBefore = cubit.confirmedOffset;
      dispatcher.dispatch(ReaderAction.scrollUp);
      // One scroll, negative (toward the top).
      expect(scrolls, [-ReaderActionDispatcher.scrollFraction]);
      // No dwell has elapsed → confirmed is unchanged immediately after a scroll
      // (it advances only via the normal dwell pipeline — the OVERRIDE).
      expect(cubit.confirmedOffset, confirmedBefore);
      await cubit.close();
    });

    test(
        'scrollDown scrolls toward the bottom; confirmed unchanged immediately',
        () async {
      final (cubit, dispatcher) = await loaded();
      final confirmedBefore = cubit.confirmedOffset;
      dispatcher.dispatch(ReaderAction.scrollDown);
      expect(scrolls, [ReaderActionDispatcher.scrollFraction]);
      expect(cubit.confirmedOffset, confirmedBefore);
      await cubit.close();
    });

    test('brightnessDown saves a lower brightness via the store', () async {
      final (cubit, dispatcher) = await loaded();
      dispatcher.dispatch(ReaderAction.brightnessDown);
      await Future<void>.delayed(Duration.zero);
      final captured = verify(() => controlsStore.save(captureAny()))
          .captured
          .single as ReaderControlsConfig;
      expect(
        captured.brightness,
        ReaderControlsConfig.brightnessMax - ReaderCubit.kBrightnessStep,
      );
      await cubit.close();
    });

    test('brightnessUp clamps at the 1.0 ceiling (no-op write at max)',
        () async {
      // Already at max → stepping up is an idempotent no-op (no save).
      final (cubit, dispatcher) = await loaded();
      dispatcher.dispatch(ReaderAction.brightnessUp);
      await Future<void>.delayed(Duration.zero);
      verifyNever(() => controlsStore.save(any()));
      await cubit.close();
    });

    test('brightnessUp from a dimmed config steps up toward 1.0', () async {
      final (cubit, dispatcher) = await loaded(
        initialControls:
            ReaderControlsConfig.defaults().copyWith(brightness: 0.5),
      );
      dispatcher.dispatch(ReaderAction.brightnessUp);
      await Future<void>.delayed(Duration.zero);
      final captured = verify(() => controlsStore.save(captureAny()))
          .captured
          .single as ReaderControlsConfig;
      expect(captured.brightness, 0.5 + ReaderCubit.kBrightnessStep);
      await cubit.close();
    });

    test('toggleDayNight flips the palette and persists per-book', () async {
      final (cubit, dispatcher) = await loaded();
      final before = (cubit.state as ReaderLoaded).settings.palette;
      expect(before, ReadingPalette.paper); // default is a day palette
      dispatcher.dispatch(ReaderAction.toggleDayNight);
      await Future<void>.delayed(Duration.zero);
      final after = (cubit.state as ReaderLoaded).settings.palette;
      // From a day palette → night (the toggle target).
      expect(after, ReadingPalette.night);
      verify(() => settingsStore.saveForBook(any(), any())).called(1);
      await cubit.close();
    });
  });

  test('TC-A-DISP-002: none is a guaranteed no-op', () async {
    final (cubit, dispatcher) = await loaded();
    final overlayBefore = (cubit.state as ReaderLoaded).overlayVisible;
    final paletteBefore = (cubit.state as ReaderLoaded).settings.palette;

    dispatcher.dispatch(ReaderAction.none);
    await Future<void>.delayed(Duration.zero);

    expect((cubit.state as ReaderLoaded).overlayVisible, overlayBefore);
    expect((cubit.state as ReaderLoaded).settings.palette, paletteBefore);
    expect(scrolls, isEmpty);
    verifyNever(() => controlsStore.save(any()));
    expect(cubit.confirmedOffset, 0);
    await cubit.close();
  });

  test(
      'TC-A-DISP-003: scrollUp/Down use ONE scrollByViewport primitive '
      '(equal magnitude, opposite sign)', () async {
    final (cubit, dispatcher) = await loaded();
    dispatcher.dispatch(ReaderAction.scrollUp);
    dispatcher.dispatch(ReaderAction.scrollDown);
    expect(scrolls.length, 2);
    // up delta == −down delta (same magnitude, opposite direction).
    expect(scrolls[0], -scrolls[1]);
    expect(scrolls[1], ReaderActionDispatcher.scrollFraction);
    await cubit.close();
  });
}
