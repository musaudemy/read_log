# ReadLog — TODOs / Deferred Work

Open and deliberately-deferred work. Each item says **why** it was deferred and
**what's already in place**, so a future session can pick it up without re-deriving
the context. Nothing here is a bug — the shipped product is green (709 tests,
analyze 0, QA 97/100 for the FB2 reader epic; schema v3 / backup v3).

**Format:** `[ ]` open · `[~]` partially in place (hook/interim landed) · `[x]` done.
Newest section first. See `CLAUDE.md` and `docs/architecture.md` for the surrounding
design; see the plans under `plans/` for full reviews.

---

## From the FB2 Reader + Library epic (2026-06-05 — `plans/2026-06-05/fb2-reader-feature.md`)

The reader shipped **FB2-only**, **schema v3 / backup v3**, with monotonic confirmed
progress (dwell-floor + bookmark) committed on exit through the **unchanged**
`updateCurrentPage` engine. These are the deliberate deferrals + forward seams.

### TODO-F1 — Footnote / table / verse **popups & rich layout**  `[ ]`
- **What:** tappable footnote popups, real table grids, and proper verse/poem
  formatting (indent/stanza spacing) — beyond the current *legible degradation*.
- **Why deferred:** CEO ruling 4 — for the MVP these constructs must **degrade
  legibly, never drop content or leak raw XML**, but the interactive popup / grid
  chrome is Phase-2.
- **Already in place (do NOT remove):** the parser **retains** footnote markers +
  the `<body name="notes">` note text (reachable), linearises `<table>` rows/cells,
  and keeps `<poem>`/`<stanza>`/`<v>` line breaks — covered by TC-R2-PARSE-013/014
  and the node widgets (TC-R6-NODE-006). The upgrade is presentation-only (a popup
  route + a table widget); the parsed model already carries the data.

### TODO-F2 — EPUB / PDF formats  `[ ]`
- **What:** import + read EPUB (reflowable, like FB2) and PDF (fixed-layout).
- **Why deferred:** out of scope this epic. EPUB is a near-clone of the FB2 pure-Dart
  path (zip-of-XHTML → the same `Fb2Document`-shaped node/TOC/synthetic-page model);
  **only PDF would justify a native/FFI raster path** (no reflow/theming/selectable
  text) — weigh that separately.
- **Seam:** `Books.format` already exists (`'fb2'` today). A new parser that targets
  the existing `Fb2Document` node model + the unchanged `SyntheticPages`/`ReadingTracker`
  /`updateCurrentPage` pipeline drops in as a new importer + a `format`-dispatched
  parse runner — no engine/stats change.

### TODO-F3 — On-device AC-PERF gate (the deferred ship-gate half)  `[~]`
- **What:** run the device frame-budget gate — p95 build+raster frame **< 16 ms** on a
  ≥2 MB / ≥10-image fixture, bounded memory — before a store release.
- **Why interim:** the headless suite proves AC-PERF's **correctness + bounded-decode**
  half (lazy `Image.memory` + `cacheWidth`, isolate parse); the **frame-timeline** half
  needs a real engine + isolate (no emulator in CI).
- **Already in place:** `integration_test/reader_test.dart` (TC-R9-INT-001) is authored
  and analyzer-clean — it imports `fb2Large(6 MB)`, fling-scrolls, samples real
  `FrameTiming`s, asserts p95 < 16 ms; TC-R9-INT-002 covers the `.fb2` intent import.
- **To finish:** `fvm flutter test integration_test` on an Android emulator/device.

### TODO-F4 — Reminder rethink now that progress is **auto**  `[ ]`
- **What:** reconsider local reminders — the original "nudge me to log" need is weaker
  now that reading **in the app auto-produces** the daily count (no manual logging to
  forget). Maybe "nudge me to *read* N pages," or drop reminders entirely.
- **Why deferred:** a product decision, not a code task; the reminder feature still
  works unchanged. **Reminders are excluded from backup v3** (device-local — the
  snapshot denylist drops `books.reminder_enabled`/`reminder_time`), so a restore on a
  new device starts with reminders off (the user re-arms) — already the intended behaviour.
- **Where:** `plans/` (a fresh product plan) + the existing `ReminderScheduler` seam.

### TODO-F5 — Backend / sync via the **UUID + repository-decorator seam**  `[~]`
- **What:** optional cloud backup / multi-device sync.
- **Why deferred:** YAGNI for an offline-first single-user app (ADR-7) — **no sync infra
  is built**, deliberately.
- **Already in place (the cheap-now seams, do NOT remove):** **client-generated UUID**
  identity on every row (backfilled on the v2→v3 migration via the id-generator seam
  wired into `AppDatabase`'s constructor), and cubits depending only on **repository
  interfaces** (grep-enforced, TC-R9-GREP-004). A backend lands as a **swappable
  repository decorator** at DI — no presentation/engine change.

### TODO-F6 — Startup orphan-sweep of `books/`  `[ ]`
- **What:** on launch, delete any `<appDocs>/books/*.fb2` file with no surviving book
  row (e.g. a crash between a row delete and a file delete, or a manual file drop).
- **Why deferred:** no current leak path — import rolls back its copy on insert
  failure (TC-R3-IMPORT-005), delete removes the file after the row (TC-R3-IMPORT-006),
  and backup v3 swaps the whole `books/` dir atomically. This is **defence in depth**.
- **Where:** a small reconcile in the bootstrap next to `BackupService.reconcile()`
  (which already cleans the swap temp dirs) — diff the on-disk `filePath`s against the
  `Books.file_path` set and unlink the orphans.

---

## Pre-landing review polish (2026-06-04 — habits SHIP, 0 Critical/High)

Non-blocking code-polish from the pre-landing review. Pick up any time.

### TODO-R1 — `deleteBook` shouldn't fail on a reminder-cancel throw  `[ ]`
- `book_repository_impl.dart`: the row delete + `cancelBookReminder` share one try/catch, so a (rare) cancel throw returns `Result.failure` for a delete that already happened. Swallow the cancel in its own try/catch after the delete (mirror `BackupService`'s post-commit reschedule).

### TODO-R2 — `bestStreak` recompute from the in-hand grid  `[ ]`
- `habit_detail_cubit.dart`: best-streak re-queries the DAO each history tick; recompute from the already-emitted grid's met-days via `HabitEngine.bestStreak` (no second round-trip).

### TODO-R3 — one home for `currentPage = max(start, latest)`  `[ ]`
- `backup_service.dart` reimplements the rule inline vs `book_repository_impl.dart`; extract `ProgressEngine.currentPageFrom(startPage, latestEndPage)` (also helps when backdated logging / TODO-1 lands).

### TODO-R4 (nit) — clear `BookReminderState.errorMessage` on success  `[ ]`
- Harmless lingering field (never re-displayed); add a `clearError` flag for an honest state.

---

## From Habits + Reminders (2026-06-04 — `plans/2026-06-04/habits-feature.md`)

These came out of the CEO/Eng reviews of the habits feature. The first is a
forward-compatible **hook that already shipped**; the rest are clean follow-ups.

### TODO-H1 — Category-scoped habits  `[~]`
- **What:** book **categories** + habits scoped to a category (e.g. "read ≥20 pages
  of *Fiction* daily") instead of only the global per-day total.
- **Why deferred:** CEO deferred the *feature* to keep the first habits release
  focused; the user (CEO call over Eng) chose to **pre-add the cheap forward hook**
  so it lands later as a pure additive change.
- **Already in place (do NOT remove):**
  - nullable `Books.categoryId` + `Habits.categoryId` columns (schema v2),
  - nullable `categoryId` in the backup envelope (`BackupBook`/`BackupHabit`, always
    `null`),
  - an inert `int? categoryId` param on `HabitRepository.watchHistory` /
    `watchCurrentStreak` / `bestStreak` (null ⇒ global `SUM`, `HabitEngine.isMet`
    untouched).
- **To finish:** add a `Categories` table (migration `v2→v3`), a category picker on
  the book + habit forms, and make the habit read-path filter `ReadingEntries →
  Books.categoryId` when `categoryId != null`. **No schema/backup version bump beyond
  the new table** — that's the whole point of the hook.

### TODO-H2 — Manual habit-day override  `[ ]`
- **What:** let the user mark a habit met/unmet for a day **independent of logged
  reading** (e.g. they read an untracked paper book).
- **Why deferred:** the derived model's honest blind spot — a book you read but
  don't log won't satisfy a habit. CEO chose to **defer the override but soften the
  copy** (it never says "you failed"; the today cell is neutral, not ✗). Only build
  this if untracked-book reading proves common in practice.
- **Design impact:** would introduce the first *stored* per-day habit state, breaking
  the "fully derived, nothing to store" invariant — needs a `habit_day_overrides`
  table and a merge rule layered over `HabitEngine.isMet`. Weigh carefully against
  the simplicity that makes habits un-cheatable + instantly retroactive today.

### TODO-H3 — Count-target versioning  `[~]`
- **What:** editing a `count` habit's daily target should **not** retroactively
  re-grade history; old days should keep the target that was active then.
- **Why deferred:** versioning needs an effective-dated target history. Both CEO and
  Eng accepted the **interim**: a retroactive re-evaluation guarded by a
  `confirmDestructive(...)` dialog ("this re-evaluates your whole history") + the
  note "history reflects your current goal."
- **Already in place:** the confirm dialog + copy; the retroactive recompute (the
  grid derives from current target).
- **To finish:** store `(target, effectiveFrom)` rows and have `isMet` pick the
  target effective on day `D`. Touches `Habits` schema, `HabitEngine.isMet`'s
  signature, and the backup DTO.

### TODO-H4 — Reminder flexibility  `[ ]`
- **What:** per-weekday schedules and/or **multiple** reminders per book (uHabits
  style), instead of the single daily `HH:mm`.
- **Why deferred:** the single daily time covers the core "nudge me to read" need;
  multiplicity adds scheduling + UI complexity.
- **Already in place:** the whole notification seam (`ReminderScheduler`) is
  per-book/single-time but built around a **stable id derived from `bookId`** — going
  multi-reminder means deriving ids from `(bookId, slot)` and storing a small
  schedule list instead of one `reminderTime`. Keep it **inexact** (no exact-alarm
  permission) — see the design note below.

### TODO-H5 — Habit grid polish / insights  `[ ]`
- **What:** richer history visuals — a **perfect-week accent**, a **range completion
  %** (e.g. "18/21 days"), and possibly a deeper heatmap.
- **Why deferred:** the read-only weekday-aligned ✓/✗ grid (3/6/12 weeks) + current
  & best streak shipped; extra chrome was scoped out to keep the first release clean.
- **Guardrail (CEO):** **resist heatmap clutter** — ReadLog's identity is minimal.
  Add only what earns its pixels; reuse `StatTile`/`StreakChip` rather than new
  bespoke widgets.

---

## Carried over from the MVP (2026-06-01 — `plans/2026-06-01/readlog-mvp.md`)

Migrated here from the old inline `CLAUDE.md` "Filed TODOs" list (TODO-1/2/3) and the
out-of-scope notes. Still open.

### TODO-1 — Backdated logging UI  `[ ]`
- **What:** log/edit reading for a **past** date, not just today.
- **Why deferred:** today-only logging guarantees "today" is always the max date, so
  a write never invalidates a later entry's `pagesRead`. A backdated write **would** —
  it needs a **forward recompute** of the *next* entry's delta (its baseline changes).
- **Already in place:** storage (`UNIQUE(bookId, date)`, `INDEX(date)`), all
  aggregation, and the import recompute. The unbuilt piece is the cross-day forward
  recompute hook in `BookRepositoryImpl`.
- **Habit interaction:** because habits derive from `ReadingEntries`, a backdated
  write would (correctly) re-grade those days' habit ✓/✗ — desirable, but factor it
  into the recompute/test plan.

### TODO-2 — "Pages left · ETA at current pace"  `[ ]`
- **What:** on a book, show pages remaining and an estimated finish date from the
  recent reading pace.
- **Why deferred:** a pure presentation/derivation add; not needed for MVP.
- **Where:** a derived getter (likely `ProgressEngine` + a pace helper) surfaced on
  the book detail; no schema change.

### TODO-3 — Personal-best day + long-press quick-add  `[ ]`
- **What:** a "personal best" day stat, and a long-press quick-add sheet for fast
  page logging.
- **Why deferred:** nice-to-have UX polish beyond the MVP headline flow.
- **Where:** a statistics derivation (best single-day `pagesRead`) + a books
  presentation affordance.

### "Merge" import  `[ ]`
- Only **"replace"** import ships. A non-destructive **merge** (reconcile imported
  vs existing rows) is unbuilt. The strict reader + transactional replace are the
  foundation to build on (`backup_service.dart`).

---

## Design notes — intentional decisions (do **not** "fix" these)

These look like omissions but are deliberate; documented so a future maintainer
doesn't "correct" them. Full rationale in `CLAUDE.md` + `docs/architecture.md`.

- **Inexact reminders.** `AndroidScheduleMode.inexactAllowWhileIdle` is intentional —
  it avoids the scary Android 12+ `SCHEDULE_EXACT_ALARM`/`USE_EXACT_ALARM`
  permission. The UI says **"around HH:mm."** Do not switch to exact alarms.
- **Habits are fully derived.** No per-day check-in table; ✓/✗ comes from
  `HabitEngine.isMet` over the global per-day total. Streaks are fed **met-days**
  (`grid.where((d)=>d.met)`), never raw entry-dates. The today cell is **tri-state**
  and never renders ✗ before the day passes.
- **Retroactive count-target change is intended** (until TODO-H3) — guarded by a
  confirm dialog.
- **Home app bar stays minimal** — no habit-status indicator (explicit user choice);
  the headline is "pages today" only.
- **The `categoryId` columns are intentional dead weight** (see TODO-H1) — keep them.
- **Single-definition seams** are grep-enforced: one `max(0,…)` clamp
  (`ProgressEngine`), one `recomputeBook` per-book walk (`ProgressEngine`, called by
  backup v3 + the legacy service), one `isMet` (`HabitEngine`), one `HH:mm` validator
  (`core/utils/hhmm.dart`), one `HabitType` mapping, one offset↔page mapping
  (`SyntheticPages`). The clamp + recompute guards are `test/core/progress/ac_nf5_grep_test.dart`
  (TC-R9-GREP-001/002). Don't add second copies.
- **Reader progress is monotonic + auto, committed on exit.** Confirmed progress only
  advances on a **contiguous scroll dwelled ≥ `kReadingDwellFloor` (~1.5 s)** — a
  jump/peek moves the **bookmark** only, never confirmed (AC-R11/R12/R13). "Finished"
  = furthest **confirmed char offset reaches `totalChars`** (the C3 tail rule — do NOT
  infer it from floor/ceil coinciding). The reader is a **new caller** of the unchanged
  `updateCurrentPage` engine, not new math.
- **The parser + synthetic-page + reading-tracker cores are pure** (no Flutter/Drift) —
  grep-enforced (TC-R9-GREP-005). FB2 parses **in an isolate** with a timeout → typed
  error state; **images decode lazily** (`Image.memory` + `cacheWidth` cap) — never an
  eager full-book decode (the real OOM risk).
- **Backup v3 = a generic schema-driven snapshot + the `.fb2` files in a zip.** New
  columns/tables flow through with no backup-code change; reminders are **denylisted**
  (device-local); derived progress is **recomputed on import** (the file's derived
  values are never trusted); a **newer** `schemaVersion` is rejected before any mutation;
  the `books/` dir swap is the **atomic last step** with a startup reconcile. Don't
  "curate" the snapshot or trust stored deltas.

---

## Verification before shipping reminders (device-only — not code)

CI mocks `ReminderScheduler`, so these are **manual** on an Android 13+ device
(full checklist + headless backstops in `plans/2026-06-04/qa-report.md`):

- [ ] reminder **fires** around `HH:mm` (inexact expected);
- [ ] **warm** tap opens `/book/:id`;
- [ ] **cold** tap (app killed) opens `/book/:id`; a deleted book → not-found, no crash;
- [ ] survives **reboot** (BOOT_COMPLETED + next app-open `rescheduleAll`);
- [ ] **permission denial** degrades (toggle stays off + "open settings"), no crash;
- [ ] **init isolation** — a simulated tz/plugin init failure still opens the normal
      shell, NOT the DB-recovery screen;
- [ ] **visual** light + dark eyeball of the Habits tab (today cell reads *neutral*,
      no clipping at `textScaleFactor 2.0`); "pages to go" nudge routes to **Books**.
