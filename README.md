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
- **Statistics** — pages-read bar charts for **day / week / month**, with a
  per-book breakdown for the selected period.
- **Reading streak** — a "🔥 N days" chip for consecutive days you've logged.
- **Auto-finish + Undo** — reaching the last page marks a book finished (with a
  one-tap Undo); a downward correction un-finishes it. Finished books stay in your
  history and statistics.
- **Backup & restore** — export all data to a JSON file you can save/share, and
  import it back losslessly on a new install (manual safety net, since there's no
  cloud).
- **Material 3, light & dark** — follows your system theme.
- **Fully offline** — works in airplane mode; no accounts, no tracking.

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
fvm flutter test                    # unit + bloc + widget + headless e2e (301 tests)
fvm flutter test integration_test   # device-grade end-to-end golden flow (needs an emulator)
```

The suite is green (301 passing), `flutter analyze` is clean, and QA scored the app
**96/100 → SHIP**.

## Documentation

- [`CLAUDE.md`](CLAUDE.md) — conventions, commands, architecture overview, the
  core algorithm, and Android build notes.
- [`docs/INDEX.md`](docs/INDEX.md) — documentation map.
- [`docs/architecture.md`](docs/architecture.md) — layers, the Drift data model,
  the progress algorithm, reactivity, midnight rollover, backup format, and how to
  add a migration.
- [`plans/2026-06-01/readlog-mvp.md`](plans/2026-06-01/readlog-mvp.md) — the full
  plan with the acceptance-criteria matrix; `qa-report.md` has the QA results.
