# Context Map — Agent & Feature Ownership

Routing for future sessions: **which sub-plan / agent owns which area, and which
files to touch** for a given kind of change. Pairs with
[`../architecture.md`](../architecture.md) (how it works) and
[`../../CLAUDE.md`](../../CLAUDE.md) (conventions).

Sub-plans live in `plans/2026-06-01/` (MVP, SP-01..10), `plans/2026-06-04/`
(Habits + Reminders, SP-H1..H7), `plans/2026-06-05/` (FB2 Reader + Library, sp-r1..r9),
and `plans/2026-06-15/` (Reading Goals + Analytics); each has an **Implementation
Result** section describing exactly what shipped.

> ⚠️ **Partially historical.** This map was written at the Habits + Reminders baseline.
> Two later epics reshaped the codebase: **FB2 Reader + Library** (`plans/2026-06-05/`)
> and **Reading Goals + Analytics** (`plans/2026-06-15/`, schema **v8**) — the latter
> **DELETED the entire `lib/features/habits/**` tree, the `Habits` table, and
> `habit_dao.dart`**, replacing them with a single daily **Goal** folded into
> `features/statistics` (`Goal`/`GoalEngine` + the `Goals` table + `GoalDao`). Treat any
> `features/habits/**` / `habit_dao` / `HabitEngine` path below as **removed**; the
> current owners are in the goals row of the table and in CLAUDE.md.

---

## Sub-plan → area → owner agent

| Sub-plan | Area | Owner agent(s) | Primary paths |
|----------|------|----------------|---------------|
| **SP-01** | Project setup, tooling, FVM/Gradle/Android build | `flutter-feature-builder` + `devops` | `pubspec.yaml`, `.fvmrc`, `analysis_options.yaml`, `android/`, `lib/main.dart` |
| **SP-02** | Design system & theming (M3 tokens + atoms) | `designer` | `lib/core/theme/**`, `lib/core/widgets/**` |
| **SP-03** | Data layer — Drift tables, DAOs, repos, DI | `flutter-developer` | `lib/core/database/**`, `lib/features/*/data/**`, `lib/core/di/locator.dart` |
| **SP-04** | Domain & **progress engine** (pure, in `core/`) | `flutter-developer` + `flutter-tester` | `lib/core/progress/**`, `lib/core/utils/{date_range,date_x,result,failures}.dart` |
| **SP-05** | Books feature — CRUD + update-page | `flutter-feature-builder` → `flutter-developer` | `lib/features/books/**` |
| **SP-06** | Statistics — charts, today-total, streak | `flutter-feature-builder` → `flutter-developer` | `lib/features/statistics/**` |
| **SP-07** | App shell, navigation, settings route, recovery | `flutter-developer` | `lib/app/**`, `lib/main.dart` |
| **SP-08** | Testing & QA pass | `testing` + `flutter-tester` | `test/**`, `integration_test/**`, `plans/2026-06-01/qa-report.md` |
| **SP-09** | Docs & project memory | `context-collector` / docs | `CLAUDE.md`, `README.md`, `docs/**` |
| **SP-10** | JSON export / import backup (MVP) | `flutter-developer` | `lib/core/backup/**`, `lib/features/backup/**` |

### Habits + Reminders (`plans/2026-06-04/`)

| Sub-plan | Area | Owner agent(s) | Primary paths |
|----------|------|----------------|---------------|
| **SP-H1** | Habit data layer + **Drift migration v1→v2** (Habits table; Books reminder/category columns) | `flutter-developer` | `lib/core/database/{tables.dart,app_database.dart,daos/habit_dao.dart}`, `lib/features/habits/{domain,data}/**`, `test/helpers/v1_schema.dart` |
| **SP-H2** | Habit domain engine (pure: `isMet`, `bestStreak`) + derived grid/streak read-paths (TDD) | `flutter-developer` + `flutter-tester` | `lib/features/habits/domain/{habit_engine,habit_day}.dart`, `lib/features/habits/data/habit_repository_impl.dart`, `lib/core/utils/zero_fill.dart` |
| **SP-H3** | Habits feature UI + the `Books｜Habits｜Stats` tab + `/habit/*` routes | `flutter-feature-builder` → `flutter-developer` | `lib/features/habits/presentation/**`, `lib/app/{home_shell,router}.dart` |
| **SP-H4** | Per-book reminders & local notifications | `flutter-developer` + `devops` | `lib/core/notifications/**`, `lib/core/utils/hhmm.dart`, `lib/main.dart`, `lib/features/books/**` (reminder UI + cancel-on-delete), `android/app/src/main/AndroidManifest.xml` |
| **SP-H5** | Backup **v2** (habits + reminders; reads v1) | `flutter-developer` | `lib/core/backup/backup_model.dart`, `lib/features/backup/data/backup_service.dart` |
| **SP-H6** | Testing & QA (habits) | `testing` + `flutter-tester` | `test/**`, `test/e2e/habits_flow_test.dart` *(deleted at v8)*, `plans/2026-06-04/qa-report.md` |
| **SP-H7** | Docs update | `context-collector` / docs | `CLAUDE.md`, `README.md`, `docs/**`, `TODOS.md` |

### Reading Goals + Analytics (`plans/2026-06-15/` — schema v8, **replaced Habits**)

| Stage | Area | Owner agent(s) | Primary paths |
|-------|------|----------------|---------------|
| **Stage 0** | Schema **v8** (DROP `Habits`, CREATE `Goals`) + Goals data layer + `GoalEngine` + DB-layer habit removal | `flutter-developer` + `flutter-tester` | `lib/core/database/{tables.dart,app_database.dart,daos/goal_dao.dart}`, `lib/features/statistics/domain/{goal,goal_engine}.dart`, `lib/features/statistics/{domain,data}/statistics_repository*.dart`, `test/helpers/v7_schema.dart`, `test/core/database/app_database_migration_test.dart` |
| **Stage 1** | Remove `features/habits/**` shell + nav (3→2 tabs, Stats→Tracking) + test-helper/locator pruning | `flutter-developer` | deleted `lib/features/habits/**`, `lib/app/{home_shell,router}.dart`, `lib/core/di/locator.dart`, `test/helpers/**` |
| **Stage 2a/2b** | Two-axis `StatisticsCubit` (period + navigable anchor) + the month-grid/week/month fold helpers + the new views (calendar/weekly/monthly + `period_navigator`); delete `period_bar_chart.dart` | `designer` → `flutter-developer` | `lib/core/utils/date_range.dart`, `lib/features/statistics/presentation/{cubit,widgets,pages}/**` |
| **Stage 3** | Goal setup UI (`GoalCubit` + `goal_edit_sheet`) + the calendar tri-state marks | `designer` → `flutter-developer` | `lib/features/statistics/presentation/{cubit/goal_cubit.dart,widgets/{goal_edit_sheet,month_calendar_view}.dart,pages/statistics_page.dart}` |
| **Stage 4** | e2e + docs | `flutter-tester` | `test/e2e/goals_flow_test.dart`, `CLAUDE.md`, `docs/**`, `TODOS.md` |

---

## "I need to change X" → go here

| Change | Owner agent | Files |
|--------|-------------|-------|
| The progress math / clamp / streak / percent | `flutter-developer` | `lib/core/progress/progress_engine.dart` — **the only place** the `max(0,…)` clamp may live (AC-NF5) |
| The goal "met" rule | `flutter-developer` | `lib/features/statistics/domain/goal_engine.dart` — **the only place** `isMet` may live (AC-G3, `goal_engine_grep_test.dart`). Pure; do **not** add `currentStreak` here (reuse `ProgressEngine`). *(Replaced the deleted `habit_engine.dart`.)* |
| Goal CRUD + per-day goal-met derivation (met-days!) | `flutter-developer` | `lib/features/statistics/{domain/statistics_repository.dart,data/statistics_repository_impl.dart}` — `watchDailyGoal`/`setDailyGoal`/`clearDailyGoal`/`goalMetByDate`; the calendar streak input is the met-days, never entry-dates. *(Replaced `habit_repository_impl.dart`.)* |
| Goal setup sheet / calendar marks / Tracking views | `flutter-developer` (scaffold via `flutter-feature-builder`) | `lib/features/statistics/presentation/{cubit/goal_cubit.dart,widgets/{goal_edit_sheet,month_calendar_view,weekly_totals_view,monthly_totals_view,period_navigator}.dart}`. *(Replaced the deleted `features/habits/presentation/**`.)* |
| Date/period/range logic (week start, day stepping, DST) | `flutter-developer` | `lib/core/utils/date_range.dart`, `lib/core/utils/date_x.dart` |
| DB schema (add column/table/index) + **a migration** | `flutter-developer` | `lib/core/database/tables.dart` + bump `schemaVersion`/`onUpgrade` in `app_database.dart` (**now at v8**; add a new `if (from < 9)` step), then `build_runner` (see CLAUDE.md). Migration test pattern: `test/helpers/v7_schema.dart`. Regenerated `*.g.dart` are committed. |
| A new DAO query / aggregation | `flutter-developer` | `lib/core/database/daos/{book_dao,reading_entry_dao,goal_dao}.dart` (+ regen) |
| The transactional write path / `finishedAt` rules | `flutter-developer` | `lib/features/books/data/book_repository_impl.dart` (`updateCurrentPage`) |
| Book CRUD UI / forms / detail / update-page UX | `flutter-developer` (scaffold via `flutter-feature-builder`) | `lib/features/books/presentation/**` |
| Books form/page validation (no silent clamp) | `flutter-developer` | `book_form_cubit.dart`, `progress_update_cubit.dart` — validate via `ProgressEngine.isValidPage` only |
| Per-book reminders / notification scheduling | `flutter-developer` | `lib/core/notifications/reminder_scheduler.dart` (the **only** plugin seam), `lib/features/books/presentation/cubit/book_reminder_cubit.dart` + `widgets/reminder_field.dart`; cold-start/init-isolation in `lib/main.dart` |
| Notification Android manifest / receivers / permission | `devops` | `android/app/src/main/AndroidManifest.xml` (`POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`, scheduled/boot receivers — **no** exact-alarm perms) |
| `HH:mm` time parsing/validation | `flutter-developer` | `lib/core/utils/hhmm.dart` — **the only** `HH:mm` validator (reused by reminder UI + backup reader) |
| Sparse-rows → zero-filled day series | `flutter-developer` | `lib/core/utils/zero_fill.dart` — shared by the statistics series **and** the goal calendar marks (both in `StatisticsRepositoryImpl`) |
| Today-total / midnight rollover | `flutter-developer` | `lib/features/statistics/presentation/cubit/today_total_cubit.dart` (`StatisticsCubit` **reuses** this `MidnightScheduler` seam for the calendar marks/streak rollover — don't duplicate the Timer) |
| Statistics views / period nav / breakdown | `flutter-developer` | `lib/features/statistics/presentation/**` — the Day month-calendar / Week / Month views + `period_navigator` (the `period_bar_chart.dart` was **deleted** at v8; `fl_chart` is no longer used by any `lib/` code) |
| App navigation / routes / shell / app-bar / recovery | `flutter-developer` | `lib/app/**`, `lib/main.dart` |
| Theme tokens / colors / typography / shared atoms | `designer` | `lib/core/theme/**`, `lib/core/widgets/**` (tokens-only; no raw literals in features) |
| Backup format / export / import recompute | `flutter-developer` | `lib/core/backup/{snapshot,backup_archive}.dart` (**backup v3** — generic schema-driven snapshot + zip-with-`.fb2`), `lib/features/backup/data/backup_service.dart` (recompute via `ProgressEngine.recomputeBook`; `Goals` flows through generically; an old backup's `habits` rows are silently dropped on import) |
| DI registrations / clock + scheduler seams | `flutter-developer` | `lib/core/di/locator.dart` |
| Android build / Gradle / AGP / FVM / APK | `devops` | `.fvmrc`, `android/{settings.gradle,gradle.properties,gradle/wrapper/**}` |
| Tests, QA pass, health score | `testing` + `flutter-tester` | `test/**`, `integration_test/app_test.dart`, `test/e2e/{golden_flow,goals_flow,fb2_golden_flow}_test.dart` |
| Docs / project memory | `context-collector` | `CLAUDE.md`, `README.md`, `docs/**`, `TODOS.md` |

---

## Shared `core/` primitives (touch with care — used by both features)

| Primitive | Path | Used by |
|-----------|------|---------|
| `ProgressEngine` (clamp, percent, isFinished, isValidPage, **currentStreak**) | `core/progress/progress_engine.dart` | books write-path, statistics, backup import, **goal met-day streak** |
| `ReadingEntry` | `core/progress/reading_entry.dart` | shared domain VO |
| `DateRange` / `Period` / `daysIn` / `startOfDay` (+ `monthGridDays`/`weeksIn`/`monthsIn` folds) | `core/utils/date_range.dart` | statistics ranges, midnight timer, the calendar/week/month Tracking windows |
| `civilDate` / `parseCivilDate` | `core/utils/date_x.dart` | DB date (de)serialization |
| `zeroFillByDate` (sparse SUM rows → zero-filled `DatePoint`s) | `core/utils/zero_fill.dart` | statistics series **and** the goal calendar marks |
| `isValidHhmm` / `parseHhmm` / `HhmmTime` | `core/utils/hhmm.dart` | reminder form **and** backup reader |
| `Result` / `Success` / `ResultFailure` | `core/utils/result.dart` | write & form return type |
| `Failure` family (`Database`/`Validation`/`Backup`) | `core/utils/failures.dart` | typed errors |
| `ReminderScheduler` (init/schedule/cancel/rescheduleAll/dispose; `idForBook`/`payloadForBook`) | `core/notifications/reminder_scheduler.dart` | books reminder cubit, `main.dart` bootstrap, backup import reschedule |
| Theme tokens + atoms (incl. `StreakChip`, `StatTile`, `confirmDestructive`) | `core/theme/**`, `core/widgets/**` | every screen (habits **reuse** `StreakChip`/`StatTile`, no new ring) |

A change to any of these can ripple across **multiple** features and the backup
import — re-run the full suite (`fvm flutter test`) after editing.

> **Cross-feature reuse note (the daily Goal):** the Goal lives **inside**
> `features/statistics` (NOT a new top-level feature — it avoids a cross-feature import,
> since the calendar needs the goal-met flags) and deliberately reuses
> `ProgressEngine.currentStreak`, the `MidnightScheduler` seam, `zeroFillByDate`,
> `sumByDateInRange`, and `confirmDestructive` rather than re-implementing them. Its
> *only* new shared math is `GoalEngine.isMet` (`features/statistics/domain/`) — the
> single "met" rule. Honour these seams — grep tests enforce the single-definition rules.
> *(This replaced the old habits reuse note: `HabitEngine` and `features/habits/**` are gone.)*

---

## Workflow reminder

Per global instructions, every change follows **PLAN → REVIEW → TEST → IMPLEMENT**
(see `~/.claude/skills/patterns/implementation-workflow.md`). Flutter feature work
routes through `flutter-feature-builder → flutter-developer → flutter-tester`;
`flutter-debugger` handles failures. The Architector (`/start`, `/implement`)
orchestrates and runs the pre-landing review.
