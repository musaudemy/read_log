// Widget-test pump helper for the books feature (test-specs §6).
//
// Wraps a widget under test in a real AppTheme + Scaffold/MaterialApp so it
// resolves the ColorScheme, typography, and the AppSemanticColors extension as
// it will in the app. Optionally hosts a Bloc/Cubit via [BlocProvider].
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/theme/theme.dart';

extension PumpApp on WidgetTester {
  /// Pumps [child] inside a themed [MaterialApp] + [Scaffold].
  ///
  /// Pass [cubit] + a matching type [C]/[S] to provide a Cubit above [child]
  /// (seeded mock cubits in widget specs). [wrapInScaffold] is true by default;
  /// pass false when [child] is itself a Scaffold/Page.
  Future<void> pumpApp(
    Widget child, {
    Brightness brightness = Brightness.light,
    double textScaleFactor = 1.0,
    bool wrapInScaffold = true,
  }) async {
    final body = wrapInScaffold ? Scaffold(body: child) : child;
    await pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: brightness == Brightness.dark ? AppTheme.dark : AppTheme.light,
        home: MediaQuery(
          data: MediaQueryData(
            textScaler: TextScaler.linear(textScaleFactor),
          ),
          child: body,
        ),
      ),
    );
  }

  /// Pumps [child] with a [BlocProvider] of [cubit] above it.
  Future<void> pumpAppWithCubit<B extends StateStreamableSource<Object?>>(
    B cubit,
    Widget child, {
    Brightness brightness = Brightness.light,
    bool wrapInScaffold = true,
  }) async {
    await pumpApp(
      BlocProvider<B>.value(value: cubit, child: child),
      brightness: brightness,
      wrapInScaffold: wrapInScaffold,
    );
  }
}
