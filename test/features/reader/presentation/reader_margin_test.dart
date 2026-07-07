// TC-MARGIN-* (reader-polish-6 / AC-T1/T2) — the reader body's HORIZONTAL
// padding is now PROPORTIONAL to the available width: `availableWidth *
// readingMarginFraction(settings.readingMargin)`. The fixed 680
// `kReaderContentMaxWidth` `ConstrainedBox` cap is GONE — the proportional
// margin is the sole horizontal-width control (`none → fraction 0 → full width`).
//
//  * TC-MARGIN-PURE-001: the pure `readingMarginFraction` map
//    (none → 0.0, small → 0.02, medium → 0.05, large → 0.09 — strictly
//    increasing, ~doubling so the steps are clearly distinct and Small is
//    genuinely small; halved 2026-06-16 from 0.04/0.10/0.18). No `AppSpacing`
//    constants, no width — a pure fraction.
//  * TC-MARGIN-DEFAULT (AC-T2): a fresh/global-default book (margin none) lays
//    the list out with 0 horizontal padding (vertical xl unchanged) AND no 680
//    cap wraps the content (full width on every screen size).
//  * TC-MARGIN-LIVE-001 (AC-T1): changing the margin via the cubit changes the
//    list's horizontal padding live; the inset is `width * fraction`.
//  * TC-MARGIN-PROPORTIONAL (AC-T1): driven at width 400 the per-side insets are
//    0 / 8 / 20 / 36; at width 900 they are 0 / 18 / 45 / 81 — they scale with
//    screen width (Small stays small in landscape; Medium/Large stay distinct).
//  * TC-MARGIN-FULLWIDTH (AC-T2): NO ancestor `ConstrainedBox` of the reader body
//    list carries the old 680 cap, at any margin — the cap was removed.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/core/fb2/fb2_parser.dart';
import 'package:read_log/core/theme/theme.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/features/reader/domain/reader_book.dart';
import 'package:read_log/features/reader/domain/reader_settings.dart';
import 'package:read_log/features/reader/presentation/cubit/reader_cubit.dart';
import 'package:read_log/features/reader/presentation/pages/reader_page.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../helpers/fb2_fixtures.dart';
import '../../../helpers/mocks.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  group('TC-MARGIN-PURE-001: readingMarginFraction', () {
    test(
        'none → 0.0; small/medium/large → 0.02/0.05/0.09 '
        '(strictly increasing, ~doubling — Small genuinely small)', () {
      expect(readingMarginFraction(ReadingMargin.none), 0.0);
      expect(readingMarginFraction(ReadingMargin.small), 0.02);
      expect(readingMarginFraction(ReadingMargin.medium), 0.05);
      expect(readingMarginFraction(ReadingMargin.large), 0.09);

      // Strictly increasing — and each step is clearly bigger than the last
      // (AC-T1: clearly distinct; not a tiny 4–8 px run that read identical).
      expect(
        readingMarginFraction(ReadingMargin.none),
        lessThan(readingMarginFraction(ReadingMargin.small)),
      );
      expect(
        readingMarginFraction(ReadingMargin.small),
        lessThan(readingMarginFraction(ReadingMargin.medium)),
      );
      expect(
        readingMarginFraction(ReadingMargin.medium),
        lessThan(readingMarginFraction(ReadingMargin.large)),
      );
    });

    test('a width multiply gives the expected per-side inset at 400 and 900',
        () {
      // The reader applies `availableWidth * fraction`. Spot-check the values
      // the plan documents so the table is locked in (AC-T1).
      double inset(double width, ReadingMargin m) =>
          width * readingMarginFraction(m);

      // Width 400 (a phone in portrait): 0 / 8 / 20 / 36.
      expect(inset(400, ReadingMargin.none), 0);
      expect(inset(400, ReadingMargin.small), 8);
      expect(inset(400, ReadingMargin.medium), 20);
      expect(inset(400, ReadingMargin.large), 36);

      // Width 900 (a phone in landscape / a tablet): 0 / 18 / 45 / 81 — the
      // SAME setting yields a bigger gutter on a wider screen, so Small stays
      // genuinely small and Medium/Large stay distinct (the landscape fix).
      expect(inset(900, ReadingMargin.none), 0);
      expect(inset(900, ReadingMargin.small), 18);
      expect(inset(900, ReadingMargin.medium), 45);
      expect(inset(900, ReadingMargin.large), 81);
    });
  });

  group('reader body padding (widget)', () {
    late MockReaderRepository repo;
    late MockReaderSettingsStore settingsStore;
    late MockBookRepository bookRepo;
    late StreamController<ReaderSettings> settingsCtrl;

    final document = Fb2Parser.parseString(fb2WarAndPeace());
    final bytes = Uint8List.fromList(const [1, 2, 3]);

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
      settingsCtrl = StreamController<ReaderSettings>.broadcast();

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
    });

    tearDown(() async {
      await settingsCtrl.close();
    });

    Future<Fb2Document> inlineRunner(
      Uint8List b, {
      required Duration timeout,
    }) =>
        Future<Fb2Document>.value(document);

    /// The reader body list's resolved `EdgeInsets` padding (the SPL builder).
    EdgeInsets listPadding(WidgetTester tester) {
      final spl = tester.widget<ScrollablePositionedList>(
        find.byType(ScrollablePositionedList),
      );
      return spl.padding!;
    }

    /// Whether ANY ancestor `ConstrainedBox` of the reader body list still
    /// carries the old fixed 680 `kReaderContentMaxWidth` cap. After
    /// reader-polish-6 the cap is gone (the proportional margin is the sole
    /// width control), so this must be `false` at every margin (AC-T2).
    bool hasFixed680Cap(WidgetTester tester) {
      final boxes = tester.widgetList<ConstrainedBox>(
        find.ancestor(
          of: find.byType(ScrollablePositionedList),
          matching: find.byType(ConstrainedBox),
        ),
      );
      return boxes.any((b) => b.constraints.maxWidth == 680);
    }

    Future<ReaderCubit> pumpReader(
      WidgetTester tester, {
      ReaderSettings? settings,
    }) async {
      if (settings != null) {
        when(() => settingsStore.effectiveFor(any()))
            .thenAnswer((_) async => settings);
      }
      final cubit = ReaderCubit(
        repository: repo,
        settingsStore: settingsStore,
        controlsStore: stubbedControlsStore(),
        bookRepository: bookRepo,
        bookmarksRepository: stubbedBookmarksRepository(),
        parseRunner: inlineRunner,
        bookmarkThrottle: Duration.zero,
      )..open(7);
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<ReaderCubit>.value(
            value: cubit,
            child: const ReaderScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return cubit;
    }

    testWidgets(
        'TC-MARGIN-DEFAULT (AC-T2): a fresh/global-default book (margin none) '
        'has 0 horizontal padding (vertical xl unchanged) and no 680 cap',
        (tester) async {
      final cubit = await pumpReader(tester); // defaults → margin none

      final pad = listPadding(tester);
      expect(pad.left, 0, reason: 'no left gutter by default (fraction 0)');
      expect(pad.right, 0, reason: 'no right gutter by default (fraction 0)');
      // Vertical padding stays AppSpacing.xl (unchanged).
      expect(pad.top, AppSpacing.xl);
      expect(pad.bottom, AppSpacing.xl);
      // None = true full width — the old 680 cap must be absent (AC-T2).
      expect(
        hasFixed680Cap(tester),
        isFalse,
        reason: 'margin none must span full width — no 680 cap',
      );

      await cubit.close();
    });

    testWidgets(
        'TC-MARGIN-LIVE-001 (AC-T1): changing the margin changes the list '
        'horizontal padding live, proportional to width; vertical xl unchanged',
        (tester) async {
      // Pin a deterministic 800x600 surface so width is known.
      await tester.binding.setSurfaceSize(const Size(800, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final cubit = await pumpReader(tester);
      expect(listPadding(tester).left, 0); // starts at none → 0

      // Change the margin live via the cubit (as the settings sheet does).
      await cubit.setMargin(ReadingMargin.large);
      await tester.pumpAndSettle();

      final pad = listPadding(tester);
      // 800 * 0.09 = 72 per side (proportional — not a fixed token).
      expect(pad.left, 800 * readingMarginFraction(ReadingMargin.large));
      expect(pad.left, 72);
      expect(pad.right, 72);
      // Vertical padding is still xl.
      expect(pad.top, AppSpacing.xl);
      expect(pad.bottom, AppSpacing.xl);

      await cubit.close();
    });

    testWidgets(
        'TC-MARGIN-PROPORTIONAL (AC-T1): per-side insets scale with screen '
        'width — 400 → 0/8/20/36; 900 → 0/18/45/81 (Small small; steps '
        'distinct in landscape)', (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));

      Future<void> assertInsetsAt(
        WidgetTester tester,
        double width,
        Map<ReadingMargin, double> expected,
      ) async {
        await tester.binding.setSurfaceSize(Size(width, 800));
        final cubit = await pumpReader(tester);
        for (final entry in expected.entries) {
          await cubit.setMargin(entry.key);
          await tester.pumpAndSettle();
          final pad = listPadding(tester);
          expect(
            pad.left,
            entry.value,
            reason: 'width $width, ${entry.key} → ${entry.value} per side',
          );
          expect(pad.right, entry.value);
        }
        await cubit.close();
      }

      // Width 400 (phone portrait).
      await assertInsetsAt(tester, 400, const {
        ReadingMargin.none: 0,
        ReadingMargin.small: 8,
        ReadingMargin.medium: 20,
        ReadingMargin.large: 36,
      });

      // Width 900 (phone landscape / tablet): same settings, bigger gutters.
      await assertInsetsAt(tester, 900, const {
        ReadingMargin.none: 0,
        ReadingMargin.small: 18,
        ReadingMargin.medium: 45,
        ReadingMargin.large: 81,
      });
    });

    testWidgets(
        'TC-MARGIN-FULLWIDTH (AC-T2): NO ancestor ConstrainedBox carries the '
        'old 680 cap at any margin — the cap was removed', (tester) async {
      final cubit = await pumpReader(tester); // margin none
      expect(
        hasFixed680Cap(tester),
        isFalse,
        reason: 'no 680 cap at margin none',
      );

      // A non-none margin must ALSO not re-introduce the cap (proportional
      // margin is the sole width control now).
      await cubit.setMargin(ReadingMargin.medium);
      await tester.pumpAndSettle();
      expect(
        hasFixed680Cap(tester),
        isFalse,
        reason: 'no 680 cap at a non-none margin either',
      );

      await cubit.close();
    });
  });
}
