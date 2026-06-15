/// The shared reader-action vocabulary (Epic A / ADR-A1) — the single set of
/// effects the two configurable input surfaces (volume keys, tap zones) and the
/// always-on overlay handle can trigger. One vocabulary, one dispatcher (the
/// presentation-side `ReaderActionDispatcher`, task A0c) so there is no
/// behaviour drift between input surfaces.
///
/// A framework-free domain enum (no Flutter/Drift import). Each case has a
/// **stable storage token** ([toStorage]) so a persisted tap map survives across
/// app versions; [fromStorage] maps any unknown/removed/empty token to [none]
/// (the safe no-op) so a forward-saved map can never crash an older build. The
/// display label + icon for each action live on the **presentation** side (a UI
/// map), never here.
///
/// **Exactly 7 cases — no autoscroll** (ADR-A6: autoscroll is out of scope this
/// round; a future re-add is a pure additive case + dispatcher branch, with no
/// placeholder slot reserved now).
enum ReaderAction {
  /// No effect — the default for an unmapped tap cell (an explicit no-op, never
  /// a hidden default). Also the decode target for any unknown token.
  none,

  /// Toggle the reader controls overlay (the default center-cell tap; also the
  /// P2 fallback for a tap on any unconfigured cell).
  toggleControls,

  /// Scroll the canvas toward the top by one viewport fraction (navigation —
  /// never advances confirmed progress; the default volume-up action).
  scrollUp,

  /// Scroll the canvas toward the bottom by one viewport fraction (navigation —
  /// never advances confirmed progress; the default volume-down action).
  scrollDown,

  /// Step the in-app brightness dimmer up one notch (toward 1.0 = no dim).
  brightnessUp,

  /// Step the in-app brightness dimmer down one notch (toward the 0.15 floor).
  brightnessDown,

  /// Flip the reading palette day↔night (the same effect as the overlay's
  /// day/night quick toggle).
  toggleDayNight;

  /// The stable persistence token for this action. Used in the compact CSV the
  /// `ReaderControlsCodec` writes for the tap maps and in the volume-action
  /// columns. Stable across versions — do **not** rename a token without a
  /// migration (a rename would silently remap every stored cell).
  String toStorage() {
    switch (this) {
      case ReaderAction.none:
        return _tokenNone;
      case ReaderAction.toggleControls:
        return _tokenToggleControls;
      case ReaderAction.scrollUp:
        return _tokenScrollUp;
      case ReaderAction.scrollDown:
        return _tokenScrollDown;
      case ReaderAction.brightnessUp:
        return _tokenBrightnessUp;
      case ReaderAction.brightnessDown:
        return _tokenBrightnessDown;
      case ReaderAction.toggleDayNight:
        return _tokenToggleDayNight;
    }
  }

  /// Decodes a stored [token] back to a [ReaderAction]. The 7 known tokens
  /// round-trip; **any other** token — a future/removed name, junk, or `''` —
  /// decodes to [ReaderAction.none] (the safe no-op), never throwing. This is
  /// the cell-level forward-compat rule: one bad token degrades a single cell to
  /// `none` rather than crashing or resetting the whole map.
  static ReaderAction fromStorage(String token) {
    switch (token) {
      case _tokenToggleControls:
        return ReaderAction.toggleControls;
      case _tokenScrollUp:
        return ReaderAction.scrollUp;
      case _tokenScrollDown:
        return ReaderAction.scrollDown;
      case _tokenBrightnessUp:
        return ReaderAction.brightnessUp;
      case _tokenBrightnessDown:
        return ReaderAction.brightnessDown;
      case _tokenToggleDayNight:
        return ReaderAction.toggleDayNight;
      // 'none', any unknown/removed token, and '' → the safe no-op.
      default:
        return ReaderAction.none;
    }
  }

  // The stable storage tokens (kept private so the only access is via
  // [toStorage] / [fromStorage] — a single home for the vocabulary).
  static const String _tokenNone = 'none';
  static const String _tokenToggleControls = 'toggleControls';
  static const String _tokenScrollUp = 'scrollUp';
  static const String _tokenScrollDown = 'scrollDown';
  static const String _tokenBrightnessUp = 'brightnessUp';
  static const String _tokenBrightnessDown = 'brightnessDown';
  static const String _tokenToggleDayNight = 'toggleDayNight';
}
