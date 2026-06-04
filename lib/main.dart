import 'package:flutter/material.dart';

import 'app/app.dart';
import 'app/db_recovery_screen.dart';
import 'core/database/database_open_exception.dart';
import 'core/di/locator.dart';
import 'core/theme/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _bootstrap();
}

/// Initializes DI (which opens the Drift database) and runs the app, degrading
/// to a recovery screen if the database can't be opened.
///
/// Opening the DB up-front means a corrupt/unopenable store throws
/// [DatabaseOpenException] here (AC-18 / F4); instead of crashing we render
/// [DbRecoveryScreen] inside a themed [MaterialApp]. Its **Retry** re-runs this
/// bootstrap (clearing any partial registrations first), so a transient failure
/// (e.g. a briefly-locked file) can recover without a manual restart.
Future<void> _bootstrap() async {
  try {
    await configureDependencies();
    runApp(const ReadLogApp());
  } on DatabaseOpenException catch (error) {
    runApp(_RecoveryApp(message: error.message));
  }
}

/// Standalone themed app that hosts [DbRecoveryScreen] when the database can't
/// be opened. Kept separate from [ReadLogApp] because it must run with the data
/// layer unavailable (no router, no DI-backed screens).
class _RecoveryApp extends StatelessWidget {
  const _RecoveryApp({required this.message});

  final String message;

  Future<void> _retry() async {
    // Drop anything a partial bootstrap may have registered so the retry starts
    // from a clean locator, then re-run the full bootstrap.
    await getIt.reset();
    await _bootstrap();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ReadLog',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      home: DbRecoveryScreen(message: message, onRetry: _retry),
    );
  }
}
