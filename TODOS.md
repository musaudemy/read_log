# ReadLog — TODOs / Deferred Work

Open and deliberately-deferred work. Each item says **why** it was deferred and
**what's already in place**, so a future session can pick it up without re-deriving
the context. Nothing here is a bug — the shipped product is green (**1037 tests**,
analyze 0; **schema v8 / backup v3** after the Reading Goals + Analytics refactor —
Habits was replaced by a single daily Goal).

**Format:** `[ ]` open · `[~]` partially in place (hook/interim landed) · `[x]` done.
Newest section first. See `CLAUDE.md` and `docs/architecture.md` for the surrounding
design; see the plans under `plans/` for full reviews.

---

## From Reader text-wrapping (hyphenation) + Compact line spacing (2026-06-15 — `plans/2026-06-15/reader-hyphenation-and-line-spacing.md`)

**Shipped:** the FB2 reader body now reads **ragged-right** (full-justify dropped — it opened
whitespace "rivers" on a narrow Cyrillic column) and a **plain** body paragraph breaks long
words with a **real hyphen** via the `ReadingHyphenator` seam (`core/text/reading_hyphenator.dart`,
backed by `hyphenatorx`; `ru`+`en_us`; per-paragraph script routing; render-only via a
width-aware `wrap()` in a `LayoutBuilder`; bounded LRU; loaded post-`runApp`, init-isolated).
A new **Compact** line-spacing step (1.05×, below Tight) was added via the `−/dots/+` stepper
(schema-free — `line_spacing` is a free-text column). An empirical probe confirmed Flutter
3.35.7 paints **no** glyph at a `U+00AD` soft break on Android (flutter/flutter#18443), hence
the real-hyphen width-wrap. Hyphenation runs ONLY on the **no-highlight + no-selection + plain**
path, so the char-offset model (highlights/selection/synthetic-pages) is byte-identical to
before. **No DB migration.**

### TODO-HY1 — User on/off toggle for hyphenation  `[ ]`
- **What:** a reader-settings switch to disable hyphenation (it is **always-on** today).
- **Why deferred:** a persisted toggle needs a new `ReaderSettings` column = a v8→v9 migration;
  always-on is the e-reader default and was the owner's pick.
- **Already in place:** the render path already short-circuits to identity when the hyphenator
  isn't ready, so wiring a toggle is just a persisted bool + extending the `_ParagraphView` gate
  with `&& settings.hyphenate` (and a codec token like the other settings).

### TODO-HY2 — Vendor only ru+en_us patterns (APK size)  `[ ]`
- **What:** `hyphenatorx` declares `assets/` wholesale, so **all 72** language JSONs bundle
  (~1.5 MB *compressed* in the APK) though only `ru`+`en_us` are loaded/parsed at runtime.
- **Why deferred:** 1.5 MB is acceptable for now. Vendoring the two patterns (~56 KB compressed)
  + the tiny pure engine (`calculationhelper`/`letterutil`/`pattern`, ~16 KB, BSD-3) into
  `core/hyphenation/` would drop the package dep and the bloat — construct
  `Hyphenator(LanguageConfig(loadedJson), ...)` from vendored assets.

### TODO-HY3 — Hyphenate styled / cite-epigraph paragraphs  `[ ]`
- **What:** today only **all-plain** body paragraphs hyphenate; a paragraph containing an
  emphasis/strong run, and cite/epigraph blocks, render ragged-right without word-breaking.
- **Why deferred:** the width-aware `wrap()` works on a plain string (it loses inline runs); a
  rich-run-aware version is a larger render-layout job (the CEO ruled out a bespoke
  justify/hyphenate engine). The `ReadingHyphenator` seam + the gate extend trivially when wanted.

---

## From Reading Goals + Analytics (2026-06-15 — `plans/2026-06-15/goals-and-analytics.md`)

**Shipped (schema v8):** the auto-derived **Habits** feature was **replaced by a single
daily reading Goal** (`Goals` table + `GoalEngine` + `GoalDao`); its daily achievement
paints tri-state ✓/neutral/✗ marks on the statistics **month calendar**. The Tracking
screen became Day = month-calendar / Week = 3-month-of-weeks / Month = 12-months (the
per-day **bar chart was removed**); the shell dropped to **2 tabs** (Books · Tracking).
`x` items below shipped; the rest are the deliberate forward seams + deferrals.

### TODO-G0 — Goals + analytics refactor  `[x]`
- **Done (2026-06-15):** AC-G1..G9 green. Habits feature + table fully removed (v7→v8
  DROP); `GoalEngine.isMet` is the single grep-gated "met" rule; the two-axis
  `StatisticsCubit` (period + navigable anchor) with `next` clamped at the present; the
  calendar/weekly/monthly views; the goal setup sheet; backup round-trips a `Goals` row
  and silently drops an old backup's `habits` rows. Proven end-to-end by
  `test/e2e/goals_flow_test.dart` (TC-G-E2E-001).

### TODO-G1 — Weekly / monthly goal LOGIC + UI  `[~]`
- **What:** goals that target a **week's** or a **month's** total (not just a daily
  pages target), with period-aware marks/nudge.
- **Why deferred (CEO S1 honest scope note):** only the *storage* is bought now — the
  `Goals` table is **keyed by `period`**, so `'weekly'`/`'monthly'` are future **rows**
  with **NO schema change**. The *logic* — a period-aware `isMet`, week/month-cell
  marking, a different "to-go" computation — is future work.
- **Already in place (do NOT remove):** the `period` TEXT-token column + the period-keyed
  `GoalDao` upsert/watch/delete; the week/month fold helpers (`weeksIn`/`monthsIn`) the
  views already use. **To finish:** add the `'weekly'`/`'monthly'` rows + a period-aware
  `GoalEngine` branch (keep the single `isMet` home) + the week/month mark UI.

### TODO-G2 — "X pages to go today" nudge  `[~]`
- **What:** a small nudge on the Tracking tab — "N pages to reach today's goal" — that
  routes to the **Books** tab (D-NUDGE).
- **Why deferred:** marked optional / cut-first in Stage 3 (non-AC-blocking).
- **Already in place (do NOT remove):** the lightweight **tab-switch callback seam** is
  retained in `home_shell.dart` for exactly this. **To finish:** compute
  `max(0, target − todayTotal)` (no new math — reuse the goal target + today total),
  render it, hide it once met, and wire the tap to the tab-switch callback → Books.

### TODO-G3 — Goal streak chip  `[ ]`
- **What:** a "🔥 N days" chip over the goal's **met-days** (not raw entry-days).
- **Why deferred:** optional / cut-first (Stage 3, non-blocking).
- **Seam:** reuse `ProgressEngine.currentStreak` over `grid.where((d) => d.met)` — **do
  not** add a new streak definition (the single-source rule still holds).

### TODO-G4 — Goal history / versioning  `[ ]`
- **What:** editing the target should **not** retroactively re-grade history; old days
  keep the target active then. (Inherited from the old habit count-target TODO — now
  about the single Goal.)
- **Why deferred:** versioning needs effective-dated targets. The interim is a full
  retroactive re-evaluation. **To finish:** store `(targetPages, effectiveFrom)` rows
  and have `GoalEngine.isMet`'s caller pick the target effective on day `D`.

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

> **Habits was replaced by the daily Goal (2026-06-15 — schema v8).** The habit-specific
> follow-ups from this epic's reviews are now **obsolete or migrated**: the old
> *category-scoped habits* hook lost its `Habits.categoryId` column with the table (the
> `Books.categoryId` hook survives — see TODO-CAT below); *manual habit-day override*
> (TODO-H2) is dropped (no grid to override); *habit grid polish* (TODO-H5) is
> **migrated** to the new Tracking calendar; and *count-target versioning* (TODO-H3)
> carried over to **TODO-G4** above. **Reminders are unaffected** and shipped — their
> follow-up (TODO-H4) stands.

### TODO-CAT — Category-scoped books/goals  `[~]`
- **What:** book **categories** + (later) a goal scoped to a category instead of only
  the global per-day total.
- **Why deferred:** CEO deferred the *feature*; the cheap forward hook shipped.
- **Already in place (do NOT remove):** the nullable `Books.categoryId` column + its
  nullable `categoryId` backup field (always `null`). (The old `Habits.categoryId` and
  the inert `HabitRepository` `categoryId` params went away with the Habits feature at v8.)
- **To finish:** add a `Categories` table (a future additive migration), a category
  picker on the book form, and make the read-path filter `ReadingEntries → Books.categoryId`
  when set. **No schema/backup version bump beyond the new table** — the point of the hook.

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

### TODO-H5 — Tracking-calendar polish / insights  `[ ]` *(migrated from the old habit grid)*
- **What:** richer history visuals on the new month calendar / week / month views — a
  **perfect-month accent**, a **range completion %** (e.g. "18/30 days met"), and
  possibly a deeper heatmap.
- **Why deferred:** the month-calendar tri-state marks + the week/month totals shipped;
  extra chrome was scoped out to keep the release clean.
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
- **Goal interaction:** because the daily Goal's calendar marks derive from
  `ReadingEntries`, a backdated write would (correctly) re-grade those days' ✓/✗ —
  desirable, but factor it into the recompute/test plan.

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
- **The daily Goal is fully derived.** No per-day check-in table; ✓/✗ comes from
  `GoalEngine.isMet` (`dayTotal >= target`) over the global per-day total. The calendar
  streak is fed **met-days**, never raw entry-dates. The today cell is **tri-state** and
  never renders ✗ before the day passes; no goal set ⇒ counts render with **no marks**.
- **Retroactive target change is intended** (until TODO-G4) — re-evaluates the whole
  history by design.
- **Home app bar stays minimal** — no goal-status indicator (explicit user choice);
  the headline is "pages today" only.
- **The `Books.categoryId` column is intentional dead weight** (see TODO-CAT) — keep it.
- **Single-definition seams** are grep-enforced: one `max(0,…)` clamp
  (`ProgressEngine`), one `recomputeBook` per-book walk (`ProgressEngine`, called by
  backup v3), one `isMet` (`GoalEngine`, `features/statistics/domain/`), one `HH:mm`
  validator (`core/utils/hhmm.dart`), one offset↔page mapping (`SyntheticPages`). The
  clamp + recompute guards are `test/core/progress/ac_nf5_grep_test.dart`
  (TC-R9-GREP-001/002); the `isMet` guard relocated to
  `test/features/statistics/domain/goal_engine_grep_test.dart` (TC-G-GREP-001). Don't
  add second copies.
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
- [ ] **visual** light + dark eyeball of the Tracking tab's month calendar (today cell
      reads *neutral*, no clipping at `textScaleFactor 2.0`); a future "pages to go"
      nudge (TODO-G2) would route to **Books**.
