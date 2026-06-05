/// Barrel export for the ReadLog design-system atoms.
///
/// Features import this single file to compose the shared widgets — they
/// never restyle them (SP-02). Per the trim decision there is no
/// `PrimaryButton` / `AppCard` / `ConfirmDialog` here: use Material 3
/// `FilledButton` / `Card` directly, and [confirmDestructive] for confirms.
///
/// ```dart
/// import 'package:read_log/core/widgets/widgets.dart';
/// ```
library;

export 'app_text_field.dart';
export 'confirm_destructive.dart';
export 'confirm_exit_progress.dart';
export 'empty_state.dart';
export 'progress_bar.dart';
export 'read_today_chip.dart';
export 'stat_tile.dart';
export 'streak_chip.dart';
