import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/di/locator.dart';
import '../features/backup/presentation/settings_page.dart';
import '../features/books/presentation/pages/book_detail_page.dart';
import '../features/habits/domain/habit.dart';
import '../features/habits/domain/habit_repository.dart';
import '../features/habits/presentation/pages/habit_detail_page.dart';
import '../features/habits/presentation/pages/habit_form_page.dart';
import '../features/reader/presentation/pages/reader_page.dart';
import 'home_shell.dart';
import 'not_found_page.dart';

/// Stable route paths/names so call-sites and tests don't hard-code strings.
abstract final class Routes {
  const Routes._();

  static const String home = '/';

  /// `/book/:id` — read-only book detail (FB2-derived; AC-R6). Build with
  /// [bookDetail]. There is **no** `/book/new` / `/book/:id/edit` manual form
  /// route — books are added only via the FB2 import funnel (sp-r5).
  static String bookDetail(int id) => '/book/$id';

  static const String habitNew = '/habit/new';

  /// `/habit/:id` — habit detail. Build with [habitDetail].
  static String habitDetail(int id) => '/habit/$id';

  /// `/habit/:id/edit` — edit form. Build with [habitEdit].
  static String habitEdit(int id) => '/habit/$id/edit';

  /// `/reader/:id` — the FB2 reader for a book. Build with [reader].
  static String reader(int id) => '/reader/$id';

  static const String settings = '/settings';

  /// `/not-found` — the explicit not-found route. Used as the cold-start
  /// fallback when a reminder deep-links a since-deleted book (SP-H4 / F-5);
  /// unmatched paths still hit [GoRouter.errorBuilder] independently.
  static const String notFound = '/not-found';
}

/// Builds the app's [GoRouter].
///
/// A shallow declarative tree (SP-07): the home [HomeShell] (Books/Habits/Stats
/// tabs) plus pushed routes for `/book/:id` (read-only detail), `/reader/:id`
/// and `/settings`. Per-screen feature cubits are created inside each page from
/// get_it; the app-wide today-total is provided once above the shell.
///
/// There is **no** manual book create/edit route (AC-R6): books are added only
/// through the FB2 import funnel on the library page. An entirely unknown path
/// hits [errorBuilder].
///
/// [initialLocation] and [navigatorKey] are injectable so tests can drive the
/// router deterministically.
GoRouter buildRouter({
  String initialLocation = Routes.home,
  GlobalKey<NavigatorState>? navigatorKey,
}) {
  return GoRouter(
    initialLocation: initialLocation,
    navigatorKey: navigatorKey,
    routes: [
      GoRoute(
        path: Routes.home,
        name: 'home',
        builder: (context, state) => const HomeShell(),
      ),
      GoRoute(
        path: '/book/:id',
        name: 'bookDetail',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          if (id == null) return const NotFoundPage();
          return BookDetailPage(bookId: id);
        },
      ),
      GoRoute(
        path: '/habit/new',
        name: 'habitNew',
        builder: (context, state) => const HabitFormPage(),
      ),
      GoRoute(
        path: '/habit/:id',
        name: 'habitDetail',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          if (id == null) return const NotFoundPage();
          return HabitDetailPage(habitId: id);
        },
      ),
      GoRoute(
        path: '/habit/:id/edit',
        name: 'habitEdit',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          if (id == null) return const NotFoundPage();
          return _HabitEditLoader(habitId: id);
        },
      ),
      GoRoute(
        path: '/reader/:id',
        name: 'reader',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          if (id == null) return const NotFoundPage();
          return ReaderPage(bookId: id);
        },
      ),
      GoRoute(
        path: Routes.settings,
        name: 'settings',
        builder: (context, state) => const SettingsPage(),
      ),
      // Explicit not-found target so a cold-start reminder for a deleted book
      // lands on the friendly 404 rather than a broken detail page (SP-H4 / F-5).
      GoRoute(
        path: Routes.notFound,
        name: 'notFound',
        builder: (context, state) => const NotFoundPage(),
      ),
    ],
    // Any unmatched path → friendly 404 (TC-WID-ROUTE-002), never a red screen.
    errorBuilder: (context, state) => const NotFoundPage(),
  );
}

/// Resolves a [Habit] by id for the edit route, then renders the
/// [HabitFormPage] seeded with it (mirrors [_BookEditLoader]). A missing habit
/// (deleted) shows the not-found screen rather than crashing.
class _HabitEditLoader extends StatelessWidget {
  const _HabitEditLoader({required this.habitId});

  final int habitId;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Habit?>(
      future: getIt<HabitRepository>().getHabit(habitId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final habit = snapshot.data;
        if (habit == null) return const NotFoundPage();
        return HabitFormPage(editing: habit);
      },
    );
  }
}
