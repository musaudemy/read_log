import '../domain/reader_action.dart';

/// The **presentation-side** display labels for [ReaderAction] (Epic A) — kept
/// off the framework-free domain enum (which holds only the stable storage
/// tokens). The volume-key action pickers (A1) and the tap-zone editor's
/// single/double-tap dropdowns (A2) both read these so every surface shows the
/// same human-readable name for an action.
extension ReaderActionLabel on ReaderAction {
  /// A short, human-readable label for this action (used in the settings-sheet
  /// dropdowns / the tap-zone editor). Exhaustive over the 7 cases.
  String get label {
    switch (this) {
      case ReaderAction.none:
        return 'None';
      case ReaderAction.toggleControls:
        return 'Show controls';
      case ReaderAction.scrollUp:
        return 'Scroll up';
      case ReaderAction.scrollDown:
        return 'Scroll down';
      case ReaderAction.brightnessUp:
        return 'Brightness up';
      case ReaderAction.brightnessDown:
        return 'Brightness down';
      case ReaderAction.toggleDayNight:
        return 'Day / night';
    }
  }
}
