# Context Map — Agent & Feature Ownership

Routing for future sessions: **which sub-plan / agent owns which area, and which
files to touch** for a given kind of change. Pairs with
[`../architecture.md`](../architecture.md) (how it works) and
[`../../CLAUDE.md`](../../CLAUDE.md) (conventions).

All sub-plans live in `plans/2026-06-01/`; each has an **Implementation Result**
section describing exactly what shipped.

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

---

## "I need to change X" → go here

| Change | Owner agent | Files |
|--------|-------------|-------|
| The progress math / clamp / streak / percent | `flutter-developer` | `lib/core/progress/progress_engine.dart` — **the only place** the `max(0,…)` clamp may live (AC-NF5) |
| Date/period/range logic (week start, day stepping, DST) | `flutter-developer` | `lib/core/utils/date_range.dart`, `lib/core/utils/date_x.dart` |
| DB schema (add column/table/index) + **a migration** | `flutter-developer` | `lib/core/database/tables.dart` + bump `schemaVersion`/`onUpgrade` in `app_database.dart`, then `build_runner` (see CLAUDE.md). Regenerated `*.g.dart` are committed. |
| A new DAO query / aggregation | `flutter-developer` | `lib/core/database/daos/{book_dao,reading_entry_dao}.dart` (+ regen) |
| The transactional write path / `finishedAt` rules | `flutter-developer` | `lib/features/books/data/book_repository_impl.dart` (`updateCurrentPage`) |
| Book CRUD UI / forms / detail / update-page UX | `flutter-developer` (scaffold via `flutter-feature-builder`) | `lib/features/books/presentation/**` |
| Books form/page validation (no silent clamp) | `flutter-developer` | `book_form_cubit.dart`, `progress_update_cubit.dart` — validate via `ProgressEngine.isValidPage` only |
| Today-total / midnight rollover | `flutter-developer` | `lib/features/statistics/presentation/cubit/today_total_cubit.dart` |
| Statistics charts / period selector / breakdown | `flutter-developer` | `lib/features/statistics/presentation/**` (fl_chart isolated in `period_bar_chart.dart`) |
| App navigation / routes / shell / app-bar / recovery | `flutter-developer` | `lib/app/**`, `lib/main.dart` |
| Theme tokens / colors / typography / shared atoms | `designer` | `lib/core/theme/**`, `lib/core/widgets/**` (tokens-only; no raw literals in features) |
| Backup format / export / import recompute | `flutter-developer` | `lib/core/backup/backup_model.dart`, `lib/features/backup/data/backup_service.dart` |
| DI registrations / the injected clock seam | `flutter-developer` | `lib/core/di/locator.dart` |
| Android build / Gradle / AGP / FVM / APK | `devops` | `.fvmrc`, `android/{settings.gradle,gradle.properties,gradle/wrapper/**}` |
| Tests, QA pass, health score | `testing` + `flutter-tester` | `test/**`, `integration_test/app_test.dart` |
| Docs / project memory | `context-collector` | `CLAUDE.md`, `README.md`, `docs/**` |

---

## Shared `core/` primitives (touch with care — used by both features)

| Primitive | Path | Used by |
|-----------|------|---------|
| `ProgressEngine` (clamp, percent, isFinished, isValidPage, currentStreak) | `core/progress/progress_engine.dart` | books write-path, statistics, backup import |
| `ReadingEntry` | `core/progress/reading_entry.dart` | shared domain VO |
| `DateRange` / `Period` / `daysIn` | `core/utils/date_range.dart` | statistics ranges, midnight timer |
| `civilDate` / `parseCivilDate` | `core/utils/date_x.dart` | DB date (de)serialization |
| `Result` / `Success` / `ResultFailure` | `core/utils/result.dart` | write & form return type |
| `Failure` family (`Database`/`Validation`/`Backup`) | `core/utils/failures.dart` | typed errors |
| Theme tokens + atoms | `core/theme/**`, `core/widgets/**` | every screen |

A change to any of these can ripple across **both** features and the backup import —
re-run the full suite (`fvm flutter test`) after editing.

---

## Workflow reminder

Per global instructions, every change follows **PLAN → REVIEW → TEST → IMPLEMENT**
(see `~/.claude/skills/patterns/implementation-workflow.md`). Flutter feature work
routes through `flutter-feature-builder → flutter-developer → flutter-tester`;
`flutter-debugger` handles failures. The Architector (`/start`, `/implement`)
orchestrates and runs the pre-landing review.
