# Context Map — Agent & Feature Ownership

Routing for future sessions: **which sub-plan / agent owns which area, and which
files to touch** for a given kind of change. Pairs with
[`../architecture.md`](../architecture.md) (how it works) and
[`../../CLAUDE.md`](../../CLAUDE.md) (conventions).

Sub-plans live in `plans/2026-06-01/` (MVP, SP-01..10) and `plans/2026-06-04/`
(Habits + Reminders, SP-H1..H7); each has an **Implementation Result** section
describing exactly what shipped.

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
| **SP-H6** | Testing & QA (habits) | `testing` + `flutter-tester` | `test/**`, `test/e2e/habits_flow_test.dart`, `plans/2026-06-04/qa-report.md` |
| **SP-H7** | Docs update | `context-collector` / docs | `CLAUDE.md`, `README.md`, `docs/**`, `TODOS.md` |

---

## "I need to change X" → go here

| Change | Owner agent | Files |
|--------|-------------|-------|
| The progress math / clamp / streak / percent | `flutter-developer` | `lib/core/progress/progress_engine.dart` — **the only place** the `max(0,…)` clamp may live (AC-NF5) |
| The habit "met" rule / best-streak | `flutter-developer` | `lib/features/habits/domain/habit_engine.dart` — **the only place** `isMet` may live (ACH-NF2). Pure; do **not** add `currentStreak` here (reuse `ProgressEngine`) |
| Habit grid / current-streak derivation (met-days!) | `flutter-developer` | `lib/features/habits/data/habit_repository_impl.dart` — `watchHistory`/`watchCurrentStreak`/`bestStreak`; streak input is `grid.where((d)=>d.met)`, never entry-dates |
| Habit CRUD / tab / detail grid / form UX | `flutter-developer` (scaffold via `flutter-feature-builder`) | `lib/features/habits/presentation/**` (single tri-state `habit_day_cell.dart` reused by tile + grid) |
| Date/period/range logic (week start, day stepping, DST) | `flutter-developer` | `lib/core/utils/date_range.dart`, `lib/core/utils/date_x.dart` |
| DB schema (add column/table/index) + **a migration** | `flutter-developer` | `lib/core/database/tables.dart` + bump `schemaVersion`/`onUpgrade` in `app_database.dart` (**now at v2**; add a new `if (from < 3)` step), then `build_runner` (see CLAUDE.md). Migration test pattern: `test/helpers/v1_schema.dart`. Regenerated `*.g.dart` are committed. |
| A new DAO query / aggregation | `flutter-developer` | `lib/core/database/daos/{book_dao,reading_entry_dao,habit_dao}.dart` (+ regen) |
| The transactional write path / `finishedAt` rules | `flutter-developer` | `lib/features/books/data/book_repository_impl.dart` (`updateCurrentPage`) |
| Book CRUD UI / forms / detail / update-page UX | `flutter-developer` (scaffold via `flutter-feature-builder`) | `lib/features/books/presentation/**` |
| Books form/page validation (no silent clamp) | `flutter-developer` | `book_form_cubit.dart`, `progress_update_cubit.dart` — validate via `ProgressEngine.isValidPage` only |
| Per-book reminders / notification scheduling | `flutter-developer` | `lib/core/notifications/reminder_scheduler.dart` (the **only** plugin seam), `lib/features/books/presentation/cubit/book_reminder_cubit.dart` + `widgets/reminder_field.dart`; cold-start/init-isolation in `lib/main.dart` |
| Notification Android manifest / receivers / permission | `devops` | `android/app/src/main/AndroidManifest.xml` (`POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`, scheduled/boot receivers — **no** exact-alarm perms) |
| `HH:mm` time parsing/validation | `flutter-developer` | `lib/core/utils/hhmm.dart` — **the only** `HH:mm` validator (reused by reminder UI + backup reader) |
| Sparse-rows → zero-filled day series | `flutter-developer` | `lib/core/utils/zero_fill.dart` — shared by `HabitRepositoryImpl` + `StatisticsRepositoryImpl` |
| Today-total / midnight rollover | `flutter-developer` | `lib/features/statistics/presentation/cubit/today_total_cubit.dart` (habit cubits **reuse** this `MidnightScheduler` seam — don't duplicate the Timer) |
| Statistics charts / period selector / breakdown | `flutter-developer` | `lib/features/statistics/presentation/**` (fl_chart isolated in `period_bar_chart.dart`) |
| App navigation / routes / shell / app-bar / recovery | `flutter-developer` | `lib/app/**`, `lib/main.dart` |
| Theme tokens / colors / typography / shared atoms | `designer` | `lib/core/theme/**`, `lib/core/widgets/**` (tokens-only; no raw literals in features) |
| Backup format / export / import recompute | `flutter-developer` | `lib/core/backup/backup_model.dart` (**v2, reads v1**), `lib/features/backup/data/backup_service.dart` (habits raw; reschedule post-commit) |
| DI registrations / clock + scheduler seams | `flutter-developer` | `lib/core/di/locator.dart` |
| Android build / Gradle / AGP / FVM / APK | `devops` | `.fvmrc`, `android/{settings.gradle,gradle.properties,gradle/wrapper/**}` |
| Tests, QA pass, health score | `testing` + `flutter-tester` | `test/**`, `integration_test/app_test.dart`, `test/e2e/habits_flow_test.dart` |
| Docs / project memory | `context-collector` | `CLAUDE.md`, `README.md`, `docs/**`, `TODOS.md` |

---

## Shared `core/` primitives (touch with care — used by both features)

| Primitive | Path | Used by |
|-----------|------|---------|
| `ProgressEngine` (clamp, percent, isFinished, isValidPage, **currentStreak**) | `core/progress/progress_engine.dart` | books write-path, statistics, backup import, **habit current-streak** |
| `ReadingEntry` | `core/progress/reading_entry.dart` | shared domain VO |
| `DateRange` / `Period` / `daysIn` / `startOfDay` | `core/utils/date_range.dart` | statistics ranges, midnight timer, habit grid windows |
| `civilDate` / `parseCivilDate` | `core/utils/date_x.dart` | DB date (de)serialization |
| `zeroFillByDate` (sparse SUM rows → zero-filled `DatePoint`s) | `core/utils/zero_fill.dart` | statistics series **and** habit grids |
| `isValidHhmm` / `parseHhmm` / `HhmmTime` | `core/utils/hhmm.dart` | reminder form **and** backup reader |
| `Result` / `Success` / `ResultFailure` | `core/utils/result.dart` | write & form return type |
| `Failure` family (`Database`/`Validation`/`Backup`) | `core/utils/failures.dart` | typed errors |
| `ReminderScheduler` (init/schedule/cancel/rescheduleAll/dispose; `idForBook`/`payloadForBook`) | `core/notifications/reminder_scheduler.dart` | books reminder cubit, `main.dart` bootstrap, backup import reschedule |
| Theme tokens + atoms (incl. `StreakChip`, `StatTile`, `confirmDestructive`) | `core/theme/**`, `core/widgets/**` | every screen (habits **reuse** `StreakChip`/`StatTile`, no new ring) |

A change to any of these can ripple across **multiple** features and the backup
import — re-run the full suite (`fvm flutter test`) after editing.

> **Cross-feature reuse note (habits):** the habits feature deliberately reuses
> `ProgressEngine.currentStreak`, the `MidnightScheduler` seam, `StreakChip`,
> `StatTile`, `zeroFillByDate`, and `confirmDestructive` rather than re-implementing
> them. Its *only* new shared math is `HabitEngine.isMet`/`bestStreak`
> (`features/habits/domain/`). Honour these seams — grep tests enforce the
> single-definition rules.

---

## Workflow reminder

Per global instructions, every change follows **PLAN → REVIEW → TEST → IMPLEMENT**
(see `~/.claude/skills/patterns/implementation-workflow.md`). Flutter feature work
routes through `flutter-feature-builder → flutter-developer → flutter-tester`;
`flutter-debugger` handles failures. The Architector (`/start`, `/implement`)
orchestrates and runs the pre-landing review.
