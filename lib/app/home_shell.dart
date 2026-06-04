import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/di/locator.dart';
import '../features/books/presentation/pages/books_list_page.dart';
import '../features/statistics/presentation/cubit/today_total_cubit.dart';
import '../features/statistics/presentation/pages/statistics_page.dart';

/// The app's home: two tabs (**Books** and **Stats**) behind an
/// [IndexedStack] + Material 3 [NavigationBar], with the app-wide
/// [TodayTotalCubit] provided once above both so the shared today-total app bar
/// reads one instance and survives tab switches (SP-07).
///
/// Navigation is deliberately shallow — two tabs plus pushed routes
/// (`/book/*`, `/settings`); no drawer (SP-07 key notes). Each tab is the
/// feature's own page (its own `Scaffold` + the shared `TodayTotalAppBar` +,
/// on Books, the add-book FAB), so the top bar stays identical across tabs and
/// every tab is independently runnable.
///
/// The [IndexedStack] keeps both tabs alive across switches so their cubits and
/// reactive subscriptions are not torn down each time the user toggles tabs.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  /// 0 = Books, 1 = Stats.
  int _index = 0;

  /// The two tab bodies. Each is the feature page (provides its own cubit); the
  /// app-wide [TodayTotalCubit] comes from the `BlocProvider.value` below, so
  /// the pages' shared app bar resolves it without re-creating it.
  static const List<Widget> _tabs = <Widget>[
    BooksListPage(),
    StatisticsPage(),
  ];

  void _onTabSelected(int index) {
    if (index == _index) return;
    setState(() => _index = index);
  }

  @override
  Widget build(BuildContext context) {
    // Expose the app-wide today-total ONCE above both tabs (Review-Driven
    // Updates): a single shared lazy-singleton instance, so the headline shown
    // in either tab's app bar is the same figure and one midnight timer.
    return BlocProvider<TodayTotalCubit>.value(
      value: getIt<TodayTotalCubit>(),
      child: Scaffold(
        body: IndexedStack(
          index: _index,
          children: _tabs,
        ),
        bottomNavigationBar: NavigationBar(
          key: const Key('home_nav_bar'),
          selectedIndex: _index,
          onDestinationSelected: _onTabSelected,
          destinations: const [
            NavigationDestination(
              key: Key('tab_books'),
              icon: Icon(Icons.menu_book_outlined),
              selectedIcon: Icon(Icons.menu_book),
              label: 'Books',
            ),
            NavigationDestination(
              key: Key('tab_stats'),
              icon: Icon(Icons.insights_outlined),
              selectedIcon: Icon(Icons.insights),
              label: 'Stats',
            ),
          ],
        ),
      ),
    );
  }
}
