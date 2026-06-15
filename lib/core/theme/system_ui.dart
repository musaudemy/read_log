import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// App-wide system-UI overlay styling for the **non-reader** screens
/// (reader-polish-2 Task C / AC-P5).
///
/// On Android the system **navigation bar** and **status-bar icons** do not
/// follow the app theme automatically: by default this app rendered white
/// nav-bar buttons in dark mode (the owner's comments 4 + 5). This helper drives
/// the nav-bar / status-bar **icon brightness** from the active
/// [ColorScheme.brightness] so:
///   * **dark mode** → **light** nav-bar / status-bar icons (white buttons,
///     visible over the app's dark surface that shows through);
///   * **light mode** → **dark** icons.
///
/// **API 35 (Android 15, the app's `targetSdk`) reality (reader-polish-3 Fix C /
/// AC-Q3):** edge-to-edge is enforced and `systemNavigationBarColor` is
/// **ignored** — the OS forces a transparent nav bar and then, by default,
/// paints a light **contrast scrim** behind it (this was the white the owner
/// still saw after Task C's opaque `surfaceContainer` fill did nothing). So we:
///   * set `systemNavigationBarColor` **transparent** (opaque is ignored — let
///     the app's own dark tonal surface / dark window background show through);
///   * set `systemNavigationBarContrastEnforced: false` to **kill that scrim**
///     (and `systemStatusBarContrastEnforced: false` for symmetry).
///
/// The dark area behind the nav bar then comes from the **app** painting
/// edge-to-edge: the home shell's M3 `NavigationBar` paints
/// [ColorScheme.surfaceContainer] into the bottom inset. Tokens-only (AC-NF /
/// SP-02 AC-3) — no raw `Color(0x…)` literals; the only colours here are
/// `Colors.transparent` (a platform sentinel, not a theme colour).
///
/// Applied via an app-level [AnnotatedRegion] (see [SystemUiTheme]) that wraps
/// the whole router. The FB2 reader pushes its **own**, deeper
/// `AnnotatedRegion` (immersive reading palette) while it is the top route, and
/// the innermost region wins — so this app-level style **never fights** the
/// reader's immersive system-UI; it governs only the non-reader screens.
abstract final class AppSystemUi {
  const AppSystemUi._();

  /// The brightness-correct [SystemUiOverlayStyle] for [scheme].
  ///
  /// Pure (no `BuildContext`, no side effects) so it is directly unit-testable
  /// (TC-NAVBAR-*). The icon brightnesses are the **opposite** of the surface
  /// brightness (dark surface ⇒ light icons, and vice-versa), and the status-bar
  /// fill is left transparent (the app content / app bar shows through), which is
  /// the platform-correct edge-to-edge default.
  static SystemUiOverlayStyle overlayStyle(ColorScheme scheme) {
    final isDark = scheme.brightness == Brightness.dark;
    // Icons must contrast the *surface* they sit on: light icons on a dark
    // surface, dark icons on a light surface.
    final iconBrightness = isDark ? Brightness.light : Brightness.dark;
    // `statusBarBrightness` (iOS) is the brightness of the BAR itself, so it is
    // the surface brightness (the inverse of the icon brightness on Android).
    final barBrightness = isDark ? Brightness.dark : Brightness.light;

    return SystemUiOverlayStyle(
      // Status bar: transparent fill (content shows through), icons contrast the
      // surface. Contrast enforcement off so the OS adds no scrim (Fix C).
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: iconBrightness, // Android
      statusBarBrightness: barBrightness, // iOS
      systemStatusBarContrastEnforced: false,
      // Navigation bar (reader-polish-3 Fix C / AC-Q3): transparent fill (an
      // opaque colour is IGNORED on API 35 — the app's own dark surface / dark
      // window background shows through instead) + contrast enforcement OFF (so
      // the OS does NOT paint the light scrim that was the white nav bar). The
      // icon brightness still contrasts that surface (dark mode ⇒ light/white
      // buttons). The divider is transparent so no hairline cuts across the
      // edge-to-edge surface.
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
      systemNavigationBarIconBrightness: iconBrightness,
      systemNavigationBarDividerColor: Colors.transparent,
    );
  }
}

/// Wraps [child] in an app-level [AnnotatedRegion] that drives the system
/// navigation bar + status-bar icons from the active theme brightness
/// (reader-polish-2 Task C / AC-P5).
///
/// Place this **inside** [MaterialApp.router]'s `builder` (above the navigator)
/// so it covers every non-reader route and re-resolves on a light/dark switch
/// (it reads `Theme.of(context)`, so a system brightness change rebuilds it with
/// the new [ColorScheme]). Because it is the *outer* region, the reader's own
/// deeper `AnnotatedRegion` wins whenever the reader is the top route — keeping
/// the reader fully immersive (it owns its system-UI; this does not fight it).
class SystemUiTheme extends StatelessWidget {
  const SystemUiTheme({required this.child, super.key});

  /// The app content (the router's navigator) this style is applied over.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppSystemUi.overlayStyle(Theme.of(context).colorScheme),
      child: child,
    );
  }
}
