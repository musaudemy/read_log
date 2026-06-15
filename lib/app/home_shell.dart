import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/di/locator.dart';
import '../features/books/presentation/pages/bookshelf_page.dart';
import '../features/habits/presentation/pages/habits_page.dart';
import '../features/statistics/presentation/cubit/today_total_cubit.dart';
import '../features/statistics/presentation/pages/statistics_page.dart';

/// The app's home: three tabs (**Books**, **Habits**, **Stats**) behind an
/// [IndexedStack] + Material 3 [NavigationBar], with the app-wide
/// [TodayTotalCubit] provided once above all so the shared today-total app bar
/// reads one instance and survives tab switches (SP-07 / SP-H3).
///
/// Navigation is deliberately shallow — three tabs plus pushed routes
/// (`/book/*`, `/habit/*`, `/settings`); no drawer. Each tab is the feature's
/// own page (its own `Scaffold` + the shared `TodayTotalAppBar`), so the top bar
/// stays identical across tabs and **no** habit status is added to it (the
/// headline stays "pages today" — user pick).
///
/// The Habits tab is handed an `onOpenBooksTab` callback so a habit tile's
/// "pages to go today" nudge **switches** to the Books tab (a tab switch, not a
/// pushed route — SP-H3).
///
/// The [IndexedStack] keeps all tabs alive across switches so their cubits and
/// reactive subscriptions are not torn down each time the user toggles tabs.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  /// 0 = Books, 1 = Habits, 2 = Stats.
  int _index = 0;

  static const int _booksTab = 0;

  /// The three tab bodies. Each is the feature page (provides its own cubit);
  /// the app-wide [TodayTotalCubit] comes from the `BlocProvider.value` below.
  /// Built (not `const`) because the Habits tab is handed the tab-switch
  /// callback its nudge uses to jump to the Books tab.
  late final List<Widget> _tabs = <Widget>[
    const BookshelfPage(),
    HabitsPage(onOpenBooksTab: () => _onTabSelected(_booksTab)),
    const StatisticsPage(),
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
        // reader-polish-3 Fix C / AC-Q3: with the system nav bar forced
        // transparent + contrast-enforcement off (see `AppSystemUi`), the dark
        // area behind it must come from the APP. This M3 `NavigationBar` paints
        // its `surfaceContainer` tonal surface into the bottom inset by default
        // (it pads itself by `MediaQuery.viewPadding.bottom`), so the region
        // reads as the dark tonal surface in dark mode rather than a white
        // scrim. Do NOT wrap it in a `SafeArea` / set `extendBody` — that would
        // pull the surface out of the inset and let the (now scrim-less) window
        // show, reintroducing the problem.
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
              key: Key('tab_habits'),
              icon: Icon(Icons.task_alt_outlined),
              selectedIcon: Icon(Icons.task_alt),
              label: 'Habits',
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
