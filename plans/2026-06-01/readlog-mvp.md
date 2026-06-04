---
name: readlog-mvp
status: done
created: 2026-06-01
parent: null
type: parent-plan
reviewed: 2026-06-01
---

# ReadLog — Book Reading Progress Tracker (MVP)

> A clean, minimalistic, **offline-only** Flutter app for tracking daily reading
> progress and statistics across multiple books. No backend, no auth. Personal use.
>
> **Status:** Reviewed (CEO + Eng) → decisions resolved → awaiting final user approval.

---

## Goal

Build a Flutter (Android-first) mobile app where the user:

1. Creates book entries (title, author, total pages, optional start page).
2. Reads multiple books at once and updates the **current page** as they read.
3. Sees **how many pages they read today** (the headline metric), prominently in the app bar.
4. Reviews **pages-read statistics per day / week / month** with charts + per-book breakdown.
5. Can **back up and restore** all data as a JSON file (no backend → manual safety net).

All data lives **locally on device** (Drift / SQLite). The app works fully offline.

---

## Q&A + Confirmed Decisions

### Phase-2 Q&A (2026-06-01)
| # | Question | Answer |
|---|----------|--------|
| 1 | Platform (Windows dev → iOS needs Mac) | **Android** primary; code kept portable |
| 2 | Log for today only or backdate? | **Today only** — stored as dated events (backdating = non-breaking future add) |
| 3 | Book started partway? | **Settable start page = baseline, NOT counted** |
| 4 | Statistics richness | **Charts + totals** (day/week/month) **+ per-book breakdown** |

### Post-review decisions (2026-06-01)
| # | Decision | Choice |
|---|----------|--------|
| 5 | Data backup scope | **Export + Import in MVP** (SP-10 promoted) — full backup/restore |
| 6 | Streak chip | **Included** — read-only "🔥 N days" on Stats (not a goal) |
| 7 | Page reaches total | **Auto-finish + "Undo" snackbar** (fast, reversible) |
| 8 | Day storage type | **ISO `yyyy-MM-dd` TEXT** (timezone/DST-proof) |
| 9 | App-bar today-total | **Non-interactive prominent label** + "pages today" subtitle |

### Defaulted technical decisions
| Area | Decision | Rationale |
|------|----------|-----------|
| App name | **ReadLog** | Matches folder; changeable |
| Local DB | **Drift (SQLite)** | Relational + native SQL aggregation; reactive streams |
| State | **flutter_bloc (Cubits)** | Per global Flutter skills; right weight |
| Navigation | **go_router** | Declarative; small route set |
| Charts | **fl_chart** | Standard bar charts; isolated behind a wrapper |
| DI | **get_it** | Service locator; `TodayTotalCubit` = lazy singleton |
| Models | **Equatable** value objects | No codegen needed (Drift/`build_runner` only) |
| Backup ser. | manual `toJson/fromJson` (or freezed if it stays clean) | Versioned envelope |
| Date utils | **intl** + civil-date helpers in `core/utils` | DST-safe |
| Lints | **flutter_lints** | Clean baseline |
| Theme | **Material 3**, system light+dark, one seed, generous spacing | "clean/minimal" |

---

## Core Algorithm — "Pages read on a day" (the heart of the app)

**Model:** each book has a baseline (`startPage`, default 0) and a per-day **reading entry**
recording the *end page* reached that day. Pages read are derived deltas, clamped ≥ 0.
The pure rule lives in **`lib/core/progress/progress_engine.dart`** (one definition only).

```
For book B, when the user sets current page = P on day D (today):
    baseline = endPage of B's most recent reading_entry with date < D
               (or B.startPage if B has no prior entry)

    IN ONE DB TRANSACTION (atomic — SP-03):
        upsert reading_entry(B, D):
            endPage   = P
            pagesRead = max(0, P − baseline)          // ProgressEngine.pagesReadForDay
        set B.currentPage = P
        set B.finishedAt  = (P >= B.totalPages) ? (B.finishedAt ?? now) : null   // SET *and* CLEAR

Pages read today (per book)   = today's entry.pagesRead
Today's TOTAL (headline)      = Σ pagesRead over all books where date = today
Pages read in [range]         = Σ pagesRead where date ∈ range
Per-day series (last 7 days)  = SUM(pagesRead) GROUP BY date   (zero-filled via daysIn)
Per-book breakdown in range   = SUM(pagesRead) GROUP BY bookId
Current streak                = # consecutive days up to today with ≥1 entry
```

**Why this is correct:**
- **Multiple edits same day:** upsert by `(bookId, date)`; `pagesRead` always recomputed from the
  *pre-today* baseline → only net daily progress counts.
- **Downward correction** (50→100 then fix to 90): `max(0, 90 − 50) = 40` ✓; and `finishedAt` is
  **cleared** if the corrected page drops below `totalPages` (fixes the "stuck finished" bug).
- **Start page baseline:** first entry `pagesRead = max(0, P − startPage)` → initial position never counted. ✓
- **Atomic:** entry + book row written in one transaction → no desync if the app is killed mid-write.
- **Today-only** ⇒ D is always the max date, so no later rows need recomputation. (Backdating later =
  recompute the next entry's delta; schema already supports it — see TODOS.)

This algorithm is built + unit-tested in **SP-04** (in `core/`) **before** the repository and UI.

---

## Target Architecture

**Feature-first + light clean-architecture layers**, BLoC/Cubit presentation, reactive Drift streams.
Shared, framework-free domain primitives live in `core/` (used by both features).

```
lib/
  main.dart                      # bootstrap: init DI → run App (guarded for DB-open failure)
  app/
    app.dart                     # MaterialApp.router + light/dark themes
    router.dart                  # go_router routes (incl. /settings)
    home_shell.dart              # Scaffold + AppBar(today-total label) + NavigationBar
  core/
    di/                          # get_it locator + registrations
    database/                    # Drift: AppDatabase, tables, DAOs, MigrationStrategy, DatabaseOpenException
    progress/                    # ProgressEngine (pure) + ReadingEntry + isValidPage     ← shared
    theme/                       # tokens, light/dark ThemeData, typography, spacing
    widgets/                     # StatTile, EmptyState, AppTextField, ProgressBar, StreakChip, confirmDestructive()
    utils/                       # DateRange/Period + civil-date (yyyy-MM-dd) helpers, Result, failures
  features/
    books/
      data/                      # BookRepositoryImpl (transactional write path; imports core ProgressEngine)
      domain/                    # Book entity, BookRepository (interface)
      presentation/{cubit,pages,widgets}
    statistics/
      data/                      # StatisticsRepositoryImpl (aggregation + streak queries)
      domain/                    # StatisticsRepository (interface)
      presentation/{cubit,pages,widgets}   # TodayTotalCubit (app-wide), StatisticsCubit, charts, breakdown
    backup/                      # SP-10: BackupService (export/import JSON), Settings UI
test/                            # mirrors lib (unit + bloc + widget)
integration_test/                # app_test.dart — core end-to-end flow (+ finish/undo, backup round-trip)
```

**Data model (Drift tables):**

```
Books
  id          INTEGER PK AUTOINCREMENT
  title       TEXT NOT NULL
  author      TEXT NOT NULL DEFAULT ''
  totalPages  INTEGER NOT NULL            -- > 0
  startPage   INTEGER NOT NULL DEFAULT 0  -- baseline, not counted
  currentPage INTEGER NOT NULL DEFAULT 0  -- INVARIANT: = max(startPage, latest entry endPage)
  createdAt   DATETIME NOT NULL
  finishedAt  DATETIME NULL               -- set when currentPage>=totalPages; CLEARED on correction below

ReadingEntries  (one row per book per day)
  id          INTEGER PK AUTOINCREMENT
  bookId      INTEGER NOT NULL  FK → Books.id (ON DELETE CASCADE)
  date        TEXT NOT NULL                 -- ISO 'yyyy-MM-dd' local civil date (DST-proof)
  endPage     INTEGER NOT NULL              -- current page as of that day's latest update
  pagesRead   INTEGER NOT NULL              -- max(0, endPage − baseline); stored for fast SUM
  updatedAt   DATETIME NOT NULL
  UNIQUE(bookId, date)
  INDEX(date)
```

---

## Acceptance Criteria (parent-level)

| ID | Criterion | Verified by |
|----|-----------|-------------|
| AC-01 | Add a book: title (required), author, total pages (>0), optional start page ∈ [0, totalPages] | SP-05 |
| AC-02 | Edit an existing book's details | SP-05 |
| AC-03 | Delete a book (confirm); entries cascade-delete | SP-05 |
| AC-04 | List active (unfinished) books with progress % and current/total pages | SP-05 |
| AC-05 | Update current page → pages-read-today via the core algorithm | SP-04/05 |
| AC-06 | Start page is a baseline and is **never** counted as read | SP-04 |
| AC-07 | Multiple books tracked independently & simultaneously | SP-05 |
| AC-08 | **Today's total pages read** shown prominently in the home app bar | SP-06/07 |
| AC-09 | Today's total + lists update **live** on any page update (reactive streams) | SP-03/06 |
| AC-10 | Statistics: pages-read per **day / week / month** as bar charts | SP-06 |
| AC-11 | Per-book breakdown for the selected period | SP-06 |
| AC-12 | Book reaching last page is **finished** (badge/section), still counted in history | SP-05/06 |
| AC-13 | Downward corrections never yield negative day totals; net same-day progress correct | SP-04 |
| AC-14 | Data persists across app restarts (local Drift DB) | SP-03/08 |
| AC-15 | Fully offline; no network, no auth | All |
| **AC-16** | **Day rollover correct even when the app stays foregrounded across midnight** | SP-06/08 |
| **AC-17** | **`currentPage` == max(startPage, latest endPage) & `finishedAt` set/cleared correctly after any update/correction (atomic, one txn)** | SP-03/08 |
| **AC-18** | **Corrupt/unopenable DB → recovery screen, no silent crash (`DatabaseOpenException`)** | SP-03/07/08 |
| **AC-19** | **Export + Import all data as JSON; round-trip lossless; import recomputes deltas** | SP-10/08 |
| **AC-20** | **Reading-streak chip shows consecutive logged days correctly** | SP-06/08 |
| AC-NF1 | Clean minimalistic Material 3 UI; system light & dark | SP-02 |
| AC-NF2 | Feature-first + clean arch; Cubit state; get_it DI; shared primitives in `core/` | SP-01/03/04 |
| AC-NF3 | Reactive Drift streams drive UI; cubit states `Equatable` | SP-03/06 |
| AC-NF4 | Coverage: ProgressEngine + date utils ≥ 90%; cubits via bloc_test; key widgets + integration flow | SP-08 |
| AC-NF5 | `flutter analyze` clean; formatted; **exactly one** definition of the clamp rule | SP-01/04/08 |
| AC-NF6 | `flutter build apk --debug` succeeds; runs on emulator/device | SP-01/08 |

---

## Sub-Plan Index & Dependency Order

| Sub-plan | Title | Owner agent | Depends on |
|----------|-------|-------------|------------|
| **SP-01** | Project Setup & Tooling | flutter-feature-builder / devops | — |
| **SP-02** | Design System & Theming | designer | SP-01 |
| **SP-03** | Data Layer (Drift, repos, DI) | flutter-developer | SP-01, **SP-04** |
| **SP-04** | Domain & Progress Engine (**in `core/`**) | flutter-developer + flutter-tester | SP-01 |
| **SP-05** | Books Feature (CRUD + update page) | flutter-feature-builder → flutter-developer | SP-02, SP-03, SP-04 |
| **SP-06** | Statistics Feature (charts + today total + streak) | flutter-feature-builder → flutter-developer | SP-02, SP-03, SP-04 |
| **SP-07** | App Shell, Navigation & Settings route | flutter-developer | SP-05, SP-06 |
| **SP-08** | Testing & QA | testing + flutter-tester | SP-01…SP-07, SP-10 |
| **SP-09** | Docs & Project Memory | context-collector / docs | SP-01…SP-08 |
| **SP-10** | JSON Export / Import backup (**MVP**) | flutter-developer | SP-03, SP-07 |

**Revised implementation waves (for `/implement`):**
```
Wave 1: SP-01
Wave 2: SP-02 ∥ SP-04 (pure engine + date utils in core/) ∥ SP-03a (Drift schema + DAOs)
Wave 3: SP-03b (repositories + transactional write path — imports the real engine, no stub)
Wave 4: SP-05 ∥ SP-06
Wave 5: SP-07 (shell + /settings) + SP-10 (export/import)
Wave 6: SP-08 (full test + QA pass, fix loop)
Wave 7: SP-09 (docs)
```

---

## Cross-Cutting Concerns

- **Reactivity:** read paths use Drift `.watch()` → Cubit → UI; one write refreshes today-total + lists + stats.
- **Day boundaries:** "today" = device local civil date. `TodayTotalCubit` re-derives on `resumed` **and** on a
  scheduled next-midnight `Timer` (cancel-before-resubscribe to avoid stacking).
- **One source of truth for math:** `max(0,…)` and `isValidPage` live only in `core/progress`.
- **Validation:** centralized in form/update cubits via the shared `isValidPage` predicate; inline errors, no silent clamp.
- **Errors have names:** `DatabaseOpenException`, `DatabaseFailure`, `ValidationFailure`; mapped to friendly messages.
- **Empty & first-run states:** every screen designed; today-total `0` shows "pages today" so it reads as intentional.
- **Accessibility:** semantic labels on today-total + chart (with textual breakdown fallback); 48dp targets; `textScaleFactor 2.0` safe.
- **No silent data loss:** delete confirms; **export/import** is the manual backup path (SP-10, in MVP).
- **Observability:** intentionally minimal — offline single-user app has no sink/operator; debug-only logging at the
  write path + DB-open. (Conscious deviation from the default engineering pref; both reviews agreed.)

## Risks & Mitigations

| Risk | Impact | Mitigation |
|------|--------|------------|
| Uninstall/device loss wipes data | High | **SP-10 export/import in MVP** (round-trip lossless) |
| Page-write desync / stuck-finished | High | Atomic transaction + set/clear `finishedAt` + regression tests (AC-17) |
| Day rollover wrong overnight | High (headline) | Midnight timer + resume re-derive (AC-16) |
| Corrupt DB on launch | Med | `DatabaseOpenException` → recovery screen (AC-18) |
| Duplicated clamp rule | Med | Engine in `core/`, built first, single-definition AC (AC-NF5) |
| Drift `build_runner` friction | Med | Pin versions; commit generated files; documented regen cmd |
| fl_chart API churn | Low | Pin; isolate behind `PeriodBarChart` |
| iOS later needs a Mac | Low | Platform-agnostic code |

## Out of Scope (MVP)

Backend/sync/auth · multi-device · reading goals/targets · reminders/notifications · ebook/PDF reading ·
tags/genres/shelves · social · **backdated logging UI** (schema-ready; needs forward-recompute — see TODOS).

## TODOS (filed for later)
- **TODO-1** Backdated-logging UI + cross-day `pagesRead` recompute hook (schema ready). *Depends: SP-03/04.*
- **TODO-2** "Pages left · ETA at current pace" on book detail. *Small.*
- **TODO-3** Personal-best day + long-press quick-add-pages sheet. *Small.*

---

## Review & Sign-off Tracking

- [x] CEO Review — see `## CEO Review`
- [x] Eng Review — see `## Eng Review`
- [x] Conflicts resolved by Architector (none hard; reviews complementary)
- [x] **User approval (STOP gate)** — approved 2026-06-01 (export+import & streak chip confirmed)
- [x] Test specs generated (Phase 4 — testing agent) — see `test-specs.md` (~190 TCs)
- [x] status → `ready`

## CEO Review
**Mode:** HOLD SCOPE (+ promote export to MVP). Verdict: strong, correctly-sized personal MVP; data model
(event-dated entries) and test-first ProgressEngine are exactly right. No "scrap it."
**Critical gaps (all folded in):** (A1) `currentPage`/`finishedAt` desync on correction → atomic txn + clear;
(B1) day rollover only on resume → midnight timer; (D1) no backup → **export+import in MVP** (user chose);
(D2) DB-open failure → recovery screen.
**Other findings folded in:** ISO civil-date storage; DST-week test; chart a11y + `textScaleFactor` test;
first-run empty states; non-interactive today-total label; migration skeleton (schemaVersion 1).
**Delights:** export (kept), **streak chip (kept, user chose)**, haptic "▲N today" toast (kept); ETA/personal-best/quick-add → TODOS.
*(Full report retained in session transcript.)*

## Eng Review
**Track:** BIG CHANGE — scope right, no reduction. Architecture sound; dependency direction correct.
**4 CRITICAL gaps (F1–F4, all folded in):** (F1) non-transactional two-table write → wrap in `db.transaction`;
(F2) `finishedAt` not cleared on downward correction → set *and* clear; (F3) foregrounded-midnight rollover → Timer;
(F4) DB-open failure → named exception + recovery state.
**Quality (folded in):** kill the duplicate `max(0,…)` rule by building the engine in `core/` first and importing it
(no stub) + single-definition AC; shared `isValidPage` predicate; named failures + non-optional `Result` on write/form;
trim `PrimaryButton`/`AppCard`/`ConfirmDialog` wrappers → M3 + `confirmDestructive()` helper; gallery/goldens optional;
`TodayTotalCubit` = get_it lazy singleton via top-level `BlocProvider.value`; cancel-before-resubscribe; ensure `Equatable` states.
**Test gaps added to SP-08:** atomic-write, finish→un-finish, foreground-midnight, DB-open, DST-week, multi-edit idempotency, backup round-trip, streak cases.
**Performance:** no issues at personal scale (pre-aggregated `pagesRead` + `INDEX(date)` sufficient). **Observability:** escape-hatch invoked.
*(Full report + test plan retained in session transcript.)*

## Test Specs
Full contracts in **`test-specs.md`** (~190 TCs, test-first; Given/When/Then + traceability matrix).
Every AC (AC-01..AC-20, AC-NF1..6) traced to TC IDs. The 4 critical gaps are pinned to must-be-green
tests — F1 atomic write (TC-REPO-040/041), F2 un-finish (TC-REPO-031), F3 foreground-midnight
(TC-BLOC-TODAY-004..006), F4 DB-open (TC-DAO-OPEN-001); plus DST weeks (TC-DATE-DST-001/002),
backup round-trip with delta recompute (TC-BAK-SVC-001/002), single-clamp grep (TC-NF-005), and the
integration golden flow (TC-INT-001). Conflict verdict: **CLEAR**.

### Resolved spec questions (Architector, 2026-06-01)
1. **Streak when today not yet logged:** counts the consecutive run ending **today if logged, else
   yesterday** — not logging *yet* today doesn't break it; it breaks only after a full day passes with no entry.
2. **Progress types:** `ProgressEngine.progressFraction → double 0.0–1.0` (for `ProgressBar`) and
   `progressPercent → int 0–100` (labels), both clamped; `totalPages<=0 → 0`.
3. **`isFinished(_, totalPages<=0) → false`** (validation already forbids totalPages ≤ 0).
4. **Day-view bucketing:** rolling **last 7 days**, today highlighted (per SP-06).
