import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/theme.dart';
import 'router.dart';

/// Root widget of the ReadLog application.
///
/// Wires the design-system themes ([AppTheme.light] / [AppTheme.dark]) following
/// the OS setting via [ThemeMode.system] (AC-NF1), and drives navigation with
/// go_router through [MaterialApp.router] (SP-07). The [GoRouter] is built once
/// and held in state so a rebuild (e.g. a theme change) does not recreate it and
/// drop the navigation stack.
///
/// [router] may be injected by tests to drive the app from a chosen location;
/// production builds the default router.
class ReadLogApp extends StatefulWidget {
  const ReadLogApp({this.router, super.key});

  /// An optional pre-built router (tests inject one); production uses the
  /// default from [buildRouter].
  final GoRouter? router;

  @override
  State<ReadLogApp> createState() => _ReadLogAppState();
}

class _ReadLogAppState extends State<ReadLogApp> {
  late final GoRouter _router = widget.router ?? buildRouter();

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'ReadLog',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      routerConfig: _router,
      // reader-polish-2 Task C / AC-P5: drive the system nav bar + status-bar
      // icons from the active theme brightness, app-wide. The `builder` runs
      // BELOW MaterialApp's theme (so `Theme.of` here is the resolved light/dark
      // theme and a system brightness switch rebuilds it) but ABOVE the router's
      // navigator, so every non-reader route inherits the brightness-correct
      // overlay. The reader pushes its own DEEPER AnnotatedRegion while on
      // screen, which wins — this never fights the reader's immersive UI.
      builder: (context, child) =>
          SystemUiTheme(child: child ?? const SizedBox.shrink()),
    );
  }
}
