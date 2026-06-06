// C-2 (CRITICAL — progress loss): the reader is a PUSHED route, so an Android
// hardware/gesture back pops it directly. Without a PopScope the on-exit
// sequence (settle → commit confirmed progress → flush bookmark) is bypassed
// and reading is silently lost (AC-R14/R16 defeated on the dominant exit path).
//
// This drives a REAL Navigator/system pop (NOT a direct cubit/_onBack call) via
// `WidgetTester.binding.handlePopRoute()` (the framework's hardware-back signal)
// against a real pushed `MaterialPageRoute`, and asserts `updateCurrentPage`
// runs EXACTLY once + the bookmark is flushed — proving the PopScope wires the
// exit-commit to system-back. A plain Navigator faithfully models the pushed
// route (the PopScope is Navigator-level regardless of go_router).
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
import 'package:read_log/features/reader/domain/reader_settings.dart';
import 'package:read_log/features/reader/presentation/cubit/reader_cubit.dart';
import 'package:read_log/features/reader/presentation/pages/reader_page.dart';

import '../../../helpers/fb2_fixtures.dart';
import '../../../helpers/mocks.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  late MockReaderRepository repo;
  late MockReaderSettingsStore settingsStore;
  late MockBookRepository bookRepo;
  late StreamController<ReaderSettings> settingsCtrl;
  late _Now
      now; // mutable injected clock so dwell can be advanced deterministically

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
    now = _Now(DateTime(2026, 6, 5, 9));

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
        bookRepository: bookRepo,
        parseRunner: inlineRunner,
        clock: now.call,
      )..open(book.id);

  /// Pumps a home Scaffold and **pushes** the reader as a real
  /// `MaterialPageRoute` — exactly the pushed-route shape `context.push` makes —
  /// so an Android system back pops it through the framework's route-pop cycle
  /// (the path the bug bypasses). Returns the cubit so the test drives scrolls.
  Future<ReaderCubit> pumpReaderRoute(WidgetTester tester) async {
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
    // The reader is now the top pushed route (its loaded canvas is present).
    return readerCubit;
  }

  /// Dwell-reads to [target] advancing the injected clock past the dwell floor
  /// so the page is *confirmed* (bookmark == confirmed → silent commit on exit,
  /// no Save/Keep dialog) — settled by `prepareExit` on the back.
  void dwellReadTo(ReaderCubit cubit, int target) {
    cubit.onScrollOffset(target);
    now.advance(const Duration(milliseconds: 1600));
  }

  testWidgets(
      'C-2: system/hardware back commits confirmed progress exactly once + '
      'flushes bookmark, then pops (PopScope wires the exit sequence)',
      (tester) async {
    final readerCubit = await pumpReaderRoute(tester);

    // Dwell-read forward (confirmed) so the exit commits silently.
    dwellReadTo(readerCubit, 4500); // page 3

    // Drive a REAL system back (Android hardware/gesture back). This pops the
    // route through the framework's pop cycle — NOT via a direct cubit call.
    final popped = await tester.binding.handlePopRoute();
    expect(popped, isTrue, reason: 'back handled by the route PopScope');
    await tester.pumpAndSettle();

    // The reader popped → we are back on home.
    expect(find.text('open reader'), findsOneWidget);
    expect(find.byType(ReaderScreen), findsNothing);

    // The unchanged engine write ran EXACTLY once (confirmed page 3), and the
    // resume bookmark was flushed — NEITHER happens without the PopScope.
    verify(() => bookRepo.updateCurrentPage(7, 3, now: any(named: 'now')))
        .called(1);
    verify(() => repo.saveBookmark(7, any())).called(greaterThanOrEqualTo(1));

    await readerCubit.close();
  });

  testWidgets(
      'C-2: a racing background commit + system back still commit only once '
      '(the _committed guard holds across the system-back path)',
      (tester) async {
    final readerCubit = await pumpReaderRoute(tester);
    dwellReadTo(readerCubit, 4500);

    // A background signal races with the back (user backgrounds during the pop).
    // Both run the commit path; the cubit's `_committed` guard keeps it to ONE.
    await readerCubit.notifyExit(from: ReaderExitTrigger.background);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    verify(() => bookRepo.updateCurrentPage(7, 3, now: any(named: 'now')))
        .called(1);
    expect(find.byType(ReaderScreen), findsNothing);

    await readerCubit.close();
  });

  testWidgets(
      'C-2 regression: a THROWING on-exit bookmark write must NOT trap the '
      'user — system back still pops the reader (PopScope canPop:false)',
      (tester) async {
    // A DB fault (disk full / locked / corrupt) makes the on-exit bookmark
    // write throw. The exit sequence runs that write BEFORE the pop; with
    // `canPop: false` an unguarded throw leaves the user stuck on the reader
    // (back does nothing). The guard must let the pop proceed regardless.
    when(() => repo.saveBookmark(any(), any()))
        .thenThrow(StateError('disk full'));

    final readerCubit = await pumpReaderRoute(tester);
    dwellReadTo(readerCubit, 4500); // page 3

    // Drive a REAL system back (Android hardware/gesture back).
    final popped = await tester.binding.handlePopRoute();
    expect(popped, isTrue, reason: 'back handled by the route PopScope');
    await tester.pumpAndSettle();

    // The exit must STILL proceed: the reader is gone and we are back on home —
    // the throwing bookmark write did not trap the user.
    expect(find.byType(ReaderScreen), findsNothing);
    expect(find.text('open reader'), findsOneWidget);

    await readerCubit.close();
  });
}

/// A mutable fake clock: `call()` returns the current instant; [advance] moves
/// it forward so the cubit's dwell measurement is deterministic (no real timer).
class _Now {
  _Now(this._now);

  DateTime _now;

  DateTime call() => _now;

  void advance(Duration d) => _now = _now.add(d);
}
