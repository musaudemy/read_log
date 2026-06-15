// Reset-reading-progress dialog wiring specs — test-specs §2.7.3
// (TC-R7-DLG-RESET-001). The reading-settings PANEL's "Reset reading progress"
// ListTile (P4 / AC-P4 — the panel replaces the former bottom sheet) fires
// confirmDestructive with the blast-radius copy; Confirm → resetProgress (→
// BookRepository.resetReadingProgress); Cancel → no mutation.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/fb2/fb2_parser.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/features/reader/domain/reader_book.dart';
import 'package:read_log/features/reader/domain/reader_settings.dart';
import 'package:read_log/features/reader/presentation/cubit/reader_cubit.dart';
import 'package:read_log/features/reader/presentation/widgets/reader_settings_panel.dart';

import '../../../../helpers/fb2_fixtures.dart';
import '../../../../helpers/mocks.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  late MockReaderRepository repo;
  late MockReaderSettingsStore settingsStore;
  late MockBookRepository bookRepo;
  late StreamController<ReaderSettings> settingsCtrl;

  const book = ReaderBook(
    id: 7,
    title: 'Crime and Punishment',
    author: 'Fyodor Dostoevsky',
    filePath: 'cp.fb2',
    totalChars: 90000,
    bookmarkOffset: 0,
  );
  final document = Fb2Parser.parseString(fb2WarAndPeace());

  setUp(() {
    repo = MockReaderRepository();
    settingsStore = MockReaderSettingsStore();
    bookRepo = MockBookRepository();
    settingsCtrl = StreamController<ReaderSettings>.broadcast();

    when(() => repo.getReaderBook(any())).thenAnswer((_) async => book);
    when(() => repo.readBookBytes(any()))
        .thenAnswer((_) async => Uint8List.fromList(const [1, 2, 3]));
    when(() => repo.saveBookmark(any(), any())).thenAnswer((_) async {});
    when(() => repo.saveConfirmedOffset(any(), any())).thenAnswer((_) async {});
    when(() => settingsStore.effectiveFor(any()))
        .thenAnswer((_) async => ReaderSettings.defaults);
    when(() => settingsStore.watchEffectiveFor(any()))
        .thenAnswer((_) => settingsCtrl.stream);
    when(() => bookRepo.resetReadingProgress(any()))
        .thenAnswer((_) async => const Result.success(null));
  });

  tearDown(() async => settingsCtrl.close());

  /// Taps the reset ListTile, scrolling the panel to bring it on-screen first
  /// (the panel content can sit below the fold on a short test viewport).
  Future<void> tapResetTile(WidgetTester tester) async {
    final tile = find.byKey(const Key('reader_settings_reset'));
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();
  }

  Future<ReaderCubit> loadedCubit() async {
    final cubit = ReaderCubit(
      repository: repo,
      settingsStore: settingsStore,
      controlsStore: stubbedControlsStore(),
      bookRepository: bookRepo,
      bookmarksRepository: stubbedBookmarksRepository(),
      parseRunner: (b, {required timeout}) async => document,
    );
    await cubit.open(7);
    return cubit;
  }

  /// Hosts the [ReaderSettingsPanel] as a Scaffold's `endDrawer` and opens it
  /// (the same wiring the reader uses), then settles so the panel is on-screen.
  /// A tall surface so the lazily-built panel `ListView` lays out the bottom
  /// "Reset" section (otherwise the reset tile is never materialized off-fold).
  Future<void> openPanel(WidgetTester tester, ReaderCubit cubit) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final scaffoldKey = GlobalKey<ScaffoldState>();
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<ReaderCubit>.value(
          value: cubit,
          child: Scaffold(
            key: scaffoldKey,
            endDrawer: ReaderSettingsPanel(
              cubit: cubit,
              onCustomizeTapZones: () {},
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
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'TC-R7-DLG-RESET-001: Confirm → confirmDestructive blast-radius copy → '
      'resetReadingProgress called', (tester) async {
    final cubit = await loadedCubit();
    await openPanel(tester, cubit);

    await tapResetTile(tester);

    // The destructive confirm dialog shows the mandated blast-radius copy.
    expect(find.text('Reset reading progress?'), findsOneWidget);
    expect(
      find.textContaining('contribution to your stats and streak'),
      findsOneWidget,
    );
    expect(find.textContaining("can't be undone"), findsOneWidget);

    // Confirm → reset runs.
    await tester.tap(find.widgetWithText(FilledButton, 'Reset'));
    await tester.pumpAndSettle();
    verify(() => bookRepo.resetReadingProgress(7)).called(1);

    await cubit.close();
  });

  testWidgets('TC-R7-DLG-RESET-001: Cancel → no reset', (tester) async {
    final cubit = await loadedCubit();
    await openPanel(tester, cubit);
    await tapResetTile(tester);

    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    verifyNever(() => bookRepo.resetReadingProgress(any()));

    await cubit.close();
  });
}
