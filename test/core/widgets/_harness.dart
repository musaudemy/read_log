import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/theme/theme.dart';

/// Local test harness for the design-system atoms (SP-02).
///
/// Kept separate from the project-wide `test/helpers/pump_app.dart`
/// (authored under SP-08) so the design tests are self-contained and do not
/// depend on feature scaffolding that doesn't exist yet.
extension PumpAtom on WidgetTester {
  /// Pumps [child] inside a real [AppTheme] so atoms resolve the
  /// `ColorScheme`, typography, and the `AppSemanticColors` extension exactly
  /// as they will in the app.
  ///
  /// [brightness] selects the light or dark theme; [textScaleFactor] lets
  /// accessibility tests exercise large text.
  Future<void> pumpAtom(
    Widget child, {
    Brightness brightness = Brightness.light,
    double textScaleFactor = 1.0,
    double width = 400,
  }) async {
    await pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: brightness == Brightness.dark ? AppTheme.dark : AppTheme.light,
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(
              textScaler: TextScaler.linear(textScaleFactor),
            ),
            child: Center(
              child: SizedBox(width: width, child: child),
            ),
          ),
        ),
      ),
    );
  }
}
