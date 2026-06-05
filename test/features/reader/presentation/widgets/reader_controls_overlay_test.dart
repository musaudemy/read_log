// Controls-overlay specs — test-specs §2.6.3 (TC-R6-OVL-001..004).
//
// Builds the overlay over a REAL ReaderCubit (mock repo + settings store) so
// the quick actions are verified end-to-end (each fires its cubit action and
// the resulting setting is persisted). The cubit is opened with a fake parse
// runner so no isolate spawns.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/fb2/fb2_parser.dart';
import 'package:read_log/core/theme/reading_theme.dart';
import 'package:read_log/features/reader/domain/reader_book.dart';
import 'package:read_log/features/reader/domain/reader_settings.dart';
import 'package:read_log/features/reader/presentation/cubit/reader_cubit.dart';
import 'package:read_log/features/reader/presentation/widgets/reader_controls_overlay.dart';

import '../../../../helpers/fb2_fixtures.dart';
import '../../../../helpers/mocks.dart';
import '../../../../helpers/pump_app.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  late MockReaderRepository repo;
  late MockReaderSettingsStore settingsStore;
  late MockBookRepository bookRepo;
  final document = Fb2Parser.parseString(fb2WarAndPeace());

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
    when(() => repo.getReaderBook(any())).thenAnswer((_) async => book);
    when(() => repo.readBookBytes(any()))
        .thenAnswer((_) async => Uint8List.fromList(const [1]));
    when(() => repo.saveBookmark(any(), any())).thenAnswer((_) async {});
    when(() => repo.saveConfirmedOffset(any(), any())).thenAnswer((_) async {});
    when(() => settingsStore.effectiveFor(any()))
        .thenAnswer((_) async => ReaderSettings.defaults);
    when(() => settingsStore.watchEffectiveFor(any()))
        .thenAnswer((_) => const Stream<ReaderSettings>.empty());
    when(() => settingsStore.saveForBook(any(), any()))
        .thenAnswer((_) async {});
    when(() => settingsStore.saveGlobal(any())).thenAnswer((_) async {});
  });

  ReaderCubit makeCubit() => ReaderCubit(
        repository: repo,
        settingsStore: settingsStore,
        bookRepository: bookRepo,
        parseRunner: (b, {required timeout}) async => document,
        clock: () => DateTime(2026, 6, 5, 9),
      );

  /// Pumps the overlay over [cubit], kicks off `open` inside the widget tree,
  /// and pumps a few frames so the FakeAsync clock drains the load to Loaded.
  /// (Explicit `pump()`s rather than `pumpAndSettle` — the overlay has no
  /// finite-ending animation to settle, and a stray ink ripple would never let
  /// `pumpAndSettle` return.)
  Future<void> pumpOverlay(WidgetTester tester, ReaderCubit cubit) async {
    cubit.open(7);
    await tester.pumpAppWithCubit<ReaderCubit>(
      cubit,
      BlocBuilder<ReaderCubit, ReaderState>(
        builder: (context, state) {
          if (state is! ReaderLoaded) return const SizedBox.shrink();
          return ReaderControlsOverlay(
            state: state,
            cubit: cubit,
            onBack: () {},
          );
        },
      ),
    );
    // Drain open()'s async + the Loaded rebuild.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  testWidgets(
      'TC-R6-OVL-001: top bar (back/title/settings) + bottom bar '
      '(progress + quick actions) are present', (tester) async {
    final cubit = makeCubit();
    await pumpOverlay(tester, cubit);

    expect(find.byKey(const Key('reader_back')), findsOneWidget);
    expect(find.text('War and Peace'), findsOneWidget);
    expect(find.byKey(const Key('reader_settings')), findsOneWidget);
    expect(find.byKey(const Key('reader_progress_label')), findsOneWidget);
    for (final k in const [
      'reader_action_daynight',
      'reader_action_font_smaller',
      'reader_action_font_larger',
      'reader_action_family',
      'reader_action_toc',
      'reader_action_orientation',
    ]) {
      expect(find.byKey(Key(k)), findsOneWidget, reason: 'missing $k');
    }
    await cubit.close();
  });

  testWidgets(
      'TC-R6-OVL-002: day/night, A−/A+, serif↔sans each fire a cubit '
      'action that persists the per-book setting', (tester) async {
    final cubit = makeCubit();
    await pumpOverlay(tester, cubit);

    await tester.tap(find.byKey(const Key('reader_action_daynight')));
    await tester.pump();
    expect(
      (cubit.state as ReaderLoaded).settings.palette,
      ReadingPalette.night,
    );

    await tester.tap(find.byKey(const Key('reader_action_font_larger')));
    await tester.pump();
    expect(
      (cubit.state as ReaderLoaded).settings.fontSizeStep,
      ReadingFontSizeStep.lg,
    );

    await tester.tap(find.byKey(const Key('reader_action_font_smaller')));
    await tester.pump();
    expect(
      (cubit.state as ReaderLoaded).settings.fontSizeStep,
      ReadingFontSizeStep.md,
    );

    await tester.tap(find.byKey(const Key('reader_action_family')));
    await tester.pump();
    expect(
      (cubit.state as ReaderLoaded).settings.fontFamily,
      ReadingFontFamily.sans,
    );

    verify(() => settingsStore.saveForBook(7, any())).called(4);
    await cubit.close();
  });

  testWidgets('TC-R6-OVL-003: orientation lock toggles + persists',
      (tester) async {
    final cubit = makeCubit();
    await pumpOverlay(tester, cubit);

    expect((cubit.state as ReaderLoaded).settings.orientationLock, isFalse);
    await tester.tap(find.byKey(const Key('reader_action_orientation')));
    await tester.pump();
    expect((cubit.state as ReaderLoaded).settings.orientationLock, isTrue);
    verify(() => settingsStore.saveForBook(7, any())).called(1);
    await cubit.close();
  });

  testWidgets('TC-R6-OVL-004: progress readout shows synthetic "page X / N"',
      (tester) async {
    final cubit = makeCubit();
    await pumpOverlay(tester, cubit);
    cubit.onScrollOffset(4500); // char 4500 → page index 3 → display page 4
    await tester.pump();
    await tester.pump();

    final loaded = cubit.state as ReaderLoaded;
    expect(loaded.displayPage, 4, reason: 'cubit derived the synthetic page');
    final label = tester.widget<Text>(
      find.byKey(const Key('reader_progress_label')),
    );
    expect(
      label.data,
      contains('p.${loaded.displayPage} / ${loaded.totalPages}'),
    );
    await cubit.close();
  });

  testWidgets('font A− disabled at min step; A+ disabled at max step',
      (tester) async {
    final cubit = makeCubit();
    await pumpOverlay(tester, cubit);

    await cubit.setFontSizeStep(ReadingFontSizeStep.xs);
    await tester.pump();
    final smaller = tester.widget<IconButton>(
      find.byKey(const Key('reader_action_font_smaller')),
    );
    expect(smaller.onPressed, isNull);

    await cubit.setFontSizeStep(ReadingFontSizeStep.xxl);
    await tester.pump();
    final larger = tester.widget<IconButton>(
      find.byKey(const Key('reader_action_font_larger')),
    );
    expect(larger.onPressed, isNull);
    await cubit.close();
  });
}
