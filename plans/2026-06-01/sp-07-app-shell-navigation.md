---
name: sp-07-app-shell-navigation
status: done
created: 2026-06-01
parent: readlog-mvp
---

# SP-07 — App Shell & Navigation

## Goal
Wire the app together: go_router routes, the home shell with the **today-total in the app bar**,
bottom navigation (Home ↔ Stats), theming applied, and app-wide Bloc/DI providers.

## What to read first
- [ ] Parent plan (AC-08, AC-NF2)
- [ ] SP-02 theme, SP-05 books pages, SP-06 `TodayTotalCubit` + stats page
- [ ] Reference: `~/.claude/skills/flutter/flutter-navigation.md`

## What to create new
- `app/router.dart` — go_router:
  - `/` → `HomeShell` (StatefulShellRoute or simple Scaffold + IndexedStack) with tabs: **Books** (SP-05 list) and **Stats** (SP-06 page).
  - `/book/new`, `/book/:id`, `/book/:id/edit` (SP-05 pages).
  - 404/fallback route.
- `app/home_shell.dart` — `Scaffold` with:
  - **AppBar** showing `TodayTotalCubit` value as a prominent pill/title: e.g. `Today · 42 pages` (uses `StatTile`/headline style). Tapping it deep-links to Stats.
  - `BottomNavigationBar` (Books / Stats) or `NavigationBar` (M3).
  - FAB on Books tab → `/book/new`.
- `app/app.dart` (finalize) — `MaterialApp.router` with `AppTheme.light/dark`, `ThemeMode.system`, `routerConfig`.
- Provider wiring: `MultiBlocProvider` / DI so `TodayTotalCubit`, `BooksCubit`, `StatisticsCubit` are available at the right scope (today-total app-wide, feature cubits per route).

## Key implementation notes
- The **today-total is the visual anchor** (user's explicit ask): bold, in the app bar, visible from the main screen, updating live.
- Keep navigation shallow (2 tabs + push routes). No drawer.
- Back/edit/delete navigation returns to sensible places (delete → pop to list).
- Respect safe areas; consistent app bar across tabs.

## Inter-module impact
- Consumes SP-05 + SP-06 surfaces; final integration point before QA (SP-08).

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-1 | App bar shows today's total prominently on the main screen (AC-08) |
| AC-2 | Today total updates live as pages are logged (AC-09) |
| AC-3 | Navigation between Books, Stats, add/edit/detail works (deep links valid) |
| AC-4 | Light/dark theming applied app-wide |
| AC-5 | FAB adds a book; flows return correctly |

## Tests
- Widget/integration: app bar reflects today total and updates after a logged page.
- Router tests: each route resolves; unknown route → fallback.

## Agent
`flutter-developer`. (Designer consulted for app-bar today-total treatment.)

---

## Review-Driven Updates (2026-06-01 — authoritative; overrides conflicts above)
- **Today-total provisioning:** register `TodayTotalCubit` as a get_it lazy singleton; expose via a single top-level
  `BlocProvider.value` above the shell so the app bar reads it; per-route feature cubits via `BlocProvider(create:)`.
- **App-bar today-total = non-interactive label** (not tappable) with a "pages today" subtitle so `0` reads as
  intentional on first run. (Stats is one tab away; removes the label-vs-button ambiguity.)
- **First-run states:** Books tab "Add your first book" CTA; Stats tab "Log some pages to see your stats."
- **`/settings` route** added — hosts Backup (export/import) from SP-10.
- **DB-open recovery:** if SP-03 surfaces a `DatabaseOpenException` init-failure state, render a recovery screen at the
  shell root instead of the normal shell (AC-18). `main.dart` bootstrap guards DI/DB init accordingly.

---

## Implementation Result (2026-06-01 — flutter-developer)

**Status: done.** App wired end-to-end: go_router routes, the home shell, the prominent app-wide
today-total, the `/settings` placeholder, and the DB-open recovery screen. `flutter analyze` = 0 issues;
`flutter test` = **261 passing** (whole suite); `dart format` idempotent.

### Files created
- `lib/app/router.dart` — `buildRouter()` (go_router 15.x): `/` → `HomeShell`; `/book/new`, `/book/:id`,
  `/book/:id/edit` (the edit route resolves the `Book` by id via `repo.getBook`, then `BookFormPage(editing:)`;
  a missing id → 404); `/settings` → `SettingsPage`; `errorBuilder` → 404. `Routes` holds typed paths.
- `lib/app/home_shell.dart` — `Scaffold` + M3 `NavigationBar` (Books/Stats) over an `IndexedStack`; the
  app-wide `TodayTotalCubit` is exposed **once** above both tabs via a top-level `BlocProvider.value`
  (shared singleton, survives tab switches). FAB lives on the Books tab.
- `lib/app/widgets/today_total_app_bar.dart` — the **prominent, non-interactive** today-total headline
  ("N" + "pages today" subtitle) for the Books (home) app bar; `BlocBuilder<TodayTotalCubit>`, FittedBox
  for large text scales, `Semantics(label: 'Today: N pages')` (key `app_bar_today_total`). No tap target.
- `lib/app/widgets/settings_action.dart` — shared Settings `IconButton` (→ `/settings`), used by both tabs.
- `lib/app/not_found_page.dart` — friendly 404 (reuses `EmptyState`) with a "Go home" action.
- `lib/app/db_recovery_screen.dart` — recovery UI ("Couldn't open your data" + **Try again**), shown by
  `main.dart` on `DatabaseOpenException` (AC-18 / F4), no crash.
- `lib/features/backup/presentation/settings_page.dart` — placeholder Settings with a **Backup** section stub
  (export/import tiles disabled; SP-10 fleshes them out). Real, no TODO-crash.

### Files changed
- `lib/app/app.dart` — finalized to `MaterialApp.router(routerConfig:…, theme: AppTheme.light,
  darkTheme: AppTheme.dark, themeMode: ThemeMode.system)`. Router built once in state; injectable for tests.
- `lib/main.dart` — bootstrap renders `DbRecoveryScreen` (inside a themed `MaterialApp`) on
  `DatabaseOpenException`; **Retry** re-runs bootstrap (resets get_it first).
- `lib/core/di/locator.dart` — `TodayTotalCubit` registration now takes optional `todayTotalClock` /
  `todayTotalScheduler` seams (default = real clock + real midnight Timer) and a `dispose: cubit.close()`
  so `getIt.reset()` cancels its midnight timer + subscription (clean teardown; no leaked timer).
- `lib/features/books/presentation/pages/books_list_page.dart` — Books tab uses `TodayTotalAppBar`;
  `BooksListPage` provides the `TodayTotalCubit` singleton when no ancestor supplies it (standalone-safe).
- `lib/features/statistics/presentation/pages/statistics_page.dart` — Stats tab keeps a plain
  `AppBar('Statistics')` + a shared `SettingsAction`; its body header keeps today-total + streak (SP-06).
  (Decision: the prominent app-bar today-total lives on the **home/Books** tab per AC-08; duplicating it on
  the Stats app bar would have collided with SP-06's `statistics_page_test`, so it was not changed there.)

### Tests (new — `test/app/`, all green)
- `home_shell_test.dart` — **TC-WID-SHELL-001** (today-total rendered as a non-interactive label; `0` reads
  intentionally; no `InkWell`/`GestureDetector` under the headline; `Semantics('Today: N pages')`),
  **TC-WID-SHELL-002** (app-bar total updates **live** 40→50 when the shared cubit emits),
  **TC-WID-NAV-001** (NavigationBar switches Books↔Stats via `selectedIndex` + hit-testable FAB;
  FAB → `/book/new`; Settings → `/settings`).
- `router_test.dart` — **TC-WID-ROUTE-001** (`/`→shell, `/book/new`→form, `/book/:id`→detail,
  `/book/:id/edit`→edit form, `/settings`→Settings, unknown id→404) + **TC-WID-ROUTE-002** (`/nope`→404,
  "Go home"→shell), driving the **real `ReadLogApp` + `buildRouter()`**.
- `db_recovery_screen_test.dart` — **TC-WID-SHELL-003** (recovery renders on DB-open failure, Retry fires,
  no crash, light+dark).
- `app_smoke_test.dart` — pumps the **real `ReadLogApp`** without throwing; live today-total through the real
  shell; navigation to `/settings`.
- Test harness helpers: `test/helpers/mock_di.dart` (real cubits over mock repos + controllable streams,
  fixed clock, inert midnight scheduler) and `test/helpers/noop_scheduler.dart`. Per project convention
  (test-specs §1.1) the shell/router widget tests mock repositories; real in-memory Drift is **not** pumped
  inside `testWidgets` (FakeAsync never advances Drift's async query completion and the in-memory DB keeps the
  isolate alive → the runner hangs — proven empirically). The obsolete SP-01 `test/widget_test.dart`
  placeholder (which it itself flagged as superseded by SP-07) was removed.

### Verification
- `flutter analyze` → **No issues found**.
- `flutter test` → **+261 / All tests passed** (no regressions in SP-01..06; the 22 `test/app/` tests green).
- `dart format` → idempotent (0 changed on re-run).
- Build sanity: `flutter analyze` clean **and** a real-`ReadLogApp` smoke `testWidgets` passes. NOTE:
  `flutter build web` **cannot** succeed for this app — `drift/native.dart` → `sqlite3` pulls in `dart:ffi`,
  which is unavailable on web. This is a pre-existing **Android-first** platform constraint of the SP-03 data
  layer (parent AC-NF6 targets `flutter build apk --debug`), unrelated to SP-07. The APK build is the
  canonical target and is verified in SP-08.

### Provisioning confirmation
The today-total is **prominent** (big headline in the home app bar), **non-interactive** (a label, no tap
target), and **provisioned app-wide** (one `getIt` lazy-singleton `TodayTotalCubit` exposed via a single
`BlocProvider.value` above the shell, shared by the app bar and the Stats screen, surviving tab switches and
updating live on writes).
