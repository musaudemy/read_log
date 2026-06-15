# ReadLog

A clean, minimalistic, **offline-only** Flutter app for tracking your daily
book-reading progress and statistics across multiple books at once. No backend, no
sign-in, no network — all your data stays on your device (SQLite via Drift).

The headline metric is **pages read today**, shown prominently in the app bar.

## Features

- **Track multiple books** — add a book (title, author, total pages, optional
  start page) and update your *current page* as you read.
- **Pages read today** — a live, prominent today-total in the home app bar,
  updated the moment you log a page.
- **Tracking & statistics** — a **Tracking** tab with three views: a **month
  calendar** of pages-read per day, a **weekly totals** list (~3 months of weeks),
  and a **monthly totals** list (rolling 12 months), each with a per-book breakdown.
- **Reading streak** — a "🔥 N days" chip for consecutive days you've logged.
- **Daily reading goal** — set a single goal like *"read ≥ 30 pages a day"* from the
  Tracking tab; each calendar day then shows a tri-state mark (✓ met / neutral for
  today-not-yet / ✗ missed). The goal is **auto-tracked from your reading** — there's
  nothing to check off; logging pages flips today's mark live, and setting a goal
  instantly shows your past performance. Clear it any time to hide the marks.
- **Per-book reminders** — flip on an optional **daily reminder** for any book to
  nudge you to log progress; tapping it opens that book. Reminders fire *around* the
  time you pick (battery-friendly, not to the exact second).
- **Auto-finish + Undo** — reaching the last page marks a book finished (with a
  one-tap Undo); a downward correction un-finishes it. Finished books stay in your
  history and statistics.
- **Backup & restore** — export all data (books, reading history, your **goal**, and
  the imported book files) to a `.zip` you can save/share, and import it back
  losslessly on a new install (manual safety net, since there's no cloud). Reminder
  settings are device-local and re-armed on restore.
- **Material 3, light & dark** — follows your system theme.
- **Fully offline** — works in airplane mode; no accounts, no tracking. Reminders
  use **local** notifications only (nothing leaves your device).

> **A note on reminders:** the first time you enable one, Android 13+ asks for
> notification permission. If you decline, the toggle simply stays off (no crash) —
> you can grant it later in system settings. Reminders are intentionally
> **inexact**: Android may fire them a little before/after the chosen time to save
> battery, so the app says *"around HH:mm"*.

## Screenshots

_TODO: add screenshots / a short demo GIF (home with today-total, book detail
update-page flow, statistics with chart + breakdown)._

## Platform

**Android.** The app uses Drift's native SQLite, which requires `dart:ffi`, so
**web is not supported**. iOS would work from the same codebase but needs a Mac to
build and has not been set up.

## Getting started

The project is pinned to **Flutter 3.35.7 / Dart 3.9.2** via
[**FVM**](https://fvm.app). Use FVM so you build on the exact pinned SDK regardless
of your global Flutter version.

```bash
# 1. Install FVM (once)
dart pub global activate fvm

# 2. Install the pinned Flutter SDK (reads .fvmrc → 3.35.7)
fvm install

# 3. Install dependencies
fvm flutter pub get

# 4. Generate Drift code (required after a clean clone)
fvm dart run build_runner build --delete-conflicting-outputs

# 5. Run on a connected Android device or emulator
fvm flutter run
```

> Generated `*.g.dart` files are committed, but a clean clone should still run
> `build_runner` once. If you change any Drift table/DAO, re-run step 4.

## Build a release / debug APK

```bash
fvm flutter build apk --debug      # debug APK
fvm flutter build apk --release    # release APK
```

The build output lands in `build/app/outputs/flutter-apk/`. See `CLAUDE.md` →
**Build / Devops Notes** for the Android Gradle/AGP/JDK configuration and offline
network tips.

## Develop & test

```bash
fvm flutter analyze                 # lint — should report 0 issues
fvm flutter test                    # unit + bloc + widget + headless e2e (522 tests)
fvm flutter test integration_test   # device-grade end-to-end golden flow (needs an emulator)
```

The suite is green (522 passing), `flutter analyze` is clean, and QA scored the app
**97/100 → SHIP**. Reminder *device behaviours* (fire, tap-to-open, reboot) are
verified manually on an Android device — see the device checklist in
`plans/2026-06-04/qa-report.md`.

## Documentation

- [`CLAUDE.md`](CLAUDE.md) — conventions, commands, architecture overview, the
  core algorithm, how a reading goal is evaluated, the reminder lifecycle, and Android
  build notes.
- [`docs/INDEX.md`](docs/INDEX.md) — documentation map.
- [`docs/architecture.md`](docs/architecture.md) — layers, the Drift data model, the
  progress algorithm, the goal met/streak derivation, the reminder/notification
  lifecycle, reactivity, midnight rollover, backup, and how to add a migration. (Some
  sections are tagged as superseded by the FB2 reader / goals epics — see CLAUDE.md
  for the current model.)
- [`plans/2026-06-01/readlog-mvp.md`](plans/2026-06-01/readlog-mvp.md) — the MVP
  plan + acceptance matrix; [`plans/2026-06-05/fb2-reader-feature.md`](plans/2026-06-05/fb2-reader-feature.md)
  — the FB2 Reader + Library epic;
  [`plans/2026-06-15/goals-and-analytics.md`](plans/2026-06-15/goals-and-analytics.md)
  — the Reading Goals + Analytics refactor (replaced Habits). Each `qa-report.md` has
  the QA results.
- [`TODOS.md`](TODOS.md) — open / deferred work.
