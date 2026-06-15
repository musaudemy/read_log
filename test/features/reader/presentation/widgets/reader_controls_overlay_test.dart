// Controls-overlay specs — Epic A / A5 (single top bar): TC-A-BAR-001..005.
//
// Builds the overlay over a REAL ReaderCubit (mock repo + settings store) so
// the bar actions are verified end-to-end (each fires its cubit action and the
// resulting setting is persisted). The cubit is opened with a fake parse runner
// so no isolate spawns.
//
// Epic A collapses the two control bars into ONE top bar; P3 / AC-P3 drops the
// ⋮ overflow and makes Select text a DIRECT bar button:
//   ← back · title (ellipsized) · [day/night] [TOC] [select-text] · [⚙ settings]
// The former `_BottomBar` (day/night, A−, A+, serif/sans, TOC, orientation) is
// REMOVED; font size/family/orientation/margin live in the settings sheet, TOC
// moves onto the bar, and the serif/sans family-flash label is re-homed onto
// the top bar (it no longer lives in the deleted bottom bar).
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/fb2/fb2_parser.dart';
import 'package:read_log/core/theme/reading_theme.dart';
import 'package:read_log/core/widgets/widgets.dart';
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
  // P4 / AC-P4: records whether the overlay's ⚙ button invoked its open-settings
  // callback (the panel-open action that replaced the bottom-sheet launch).
  var settingsOpened = false;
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
    settingsOpened = false;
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
        controlsStore: stubbedControlsStore(),
        bookRepository: bookRepo,
        bookmarksRepository: stubbedBookmarksRepository(),
        parseRunner: (b, {required timeout}) async => document,
        clock: () => DateTime(2026, 6, 5, 9),
      );

  /// Pumps the overlay over [cubit], kicks off `open` inside the widget tree,
  /// and pumps a few frames so the FakeAsync clock drains the load to Loaded.
  /// (Explicit `pump()`s rather than `pumpAndSettle` — the overlay has no
  /// finite-ending animation to settle, and a stray ink ripple would never let
  /// `pumpAndSettle` return.) [width] sizes the surface so the overflow-menu
  /// (narrow) vs inline (wide) branch can be exercised.
  Future<void> pumpOverlay(
    WidgetTester tester,
    ReaderCubit cubit, {
    double width = 800,
  }) async {
    cubit.open(7);
    tester.view.physicalSize = Size(width, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpAppWithCubit<ReaderCubit>(
      cubit,
      BlocBuilder<ReaderCubit, ReaderState>(
        builder: (context, state) {
          if (state is! ReaderLoaded) return const SizedBox.shrink();
          return ReaderControlsOverlay(
            state: state,
            cubit: cubit,
            onBack: () {},
            // P4 / AC-P4: the ⚙ button calls this open-settings callback (it no
            // longer opens a bottom sheet); the spec records that it fired.
            onOpenSettings: () => settingsOpened = true,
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
      'TC-A-BAR-001: exactly one control bar; the former bottom bar is absent',
      (tester) async {
    final cubit = makeCubit();
    await pumpOverlay(tester, cubit);

    // A single pinned Material strip (the top bar) — no bottom bar.
    expect(find.byKey(const Key('reader_top_bar')), findsOneWidget);
    expect(find.byKey(const Key('reader_bottom_bar')), findsNothing);

    // The former bottom-bar-only quick actions are gone (they now live in the
    // settings sheet, except TOC which moved onto the top bar).
    expect(find.byKey(const Key('reader_action_font_smaller')), findsNothing);
    expect(find.byKey(const Key('reader_action_font_larger')), findsNothing);
    expect(find.byKey(const Key('reader_action_family')), findsNothing);
    expect(find.byKey(const Key('reader_action_orientation')), findsNothing);
    await cubit.close();
  });

  testWidgets(
      'TC-A-BAR-002 (P4/AC-P4): back · title · day/night · TOC · settings all '
      'present on the top bar; day/night flips the palette, ⚙ invokes the '
      'open-settings (panel) callback — NOT a bottom sheet', (tester) async {
    final cubit = makeCubit();
    await pumpOverlay(tester, cubit);

    expect(find.byKey(const Key('reader_back')), findsOneWidget);
    expect(find.text('War and Peace'), findsOneWidget);
    expect(find.byKey(const Key('reader_action_daynight')), findsOneWidget);
    expect(find.byKey(const Key('reader_action_toc')), findsOneWidget);
    expect(find.byKey(const Key('reader_settings')), findsOneWidget);

    // Day/night flips the palette and persists.
    await tester.tap(find.byKey(const Key('reader_action_daynight')));
    await tester.pump();
    expect(
      (cubit.state as ReaderLoaded).settings.palette,
      ReadingPalette.night,
    );

    // P4 / AC-P4: the ⚙ button fires the open-settings (panel) callback — it no
    // longer pushes a modal bottom sheet from inside the overlay.
    expect(settingsOpened, isFalse);
    await tester.tap(find.byKey(const Key('reader_settings')));
    await tester.pump();
    expect(
      settingsOpened,
      isTrue,
      reason: '⚙ opens the right-side panel via its callback',
    );
    expect(find.byType(BottomSheet), findsNothing);
    await cubit.close();
  });

  testWidgets(
      'TC-A-BAR-003: TOC is on the bar and opens the TOC sheet (the only path)',
      (tester) async {
    final cubit = makeCubit();
    await pumpOverlay(tester, cubit);

    await tester.tap(find.byKey(const Key('reader_action_toc')));
    await tester.pumpAndSettle();
    // The TOC sheet opens from the bar action (its "Contents" header).
    expect(find.text('Contents'), findsOneWidget);
    await cubit.close();
  });

  testWidgets(
      'TC-A-BAR-004: the serif/sans family-flash label is re-homed onto the '
      'top bar and STILL flashes, then auto-hides', (tester) async {
    final cubit = makeCubit();
    await pumpOverlay(tester, cubit);

    // Hidden by default.
    expect(find.byKey(const Key('reader_family_flash')), findsNothing);

    // A family change sets familyLabelVisible (the existing flash mechanism).
    await cubit.setFontFamily(ReadingFontFamily.sans);
    await tester.pump();

    final flash = find.byKey(const Key('reader_family_flash'));
    expect(flash, findsOneWidget, reason: 're-homed label appears on the bar');
    expect(
      find.descendant(of: flash, matching: find.text('Sans')),
      findsOneWidget,
    );
    // It is NOT inside any (removed) bottom bar.
    expect(find.byKey(const Key('reader_bottom_bar')), findsNothing);

    // Auto-hides after the flash duration (the cubit's 1500ms timer).
    await tester.pump(const Duration(milliseconds: 1600));
    expect(find.byKey(const Key('reader_family_flash')), findsNothing);
    await cubit.close();
  });

  testWidgets(
      'TC-A-BAR-005 (P3/AC-P3): no ⋮ overflow; Select-text is a DIRECT bar '
      'button alongside back/day-night/TOC/settings (none dropped)',
      (tester) async {
    final cubit = makeCubit();
    await pumpOverlay(tester, cubit, width: 320);

    // All actions are inline bar buttons — no overflow menu.
    expect(find.byKey(const Key('reader_back')), findsOneWidget);
    expect(find.byKey(const Key('reader_action_daynight')), findsOneWidget);
    expect(find.byKey(const Key('reader_action_toc')), findsOneWidget);
    expect(find.byKey(const Key('reader_action_select')), findsOneWidget);
    expect(find.byKey(const Key('reader_action_bookmarks')), findsOneWidget);
    expect(find.byKey(const Key('reader_settings')), findsOneWidget);

    // The ⋮ overflow is gone (P3).
    expect(find.byKey(const Key('reader_overflow')), findsNothing);
    expect(find.byIcon(Icons.more_vert), findsNothing);
    await cubit.close();
  });

  testWidgets(
      'TC-C-OVL-001 (C-S1b): the bar has ONE bookmarks button (no second '
      'create-bookmark bar icon); the Epic-A actions are still present',
      (tester) async {
    final cubit = makeCubit();
    await pumpOverlay(tester, cubit);

    // The single dedicated bookmarks icon (owner: "create" lives in the sheet).
    expect(find.byKey(const Key('reader_action_bookmarks')), findsOneWidget);
    // Explicitly NO second create-bookmark bar icon in S1b.
    expect(find.byKey(const Key('reader_action_add_bookmark')), findsNothing);

    // No capability lost — the Epic-A bar actions remain.
    expect(find.byKey(const Key('reader_back')), findsOneWidget);
    expect(find.byKey(const Key('reader_action_daynight')), findsOneWidget);
    expect(find.byKey(const Key('reader_action_toc')), findsOneWidget);
    expect(find.byKey(const Key('reader_settings')), findsOneWidget);
    await cubit.close();
  });

  testWidgets(
      'TC-C-SHEET-007 (C-S1b): tapping the bookmarks button opens the '
      'bookmarks sheet (not the TOC/settings sheet)', (tester) async {
    final cubit = makeCubit();
    await pumpOverlay(tester, cubit);

    await tester.tap(find.byKey(const Key('reader_action_bookmarks')));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    // The bookmarks sheet's own surface (its create action + empty state),
    // NOT the TOC sheet's "Contents" header.
    expect(find.byKey(const Key('bookmark_create')), findsOneWidget);
    expect(find.text('Contents'), findsNothing);
    await cubit.close();
  });

  testWidgets(
      'TC-SELECT-MODE (overlay wiring, P3): the Select-text bar button enters '
      'selection mode + hides the overlay', (tester) async {
    final cubit = makeCubit();
    await pumpOverlay(tester, cubit, width: 320);

    expect((cubit.state as ReaderLoaded).selectionMode, isFalse);
    // P3: tap the direct bar button (no overflow to open first).
    await tester.tap(find.byKey(const Key('reader_action_select')));
    await tester.pump();

    final loaded = cubit.state as ReaderLoaded;
    expect(loaded.selectionMode, isTrue, reason: 'entered selection mode');
    expect(loaded.overlayVisible, isFalse, reason: 'overlay hid on entering');
    await cubit.close();
  });

  testWidgets(
      'TC-OVL-PROG-REMOVED (AC-4A): no persistent ProgressBar / progress '
      'label in the overlay (replaced by the transient page badge)',
      (tester) async {
    final cubit = makeCubit();
    await pumpOverlay(tester, cubit);
    cubit.onScrollOffset(4500); // would have driven the old readout
    await tester.pump();
    await tester.pump();

    expect(find.byType(ProgressBar), findsNothing);
    expect(find.byKey(const Key('reader_progress_label')), findsNothing);
    await cubit.close();
  });
}
