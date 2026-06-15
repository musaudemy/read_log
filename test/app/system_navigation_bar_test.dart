// TC-NAVBAR-* (reader-polish-2 Task C / AC-P5) — the system navigation bar +
// status-bar icons follow the active theme brightness, app-wide, on the
// non-reader screens. The Android nav-bar buttons rendered WHITE on this app in
// dark mode (owner comments 4 + 5); this verifies the fix.
//
// Two layers, mirroring how the reader's immersive style is tested
// (reader_immersive_test.dart captures the platform channel; the COLOR style is
// an AnnotatedRegion, so we assert the rendered region value):
//
//   * PURE (TC-NAVBAR-001/002): `AppSystemUi.overlayStyle` is the single source
//     of the style — assert dark scheme → dark nav-bar fill + LIGHT icons, light
//     scheme → light nav-bar fill + DARK icons. The fill is the
//     `ColorScheme.surfaceContainer` token (matches the shell NavigationBar —
//     tokens-only, no raw literals).
//   * WIDGET (TC-NAVBAR-003/004/005/006): pump the REAL `ReadLogApp` (so the
//     `MaterialApp.builder` → `SystemUiTheme` wiring is exercised) and read the
//     app-level `AnnotatedRegion<SystemUiOverlayStyle>` value in dark, in light,
//     across a runtime brightness switch, and confirm the reader's own deeper
//     region wins on the /reader route (this app-level style never fights it).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/app/app.dart';
import 'package:read_log/app/home_shell.dart';
import 'package:read_log/app/router.dart';
import 'package:read_log/core/theme/theme.dart';

import '../helpers/mock_di.dart';
import '../helpers/mocks.dart';

void main() {
  late MockDi di;

  setUpAll(registerCommonFallbacks);
  setUp(() => di = registerMockDi());
  tearDown(() => di.dispose());

  group('TC-NAVBAR-001/002 — AppSystemUi.overlayStyle is brightness-correct',
      () {
    test(
        'TC-NAVBAR-001: dark scheme → transparent nav-bar fill + contrast OFF + '
        'LIGHT icons (status + nav)', () {
      final scheme = AppTheme.dark.colorScheme;
      final style = AppSystemUi.overlayStyle(scheme);

      // reader-polish-3 Fix C / AC-Q3: API 35 ignores an opaque nav-bar colour
      // and would paint a light contrast scrim (the white). So the fill is
      // TRANSPARENT and contrast enforcement is OFF — the app's own dark
      // surface shows through with no scrim.
      expect(style.systemNavigationBarColor, Colors.transparent);
      expect(style.systemNavigationBarContrastEnforced, isFalse);
      expect(style.systemStatusBarContrastEnforced, isFalse);
      // Icons must be LIGHT to read on the dark surface (white buttons).
      expect(style.systemNavigationBarIconBrightness, Brightness.light);
      expect(style.statusBarIconBrightness, Brightness.light);
      // Divider transparent so no hairline cuts across the edge-to-edge surface.
      expect(style.systemNavigationBarDividerColor, Colors.transparent);
    });

    test(
        'TC-NAVBAR-002: light scheme → transparent nav-bar fill + contrast OFF + '
        'DARK icons (status + nav)', () {
      final scheme = AppTheme.light.colorScheme;
      final style = AppSystemUi.overlayStyle(scheme);

      expect(style.systemNavigationBarColor, Colors.transparent);
      expect(style.systemNavigationBarContrastEnforced, isFalse);
      expect(style.systemStatusBarContrastEnforced, isFalse);
      expect(style.systemNavigationBarIconBrightness, Brightness.dark);
      expect(style.statusBarIconBrightness, Brightness.dark);
      expect(style.systemNavigationBarDividerColor, Colors.transparent);
    });
  });

  group(
      'TC-NAVBAR-003/004/005 — the real app exposes the correct overlay style',
      () {
    /// Pumps the real [ReadLogApp] on the home shell at the given platform
    /// [brightness] (driving `ThemeMode.system`), seeding the shell's streams so
    /// it settles, and returns the app-level overlay style (the outermost
    /// `AnnotatedRegion<SystemUiOverlayStyle>` `SystemUiTheme` renders).
    Future<SystemUiOverlayStyle> pumpAndReadStyle(
      WidgetTester tester,
      Brightness brightness,
    ) async {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

      await tester.pumpWidget(const ReadLogApp());
      await tester.pump();
      di.allBooks.add(const []);
      di.streak.add(0);
      di.activeHabits.add(const []);
      di.habitTotals.add(const []);
      di.todayTotal.add(0);
      await tester.pumpAndSettle();

      return _appLevelOverlayStyle(tester);
    }

    testWidgets(
        'TC-NAVBAR-003 (AC-Q3 dark): dark mode → transparent nav bar + contrast '
        'OFF + LIGHT icons', (tester) async {
      final style = await pumpAndReadStyle(tester, Brightness.dark);

      expect(find.byType(HomeShell), findsOneWidget);
      expect(style.systemNavigationBarColor, Colors.transparent);
      expect(style.systemNavigationBarContrastEnforced, isFalse);
      expect(style.systemNavigationBarIconBrightness, Brightness.light);
      expect(style.statusBarIconBrightness, Brightness.light);
    });

    testWidgets(
        'TC-NAVBAR-004 (AC-Q3 light): light mode → transparent nav bar + '
        'contrast OFF + DARK icons', (tester) async {
      final style = await pumpAndReadStyle(tester, Brightness.light);

      expect(find.byType(HomeShell), findsOneWidget);
      expect(style.systemNavigationBarColor, Colors.transparent);
      expect(style.systemNavigationBarContrastEnforced, isFalse);
      expect(style.systemNavigationBarIconBrightness, Brightness.dark);
      expect(style.statusBarIconBrightness, Brightness.dark);
    });

    testWidgets(
        'TC-NAVBAR-005: a runtime light→dark switch updates the overlay icons',
        (tester) async {
      // Start light.
      await pumpAndReadStyle(tester, Brightness.light);
      var style = _appLevelOverlayStyle(tester);
      expect(style.systemNavigationBarIconBrightness, Brightness.dark);
      // Fill is transparent in both themes (Fix C) — the icon brightness is
      // what flips with the theme.
      expect(style.systemNavigationBarColor, Colors.transparent);

      // Flip the platform to dark at runtime (user toggles system dark mode).
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();

      style = _appLevelOverlayStyle(tester);
      expect(
        style.systemNavigationBarIconBrightness,
        Brightness.light,
        reason: 'switching to dark must re-resolve to light nav-bar icons',
      );
      expect(
        style.systemNavigationBarColor,
        Colors.transparent,
        reason: 'the fill stays transparent (the app surface shows through)',
      );
    });
  });

  testWidgets(
      'TC-NAVBAR-006 (AC-P5 scope): on the /reader route the reader\'s OWN '
      'immersive AnnotatedRegion wins — the app-level style does not fight it',
      (tester) async {
    // Drive dark so the app-level style is unambiguously "dark nav bar"; the
    // reader must still paint its own reading-palette nav-bar fill on top.
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    final router = buildRouter(initialLocation: Routes.reader(1));
    await tester.pumpWidget(ReadLogApp(router: router));
    await tester.pumpAndSettle();

    // Two regions now exist: the app-level (outer) one and the reader's (inner)
    // one. The reader's is the DEEPER region, so it is the one Flutter applies
    // while the reader is the top route. Assert its value is the reader's
    // paper-palette background (NOT the app dark `surfaceContainer`) — i.e. the
    // app-level style yielded to the reader (it never overrides immersive).
    final regions = tester
        .widgetList<AnnotatedRegion<SystemUiOverlayStyle>>(
          find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
        )
        .toList();
    expect(
      regions.length,
      greaterThanOrEqualTo(2),
      reason: 'both the app-level region and the reader region are present',
    );

    final readerBg =
        ReadingThemeColors.of(ReadingPalette.paper).readingBackground;
    final appDarkFill = AppTheme.dark.colorScheme.surfaceContainer;
    final navColors =
        regions.map((r) => r.value.systemNavigationBarColor).toList();
    expect(
      navColors,
      contains(readerBg),
      reason: 'the reader paints its own reading-palette nav-bar fill',
    );
    // The deepest region (the reader's) carries the reading palette, proving the
    // app-level style does not override the reader's immersive UI.
    expect(
      navColors.last,
      isNot(appDarkFill),
      reason: 'the innermost (winning) region is the reader, not the app shell',
    );
  });
}

/// The overlay style on the **app-level** `AnnotatedRegion` that `SystemUiTheme`
/// renders (the outermost such region — it wraps the whole router via
/// `MaterialApp.builder`). On the non-reader screens it is the only one present.
SystemUiOverlayStyle _appLevelOverlayStyle(WidgetTester tester) {
  // `SystemUiTheme.build` returns the AnnotatedRegion directly; find the region
  // that descends from it (the outermost / app-level one).
  final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
    find
        .descendant(
          of: find.byType(SystemUiTheme),
          matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
        )
        .first,
  );
  return region.value;
}
