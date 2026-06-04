---
name: sp-h4-reminders-notifications
status: done
created: 2026-06-04
parent: habits-feature
---

# SP-H4 — Per-Book Reminders & Local Notifications

## Goal
Optional daily per-book reminder → scheduled local notification → tapping opens that book to log
progress. New, isolated notification infrastructure with graceful permission handling.

## What to read first
- Parent plan (ACH-07/08/09); `lib/main.dart` (bootstrap), `lib/app/router.dart` (deep link to `/book/:id`)
- `lib/features/books/presentation/{pages,cubit}/**` (where the reminder toggle lives) + `Books` reminder columns (SP-H1)
- Reference: `~/.claude/skills/flutter/flutter-networking.md` (service patterns); flutter_local_notifications + timezone docs

## Dependencies (pin for Flutter 3.35.7 / Dart 3.9.2 — verify `pub get`)
`flutter_local_notifications`, `timezone`, `flutter_timezone`. Use `flutter pub add`; record resolved versions.

## What to create / change
- `core/notifications/reminder_scheduler.dart` — wraps the plugin:
  - `init()` — init plugin, create the Android channel ("Reading reminders"), `tz.initializeTimeZones()` + set local zone via `flutter_timezone`.
  - `requestPermission()` — Android 13+ POST_NOTIFICATIONS; return granted/denied.
  - `scheduleBookReminder(bookId, title, timeHHmm)` — daily `zonedSchedule` at the next local `HH:mm`, `matchDateTimeComponents: time`, stable notification id derived from bookId, payload = `/book/:id`. Prefer **inexact** scheduling (no exact-alarm permission needed).
  - `cancelBookReminder(bookId)`; `rescheduleAll(books)`.
- `main.dart` — after `configureDependencies()`, init the scheduler and `rescheduleAll` from the DB (covers app start); register the tap handler → `router.go('/book/:id')` from payload.
- Android: `AndroidManifest.xml` — `POST_NOTIFICATIONS`; the plugin's scheduled-notification + `BOOT_COMPLETED` receivers (reschedule after reboot); icon meta-data. (devops assists.)
- Books reminder UI — in `BookFormPage`/`BookDetailPage`: a "Daily reminder" switch + time picker (writes `reminderEnabled`/`reminderTime` via the book repo) and calls schedule/cancel. Requesting permission on first enable; if denied, show a hint + leave the toggle off (no crash).
- DI: register `ReminderScheduler` (singleton).

## Key notes
- Reminder time stored as `HH:mm` local TEXT (SP-H1). Reschedule on: enable/change, app start, boot.
- Permission denial / unsupported → feature degrades silently (toggle stays off, explanatory text). No exact-alarm dependency.
- Keep all plugin calls behind `ReminderScheduler` (one seam) so cubits/tests mock it.

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-1 | Enabling a book reminder schedules a daily notification at the chosen time (ACH-07) |
| AC-2 | Tapping the notification opens `/book/:id` (ACH-07) |
| AC-3 | Reminders reschedule on app start + after reboot (ACH-08) |
| AC-4 | Permission requested on first enable; denial degrades gracefully, no crash (ACH-09) |
| AC-5 | Disabling/deleting a book cancels its reminder |

## Tests
- Unit: `ReminderScheduler` against a **mocked** `FlutterLocalNotificationsPlugin` — schedule computes next `HH:mm`, stable id, payload; cancel; rescheduleAll. (No real notifications in tests.)
- `bloc_test`/widget: enabling the toggle calls schedule with the right args; denial path keeps it off.
- Manual QA checklist (device): notification fires, tap deep-links, survives reboot (SP-H6).

## Agent
`flutter-developer` + `devops` (AndroidManifest/receivers/permission).

---

## Review-Driven Updates (2026-06-04 — authoritative; overrides conflicts above)
- **Schedule mode (Eng A-5.1 / Dec 2):** pin `AndroidScheduleMode.inexactAllowWhileIdle` (no `SCHEDULE_EXACT_ALARM`/`USE_EXACT_ALARM` — avoids the scary 12+ permission). It's a *required* param in recent plugin versions. Reminder UI copy says **"around HH:mm"** (R-2) — inexact timing is intended; document in QA.
- **CRITICAL — cold-start deep link (Eng A-5.3 / R-1 / ACH-15):** the warm tap handler isn't enough. In `main.dart`, **after DI**, check `getNotificationAppLaunchDetails()` and set the initial route to `/book/:id` from the payload. Guard a **deleted book** → `NotFoundPage` (not a crash) (F-5).
- **CRITICAL — init isolation (Eng A-6 / ACH-16):** scheduler init (`tz` + `flutter_timezone` + plugin + `rescheduleAll`) runs in its **OWN try/catch**, **after `runApp`** (post-first-frame, fire-and-forget), and **never inside the `DatabaseOpenException` path** — a tz/plugin hiccup must NOT route the user to the "database may be corrupt" recovery screen. Failure degrades silently (feature off).
- **Source of truth = app-start `rescheduleAll`** (iterate only `reminderEnabled` books); the BOOT_COMPLETED receiver is best-effort (a reminder may not fire between reboot and first app-open).
- **Lifecycle (Eng A-7):** register `ReminderScheduler` with a `dispose` so the DB-recovery retry's `getIt.reset()` tears down its tap-callback (mirror `TodayTotalCubit`'s `dispose`).
- **Stable id + cancel-on-delete (R-4):** deterministic notification id from `bookId`; the **book-delete path must call `cancelBookReminder`** (deletion lives in the books feature — wire it there).
- **Denial (R-3):** permanent POST_NOTIFICATIONS denial → "enable in system settings / Open settings" hint; a later grant reschedules on next app start.
- **Shared `HH:mm` validator (Eng Q-3):** one validator in `core/utils`, reused by the reminder form **and** the backup reader.

---

## Implementation Result (2026-06-04 — `flutter-developer` + devops)

**Status: done.** Analyze 0 issues; `fvm flutter test` **494 passed** (443 baseline + 51 net new); `dart format` idempotent (0 changed).

### Resolved dependency versions (FVM Flutter 3.35.7 / Dart 3.9.2)
- `flutter_local_notifications: ^20.1.0` (resolved **20.1.0**; transitive `_platform_interface 10.0.0`, `_linux 7.0.0`, `_windows 2.0.1`)
- `timezone: ^0.10.1` (resolved **0.10.1**)
- `flutter_timezone: ^5.1.0` (resolved **5.1.0**)

`pubspec.yaml` + `pubspec.lock` committed. No exact-alarm packages added.

### Files created
- `lib/core/notifications/reminder_scheduler.dart` — `ReminderScheduler` **interface** + `LocalNotificationsReminderScheduler` (real, wraps the plugin + `tz`) + `NoopReminderScheduler` (tests/degrade). `init` (plugin + Android channel "Reading reminders" + `tz.initializeTimeZones()` + local zone via an injectable resolver defaulting to `flutter_timezone`), `requestPermission` (Android 13+ POST_NOTIFICATIONS, never throws), `scheduleBookReminder` (daily `zonedSchedule`, **`inexactAllowWhileIdle`**, `matchDateTimeComponents: time`, **stable id from bookId** via `idForBook`, payload `/book/:id`), `cancelBookReminder`, `rescheduleAll` (enabled-only), `dispose`. `computeNextFire` is a pure static (today-vs-tomorrow).
- `lib/core/notifications/reminder_book.dart` — minimal `ReminderBook` value type (keeps `core/notifications` independent of the books feature domain).
- `lib/core/utils/hhmm.dart` — shared canonical `HH:mm` validator (`isValidHhmm`) + strict `parseHhmm` (throws `FormatException`) + `HhmmTime`. Reused by the reminder UI **and** ready for the SP-H5 backup reader (Q-3).
- `lib/features/books/presentation/cubit/book_reminder_cubit.dart` + `…/book_reminder_state.dart` — orchestrates permission → persist → schedule/cancel; emits a `permissionDenied` hint state (toggle stays off).
- `lib/features/books/presentation/widgets/reminder_field.dart` — self-providing "Daily reminder" switch + time picker; copy reads **"Around HH:mm"** (inexact, R-2); denied → "enable in system settings" hint.
- Tests: `test/core/utils/hhmm_test.dart` (TC-REM-VAL-001..005), `test/core/notifications/reminder_scheduler_test.dart` (TC-REM-001..005, 010, 011, 020, 021, 030), `test/features/books/presentation/cubit/book_reminder_cubit_test.dart` (TC-HBLOC-REM-001..005), `test/features/books/data/book_repository_impl_reminder_test.dart` (setReminder + TC-REM-005b cancel-on-delete), `test/app/bootstrap_reminders_test.dart` (TC-REM-031 cold-start + TC-REM-040 init isolation), `test/features/books/presentation/widgets/reminder_field_test.dart` (TC-HWID-REM-001/002).

### Files changed
- `lib/main.dart` — cold-start `getNotificationAppLaunchDetails()` → `resolveInitialLocation` (public/testable; deleted book → `/not-found`, no crash); **init isolation** via public `armReminders` (own try/catch, post-`runApp`, swallows tz/plugin failure — never the DB-recovery path); warm tap handler wired to `router.go`.
- `lib/app/router.dart` — added `Routes.notFound` (`/not-found`) → `NotFoundPage`.
- `lib/core/di/locator.dart` — registers `ReminderScheduler` singleton **with `dispose`** (Eng A-7); `configureDependencies`/`registerDatabaseDependencies` take an **optional `reminderScheduler` defaulting to the real impl** (mirrors `todayTotalScheduler`; tests inject the noop so existing suites compile). Threaded into `BookRepositoryImpl`; registered `BookReminderCubit` factoryParam.
- `lib/features/books/domain/book.dart` — added `reminderEnabled`/`reminderTime` (+ `copyWith`/`props`).
- `lib/features/books/domain/book_repository.dart` + `…/data/book_repository_impl.dart` — `setReminder(bookId, {enabled, time})`, `getAllReminderBooks()`, reminder fields in the row→domain map, and **delete-path calls `cancelBookReminder`** (R-4).
- `lib/features/books/presentation/pages/book_detail_page.dart` — renders `ReminderField` under the progress editor.
- `android/app/src/main/AndroidManifest.xml` — `POST_NOTIFICATIONS` + `RECEIVE_BOOT_COMPLETED` (no exact-alarm perms); `ScheduledNotificationReceiver` + `ScheduledNotificationBootReceiver` (BOOT_COMPLETED/MY_PACKAGE_REPLACED/QUICKBOOT) for reboot reschedule; default-notification-icon meta-data.
- Test helpers / existing suites: `test/helpers/mocks.dart` (`MockReminderScheduler`), `test/helpers/mock_di.dart` (noop scheduler + `BookReminderCubit` + new repo stubs), and the four direct `BookRepositoryImpl(...)`/`registerDatabaseDependencies(...)` call-sites updated to pass the noop seam.

### Verification highlights
- **Inexact mode** asserted: `zonedSchedule` captured with `AndroidScheduleMode.inexactAllowWhileIdle` + `DateTimeComponents.time` (TC-REM-003).
- **Init isolation** asserted: a throwing `init` (and a throwing book-load) completes `armReminders` normally and never propagates — DB-recovery is reached only by `DatabaseOpenException` from DI (TC-REM-040).
- **Cancel-on-delete** asserted: `deleteBook` calls `scheduler.cancelBookReminder(id)`, idempotent even with no reminder (TC-REM-005b).
- **Scheduler is behind a seam with a noop for tests** — confirmed (interface + real + noop; DI optional-seam mirrors `todayTotalScheduler`; existing 443 tests still green via the noop).

### Device-manual items (NOT verified here — add to the SP-H6 device checklist)
- On-device notification actually **fires** at ~HH:mm (inexact). 
- **Cold-start deep link**: tapping the notification from a killed app opens `/book/:id` (and a deleted book lands on the not-found screen).
- **Survives reboot** via the BOOT_COMPLETED receiver (best-effort; app-start `rescheduleAll` is the source of truth).
- Android 13+ permission prompt UX on first enable; permanent-denial "Open settings" path.
- APK build was **not** run on this environment (network may stall the Android build); analyze + mocked tests are the gates met here.
