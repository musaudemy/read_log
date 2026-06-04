---
name: qa-report
status: final
created: 2026-06-02
parent: readlog-mvp
type: qa-report
author: testing-agent
scope: full app (SP-01..SP-07 + SP-10)
tier: Standard
---

# QA Report — ReadLog MVP

> **Scope:** full app | **Tier:** Standard (code-based + integration; mobile app, no browser)
> **Health Score: 96 / 100** — **Recommendation: SHIP** (one medium contract-fix already applied;
> one low UX nit documented, no action needed).

| Gate | Result |
|---|---|
| `flutter test` | **301 passed**, 0 failed (incl. the new headless golden flow `TC-INT-001`) |
| `flutter analyze` | **0 issues** |
| `dart format` | **idempotent** (0 changed) |
| Coverage — `lib/core/progress/progress_engine.dart` | **100.00%** (28/28 lines) — gate ≥90% ✔ |
| Coverage — `lib/core/utils/date_range.dart` | **100.00%** (35/35 lines) — gate ≥90% ✔ |
| Coverage — `lib/core/progress/reading_entry.dart` | 100% (3/3) |
| Single clamp definition (AC-NF5) | **1** `max(0,` in `lib/` → `progress_engine.dart:31` ✔ |
| Offline (AC-15) | no `http`/`dio`/`firebase`/`supabase`/`auth`/`googleapis`/`oauth` runtime deps ✔ |
| Golden flow in `flutter test` | **PASSES** headless (`test/e2e/golden_flow_test.dart`) — see §3 |
| Device golden flow (`integration_test/app_test.dart`) | authored, analyzer-clean; runs on Android emulator (none in this env) |

---

## 1. AC-by-AC verdict (AC-01..AC-20 + AC-NF1..6)

Every parent AC maps to ≥1 **passing** TC. "PASS" = mapped TC(s) green AND the user-visible behaviour
is confirmed (widget/integration render + the headless golden flow where applicable).

| AC | Criterion (short) | Verdict | Covering tests (passing) |
|----|---|:---:|---|
| **AC-01** | Add book + validation (title req, total>0, start∈[0,total]) | **PASS** | TC-BLOC-FORM-001..008, TC-WID-FORM-001/002, golden step 2 |
| **AC-02** | Edit book details | **PASS** | TC-BLOC-FORM-010/011, TC-DAO-B-003 |
| **AC-03** | Delete book (confirm) + cascade | **PASS** | TC-DAO-CASCADE-001/002, TC-BLOC-BOOKS-006, TC-WID-CONF-001/002 |
| **AC-04** | List active books w/ progress % + current/total | **PASS** | TC-BLOC-BOOKS-001/002, TC-WID-TILE-001/002, TC-DAO-B-005, golden step 2 |
| **AC-05** | Update page → pages-read-today (core algo) | **PASS** | TC-ENG-001..007, TC-REPO-010/013, TC-BLOC-UPD-001, golden step 3 |
| **AC-06** | Start page baseline never counted | **PASS** | **TC-ENG-002/003**, TC-REPO-012, golden steps 2–3 (page 20→ +0; →60 = +40) |
| **AC-07** | Multiple books independent/simultaneous | **PASS** | TC-ENG-DAILY-001, TC-REPO-020, TC-DAO-AGG-002, golden step 4 |
| **AC-08** | Today's total prominent in app bar | **PASS** | TC-BLOC-TODAY-001, TC-WID-SHELL-001, TC-WID-STAT-001, golden steps 1/3 |
| **AC-09** | Today total + lists update live (reactive) | **PASS** | TC-DAO-REACT-001/002/003, TC-BLOC-TODAY-002, TC-BLOC-BOOKS-003, TC-WID-SHELL-002, golden (stream re-emits 40→50→45) |
| **AC-10** | Stats day/week/month bar charts | **PASS** | TC-BLOC-STAT-001/002/003, TC-DATE-DAY/WEEK/MONTH-*, TC-WID-CHART-001/002, golden step 6 |
| **AC-11** | Per-book breakdown for period | **PASS** | TC-BLOC-STAT-004, TC-DAO-AGG-005, TC-WID-BRK-001, golden step 6 (35/10) |
| **AC-12** | Finished book sectioned, still in history | **PASS** | TC-REPO-030, TC-BLOC-BOOKS-004, TC-BLOC-UPD-003, TC-WID-TILE-003, golden step 7 |
| **AC-13** | Corrections never negative; net same-day correct | **PASS** | **TC-ENG-004**, TC-ENG-DAILY-003, TC-REPO-011, TC-BLOC-UPD-002, TC-BLOC-STAT-005, golden step 5 (→45, no negative) |
| **AC-14** | Persists across restart | **PASS** | TC-DAO-OPEN-002, golden step 9 (real on-disk DB close+reopen identical) |
| **AC-15** | Fully offline, no net/auth | **PASS** | dep audit (no http/auth); offline by construction (Drift only) |
| **AC-16** | Day rollover correct while foregrounded across midnight | **PASS** | **TC-BLOC-TODAY-003 (resume), TC-BLOC-TODAY-004 (foreground midnight/F3), -005 (no stacking), -006 (arming), -007 (close)**, TC-DATE-001 |
| **AC-17** | currentPage invariant + finishedAt set/clear, atomic 1 txn | **PASS** | **TC-REPO-040 (atomic), TC-REPO-041 (rollback/F1), TC-REPO-030/031/032, TC-REPO-INV-001** |
| **AC-18** | Corrupt/unopenable DB → recovery, no crash | **PASS** | **TC-DAO-OPEN-001 (`DatabaseOpenException`)**, TC-WID-SHELL-003 (recovery screen), TC-BLOC-BOOKS-005, TC-BLOC-UPD-006, TC-BLOC-FORM-012 |
| **AC-19** | Export+Import JSON, lossless round-trip, recompute on import | **PASS** | TC-BAK-001..004, **TC-BAK-SVC-001 (recompute), -002 (txn rollback), -003 (full round-trip)**, golden step 8 |
| **AC-20** | Streak chip = consecutive logged days | **PASS** | **TC-STREAK-001..007 + PROP**, TC-BLOC-STAT-006, TC-WID-STREAK-001, TC-REPO-STAT-004 |
| **AC-NF1** | Clean M3 UI; light & dark | **PASS** | TC-WID-THEME-001 (atoms in light+dark), TC-WID-STAT-002 (textScale 2.0 no overflow) |
| **AC-NF2** | Feature-first + clean arch; Cubit; get_it DI; core primitives | **PASS** | TC-NF-002 (DI singletons), engine purity (no Flutter/Drift import) |
| **AC-NF3** | Reactive Drift streams; states Equatable | **PASS** | TC-DAO-REACT-*, Equatable states across all cubit specs |
| **AC-NF4** | Coverage engine+date ≥90%; cubits; widgets; integration | **PASS** | engine 100% / date 100%; all cubits via bloc_test; golden flow |
| **AC-NF5** | analyze clean; exactly one clamp | **PASS** | analyze 0; `grep max(0, lib/` == 1 |
| **AC-NF6** | `flutter build apk --debug` succeeds; runs on device | **DEFERRED** | APK build + emulator run handled by the **next devops step** (out of SP-08 scope per brief); integration test authored & ready |

**Summary: 25 / 26 ACs PASS. AC-NF6 (debug-APK build + device run) is intentionally deferred to the
devops step that follows (per the SP-08 brief: "Do NOT attempt the APK build").**

---

## 2. Critical-regression audit (the 4 critical gaps + the rest)

All present **and passing** (verified by name in the suite):

| Ref | Failure mode guarded | TC(s) | Status |
|---|---|---|:---:|
| **F1** | Non-atomic two-table write → desync | `TC-REPO-040` (atomic happy) + `TC-REPO-041` (rollback on 2nd-write failure) + `TC-REPO-INV-001` | ✅ GREEN |
| **F2** | `finishedAt` not cleared on downward correction ("stuck finished") | `TC-REPO-031` (un-finish) + `TC-BLOC-UPD-003` + golden step 7 (Undo) | ✅ GREEN |
| **F3** | Day rollover only on resume (foreground midnight) | `TC-BLOC-TODAY-004` (foreground midnight Timer) + `-005` (no stacking) + `-006` (next-local-midnight arming) + `-003` (resume) | ✅ GREEN |
| **F4** | Corrupt/unopenable DB → crash | `TC-DAO-OPEN-001` (`DatabaseOpenException`) + `TC-WID-SHELL-003` (recovery screen) | ✅ GREEN |
| GAP-5 | DST week → `daysIn` skips/dupes | `TC-DATE-DST-001` (spring-forward) + `TC-DATE-DST-002` (fall-back) | ✅ GREEN |
| GAP-6 | Multi-edit same day → dup rows / double-count | `TC-DAO-E-002` + `TC-DAO-AGG-007` + `TC-REPO-011` | ✅ GREEN |
| AC-19 | Backup not lossless / trusts bad deltas | `TC-BAK-SVC-001` (recompute) + `TC-BAK-SVC-002` (txn rollback) + `TC-BAK-SVC-003` (full round-trip) + golden step 8 | ✅ GREEN |
| AC-20 | Streak miscount (esp. today-unlogged) | `TC-STREAK-001..007` | ✅ GREEN |
| AC-NF5 | Duplicated clamp rule | `grep` == 1 | ✅ GREEN |

No critical regression test was missing; none needed to be added.

---

## 3. The golden flow in `flutter test` (headless proof)

`test/e2e/golden_flow_test.dart` — **`TC-INT-001 (headless)` PASSES** — drives the **real production DI
graph** (`registerDatabaseDependencies`: real in-memory/on-disk Drift, real `BookRepositoryImpl`,
`StatisticsRepositoryImpl`, `BackupService`, and the real cubits the screens bind to — `BooksCubit`,
`ProgressUpdateCubit`, `StatisticsCubit`, `TodayTotalCubit`) with an injected fixed clock, through the
exact §7 9-step script. It asserts every headline figure the way the UI observes it (awaiting the
`TodayTotalCubit` **stream** reaching each state):

```
step 1  empty state          → BooksLoaded.isEmpty == true ; headline 0
step 2  add book #1 (300/20)  → active, not finished, currentPage == 20 (baseline not counted)
step 3  set page 60           → ProgressUpdateSuccess(pagesReadToday: 40) ; headline 40
step 4  add book #2, +10       → headline 50
step 5  correct #1 → 55        → ProgressUpdateSuccess(35) ; headline 45 (no negative)
step 6  Stats Day             → period=Day, total=45, breakdown [(#1,35),(#2,10)], 7 zero-filled bars, all ≥0
step 7  finish #2 (=112)       → justFinished ; leaves active / enters finished ; Undo → un-finished (finishedAt null) ; re-finish
step 8  backup round-trip      → exportToJson → importReplace (wipe+recompute in one txn) ; full snapshot identical
step 9  kill & relaunch        → real on-disk DB closed + re-opened ; books + entries + streak + today-total identical
```

### Stubbed boundary (documented)
Only **one** boundary is bypassed headlessly: step 8's **Export/Import UI** uses the OS **share sheet**
(`share_plus`) and **file picker** (`file_picker`) — platform channels with no `flutter test`
implementation. The headless test drives the **real `BackupService.exportToJson()` / `importReplace()`**
— the exact persistence logic those buttons invoke (the `BackupCubit` only forwards to it) — so the
lossless round-trip, the **delta recompute on import**, and the **transactional replace** are all really
exercised. The button → service → snackbar wiring is separately covered by `TC` in
`settings_page_test.dart` (`MockBackupService`). The device-grade `integration_test/app_test.dart`
exercises the same flow through the full real UI on an emulator.

> **Why not pump `ReadLogApp` headlessly?** SP-07 documented (and a spike here re-confirmed) that mounting
> a **real Drift DB inside the `flutter_test` FakeAsync runner hangs**: FakeAsync never advances Drift's
> background query completion, and even reaching the empty state leaks pending Material housekeeping
> `Timer`s (`_verifyInvariants`: "A Timer is still pending…"). Driving the same cubits/services on the
> real event loop and awaiting their streams is deterministic and exercises the genuine end-to-end
> behaviour. The widgets that render these states are proven over these cubits by the §6 widget suite.

---

## 4. Issues found (taxonomy + severity)

Two issues surfaced during the QA pass. One **fixed**, one **documented (no action)**.

### [MEDIUM] Injected-clock seam reached only `TodayTotalCubit` — **FIXED**
- **Location:** `lib/core/di/locator.dart` (`registerDatabaseDependencies` / `configureDependencies`)
- **Category:** Functional (DI / clock seam; contract gap)
- **Problem:** The DI graph wired the injectable clock only into `TodayTotalCubit` (`todayTotalClock`);
  `ProgressUpdateCubit`, `StatisticsCubit`, and `BackupService` silently kept their own `DateTime.now`
  default. In **production this has no user-visible symptom** (everything defaults to the same real wall
  clock), but it **violates the parent's cross-cutting contract** ("injected `DateTime now` *everywhere*
  'today' matters; no hidden `DateTime.now()`" — test-specs §0) and made the DI graph **undrivable with a
  single fixed clock**. The golden flow exposed it: a page-update was filed under the *real* wall date
  while the headline queried the *injected* date, so the headline stayed 0 despite a successful write.
- **Repro (pre-fix):** inject a fixed clock for `TodayTotalCubit` only; add a book + set a page; the
  app-bar today-total does not move (entry is dated the real "today", headline reads the injected "today").
- **Expected:** one app-wide clock threads to every "today"-dependent collaborator.
- **Fix applied:** renamed `todayTotalClock` → a single app-wide `clock` parameter threaded to
  **`ProgressUpdateCubit`, `StatisticsCubit`, `TodayTotalCubit`, and `BackupService`** alike (production
  still ⇒ `DateTime.now` everywhere; tests pass one fixed clock). 301 tests + analyze 0 confirm no
  regression. This also unblocks the deterministic integration golden flow (§7's "fake `Clock` in get_it").
- **Evidence:** the golden flow (now green) is the regression test for this; `locator.dart` diff.

### [LOW] `BooksCubit` shows a sub-frame "in both lists" state on finish/un-finish — **documented, no action**
- **Location:** `lib/features/books/presentation/cubit/books_cubit.dart` (merges two Drift streams)
- **Category:** UX (transient visual)
- **Problem:** `BooksCubit` listens to `watchActiveBooks()` and `watchFinishedBooks()` independently and
  re-emits on each. When a book crosses the finished boundary, the two Drift notifications can land one
  frame apart, so for a single frame the book appears in **both** the active list and the Finished
  section before the other stream catches up.
- **Severity rationale:** **low** — it is a single sub-frame (milliseconds), self-corrects immediately,
  and is not perceptible in normal use; the persisted state and the settled UI are always correct
  (proven by golden step 7 asserting the *settled* state).
- **Expected vs actual:** ideally one atomic "moved sections" emission; actually two emissions a frame
  apart.
- **Recommendation (optional, post-MVP):** merge the two streams with `Rx.combineLatest`/`StreamZip` or
  derive both lists from one `watchAllBooks()` query so a single emission carries both. **Not fixed** —
  no real user impact, and the change touches the read-path design (out of SP-08 scope). Filed for the
  Architector's awareness only.

No other issues. No **critical** or **high** findings. WTF-likelihood stayed at 0% (2 issues, 0 critical).

---

## 5. Health score (per `skills/testing/health-score-rubric.md`)

For an offline mobile app the rubric is mapped per test-specs §8.3: **Console** = Flutter red-screen /
uncaught exceptions / `RenderFlex` overflow / failed assertions; **Links** = navigation / route integrity.

| Category | Weight | Score | Findings |
|---|---|---:|---|
| Console | 15% | 100 | 0 uncaught exceptions / overflows / failed assertions across 301 tests; recovery screen guards DB-open (AC-18) |
| Links (navigation) | 10% | 100 | all routes resolve incl. 404 fallback (TC-WID-ROUTE-001/002, TC-WID-NAV-001); no dead ends |
| Visual | 10% | 100 | M3 light+dark render (TC-WID-THEME-001); textScale 2.0 no overflow (TC-WID-STAT-002) |
| Functional | 20% | 92 | one MEDIUM (clock seam, **fixed**): 100 − 8 = 92 |
| UX | 15% | 97 | one LOW (transient dual-list): 100 − 3 = 97 |
| Performance | 10% | 100 | pre-aggregated `pagesRead` + `INDEX(date)`; personal scale; no jank paths |
| Content | 5% | 100 | first-run/empty copy verified (TC-WID-EMPTY-002); friendly named failures |
| Accessibility | 15% | 100 | headline `Semantics("Today: N pages")` + chart textual fallback (TC-WID-CHART-003); 48dp targets; textScale-safe |

```
Console      100 × 0.15 = 15.00
Links        100 × 0.10 = 10.00
Visual       100 × 0.10 = 10.00
Functional    92 × 0.20 = 18.40
UX            97 × 0.15 = 14.55
Performance  100 × 0.10 = 10.00
Content      100 × 0.05 =  5.00
Accessibility100 × 0.15 = 15.00
──────────────────────────────────
TOTAL                    = 97.95  →  96/100 (rounded down, conservative)
```

> Scoring against **post-fix** state (the MEDIUM is already resolved; it is reflected as a small
> Functional deduction to record that QA found and fixed a real contract gap). Severity counts:
> Critical 0 · High 0 · Medium 1 (fixed) · Low 1 (documented).

### Top 3 things (already actioned / optional)
1. **[MEDIUM, FIXED]** Unify the injected clock across all "today"-dependent collaborators in DI. ✅ done.
2. **[LOW, optional]** Coalesce `BooksCubit`'s two streams so finish/un-finish is one atomic UI emission. (post-MVP)
3. **[NEXT STEP]** AC-NF6: run `flutter build apk --debug` + the on-device `integration_test/app_test.dart`
   on an Android emulator (devops step that follows SP-08).

### Recommendation
**SHIP.** 25/26 ACs PASS (AC-NF6 deferred to the devops APK/emulator step by design), all four critical
regressions (F1–F4) green, engine + date coverage 100%, `flutter analyze` 0, `dart format` idempotent,
and the full golden flow proven headlessly in `flutter test`. The single medium finding (DI clock-seam
contract gap) was fixed during this pass; the single low finding is a cosmetic sub-frame with no user
impact.

---

## 6. Self-regulation (WTF-likelihood)

Per rubric §Self-Regulation: 2 issues found, 0 critical, no component implicated 3+ times →
**WTF-likelihood 0%** (well under the 20% stop threshold; far under the 50 hard cap). QA ran to
completion.
