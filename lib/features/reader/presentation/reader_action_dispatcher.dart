import '../domain/reader_action.dart';
import 'cubit/reader_cubit.dart';

/// The **single** runtime home that turns a [ReaderAction] into an effect (Epic A
/// / ADR-A1). Every configurable input surface — volume keys (A1), tap zones
/// (A2), and the always-on overlay handle — routes through `dispatch`, so there
/// is no behaviour drift between surfaces and exactly **one** dispatch `switch`
/// over [ReaderAction] in `lib/` (grep-enforced — TC-A-GREP-001).
///
/// It is a thin presentation-layer adapter:
///  * pure cubit actions ([ReaderAction.toggleControls],
///    [ReaderAction.toggleDayNight], [ReaderAction.brightnessUp] /
///    [ReaderAction.brightnessDown]) call the [ReaderCubit] directly;
///  * the scroll actions ([ReaderAction.scrollUp] / [ReaderAction.scrollDown])
///    route to a single [scrollByViewport] primitive (the view owns the scroll
///    controller — `_LoadedCanvasState`), so the viewport-fraction scroll math
///    lives in one place. `scrollUp` scrolls toward the top (a **negative**
///    delta); `scrollDown` toward the bottom (a positive delta), both by the same
///    [scrollFraction] magnitude.
///
/// **Scroll confirms via the normal dwell model (not suppressed).**
/// [scrollByViewport] is a plain CONTIGUOUS animated scroll — it deliberately
/// does NOT set the view's `_programmaticJump` guard. So reading by volume/tap
/// scroll advances confirmed progress through the EXISTING dwell pipeline (the
/// position listener fires as content scrolls → `onScrollOffset` → tracker →
/// confirms on the ≥ dwell-floor dwell), exactly like a finger-fling. Only
/// discontinuous TOC / go-to **jumps** keep the `_programmaticJump` guard.
class ReaderActionDispatcher {
  ReaderActionDispatcher({
    required ReaderCubit cubit,
    required void Function(double fraction) scrollByViewport,
  })  : _cubit = cubit,
        _scrollByViewport = scrollByViewport;

  final ReaderCubit _cubit;

  /// Scrolls the canvas by `fraction` of the viewport height (a real pixel-delta
  /// animated scroll). Owned by the view (`_LoadedCanvasState`) because the
  /// scroll controller lives there; a negative fraction scrolls toward the top.
  final void Function(double fraction) _scrollByViewport;

  /// The shared scroll magnitude (a viewport fraction) for [ReaderAction.scrollUp]
  /// / [ReaderAction.scrollDown] — under one full page so a sliver of the previous
  /// line stays visible for continuity. The single home of the fraction (no
  /// duplicated scroll math — AC-NF / TC-A-DISP-003).
  ///
  /// This is the prior near-full-page fraction (0.9) **reduced by 45%** (owner
  /// request — the volume/tap scroll was slowed once to 0.63 and then asked to go
  /// "a bit more"): `0.9 * 0.55 ≈ 0.495`, just under half a viewport. A gentle step
  /// that overlaps generously between scrolls. Kept as a derived constant so the
  /// reduction (and its baseline) stays self-documenting.
  static const double scrollFraction = _baseScrollFraction * _scrollSpeedFactor;

  /// The original near-full-page scroll magnitude before the owner's slow-down.
  static const double _baseScrollFraction = 0.9;

  /// The owner's reduction applied to [_baseScrollFraction] (1.0 − 0.45). Slowed
  /// from the first pass (0.70) on a follow-up "a bit more" request (2026-06-16).
  static const double _scrollSpeedFactor = 0.55;

  /// Runs [action]'s single effect. [ReaderAction.none] is a guaranteed no-op
  /// (an unmapped cell does nothing — never a hidden default). This is the ONLY
  /// `switch` over [ReaderAction] in `lib/` (TC-A-GREP-001).
  void dispatch(ReaderAction action) {
    switch (action) {
      case ReaderAction.none:
        return;
      case ReaderAction.toggleControls:
        _cubit.toggleOverlay();
      case ReaderAction.scrollUp:
        _scrollByViewport(-scrollFraction);
      case ReaderAction.scrollDown:
        _scrollByViewport(scrollFraction);
      case ReaderAction.brightnessUp:
        _cubit.stepBrightnessUp();
      case ReaderAction.brightnessDown:
        _cubit.stepBrightnessDown();
      case ReaderAction.toggleDayNight:
        _cubit.toggleDayNight();
    }
  }
}
