import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/di/locator.dart';
import '../features/backup/presentation/settings_page.dart';
import '../features/books/domain/book.dart';
import '../features/books/domain/book_repository.dart';
import '../features/books/presentation/pages/book_detail_page.dart';
import '../features/books/presentation/pages/book_form_page.dart';
import 'home_shell.dart';
import 'not_found_page.dart';

/// Stable route paths/names so call-sites and tests don't hard-code strings.
abstract final class Routes {
  const Routes._();

  static const String home = '/';
  static const String bookNew = '/book/new';

  /// `/book/:id` — book detail. Build with [bookDetail].
  static String bookDetail(int id) => '/book/$id';

  /// `/book/:id/edit` — edit form. Build with [bookEdit].
  static String bookEdit(int id) => '/book/$id/edit';

  static const String settings = '/settings';
}

/// Builds the app's [GoRouter].
///
/// A shallow declarative tree (SP-07): the home [HomeShell] (Books/Stats tabs)
/// plus pushed routes for add/detail/edit and `/settings`. Per-screen feature
/// cubits are created inside each page from get_it (`BlocProvider(create:)` /
/// `factoryParam`); the app-wide today-total is provided once above the shell.
///
/// `/book/new` and `/book/:id/edit` reuse [BookFormPage] (add vs edit). The
/// edit route resolves the [Book] by id first (one-shot `repo.getBook`) and
/// hands it to the form as `editing`; an unknown id falls back to the not-found
/// screen rather than crashing. An entirely unknown path hits [errorBuilder].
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
        path: '/book/new',
        name: 'bookNew',
        builder: (context, state) => const BookFormPage(),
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
        path: '/book/:id/edit',
        name: 'bookEdit',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          if (id == null) return const NotFoundPage();
          return _BookEditLoader(bookId: id);
        },
      ),
      GoRoute(
        path: Routes.settings,
        name: 'settings',
        builder: (context, state) => const SettingsPage(),
      ),
    ],
    // Any unmatched path → friendly 404 (TC-WID-ROUTE-002), never a red screen.
    errorBuilder: (context, state) => const NotFoundPage(),
  );
}

/// Resolves a [Book] by id for the edit route, then renders the [BookFormPage]
/// seeded with it.
///
/// [BookFormPage] takes the `Book?` to edit (not an id), so the route loads it
/// once via `repo.getBook`. While loading it shows a spinner; if the book is
/// gone (deleted) it shows the not-found screen instead of crashing.
class _BookEditLoader extends StatelessWidget {
  const _BookEditLoader({required this.bookId});

  final int bookId;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Book?>(
      future: getIt<BookRepository>().getBook(bookId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final book = snapshot.data;
        if (book == null) return const NotFoundPage();
        return BookFormPage(editing: book);
      },
    );
  }
}
