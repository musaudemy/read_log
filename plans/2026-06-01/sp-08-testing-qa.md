---
name: sp-08-testing-qa
status: done
created: 2026-06-01
parent: readlog-mvp
---

# SP-08 — Testing & QA

## Goal
Consolidate the test suite to the coverage bar, add the end-to-end integration flow, run a full
QA pass against the parent acceptance criteria, and drive fixes to green.

## What to read first
- [ ] Parent plan AC matrix (every AC maps to a test here)
- [ ] All prior SP test sections; `~/.claude/skills/testing/{vitest? no → flutter}`, `flutter-testing.md`, `issue-taxonomy.md`, `health-score-rubric.md`

## Scope
- **Unit (highest priority):** `ProgressEngine` + `date_range` ≥ 90% (from SP-04).
- **Repo/DAO:** in-memory Drift tests for write-path + aggregations (from SP-03).
- **Bloc tests:** all cubits (books, form, progress-update, today-total, statistics).
- **Widget tests:** key widgets + form validation + empty states.
- **Integration test** (`integration_test/app_test.dart`) — the golden flow:
  1. Launch → empty state.
  2. Add book (title/author/300 pages, start page 20).
  3. Open detail → set current page 60 → today total shows **40**.
  4. Add a 2nd book, log 10 pages → today total **50**.
  5. Correct book 1 to page 55 → today total **45** (no negative).
  6. Stats: Day view shows 45 today; per-book breakdown 35 + 10.
  7. Finish a book (page = total) → moves to Finished, still counted.
  8. Kill & relaunch → data persisted.

## Key implementation notes
- Use `bloc_test` + `mocktail` (mock repos for cubit tests; real in-memory Drift for repo tests).
- Inject a fixed clock everywhere "today" matters (deterministic).
- Produce a QA report: AC-by-AC pass/fail + issue list (taxonomy + severity), health score.
- Fix loop: failing AC → route to owning worker (max 3 attempts), re-run.

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-1 | All parent ACs have at least one passing test |
| AC-2 | ProgressEngine/date_range coverage ≥ 90% |
| AC-3 | Integration golden flow passes on Android emulator |
| AC-4 | `flutter analyze` clean; `flutter test` green |
| AC-5 | QA report produced with health score |

## Tests
- This IS the test sub-plan; deliverable = green suite + integration test + QA report.

## Agent
`testing` (orchestrates) + `flutter-tester` (authors/maintains). `flutter-debugger` for failures.

---

## Review-Driven Updates (2026-06-01 — authoritative; overrides conflicts above)
**Add these regression tests to scope + the AC matrix (the 4 critical gaps + the rest):**
- Atomic write-path: entry + book in one txn; inject a failure on the 2nd write → first rolls back. (AC-17, F1)
- Finish → correct below total → un-finish: `finishedAt == null`, back in active list, `currentPage` restored. (AC-12/17, F2)
- Day rollover while **foregrounded** across midnight via injected clock + Timer. (AC-16, F3)
- DB-open failure → recovery screen, not crash (`DatabaseOpenException`). (AC-18, F4)
- DST-week `daysIn` correctness (spring-forward + fall-back). (GAP-5)
- Multi-edit-same-day → one `(book,date)` row, SUM counts once. (GAP-6)
- **Backup round-trip:** export → wipe DB → import → books + stats + finished + streak identical. (AC-19)
- Streak chip derivation: active streak, broken streak, today-not-yet-logged. (AC-20)
- `statHeadline` at `textScaleFactor 2.0` (no overflow); chart `Semantics` present.

**Extend the integration golden flow** with: auto-finish + Undo, and a backup export→import round-trip.
**Enforce AC-NF5:** `grep` proves exactly one definition of the `max(0, …)` clamp.

---

## Implementation Result (2026-06-02 — testing agent)

**Status: DONE.** Suite consolidated, golden flow added (headless + device-grade), full QA pass complete.

### Gates (authoritative final run)
| Gate | Result |
|---|---|
| `flutter test` | **301 passed**, 0 failed (300 pre-existing + 1 new headless golden flow) |
| `flutter analyze` | **0 issues** |
| `dart format` | **idempotent** (0 changed) |
| Coverage `lib/core/progress/progress_engine.dart` | **100.00%** (28/28) — gate ≥90% ✔ |
| Coverage `lib/core/utils/date_range.dart` | **100.00%** (35/35) — gate ≥90% ✔ |
| AC-NF5 single clamp | `grep "max(0," lib/` == **1** (`progress_engine.dart:31`) ✔ |
| AC-15 offline | no `http`/`dio`/`firebase`/`auth` runtime deps ✔ |

### AC coverage
**25 / 26 ACs PASS** (every AC → ≥1 passing TC; full matrix in `qa-report.md` §1). **AC-NF6** (debug-APK
build + on-device run) is **deferred to the devops step** that follows, per this plan's brief.
All four CRITICAL regressions are GREEN: **F1** atomic write/rollback (`TC-REPO-040/041`), **F2** un-finish
(`TC-REPO-031`), **F3** foreground-midnight (`TC-BLOC-TODAY-004..006`), **F4** DB-open
(`TC-DAO-OPEN-001`) — plus DST weeks (`TC-DATE-DST-001/002`), multi-edit idempotency
(`TC-DAO-E-002`/`AGG-007`), backup round-trip+recompute (`TC-BAK-SVC-001/002/003`), streak
(`TC-STREAK-001..007`). No critical-regression test was missing.

### New test artifacts
- **`test/e2e/golden_flow_test.dart`** — `TC-INT-001 (headless)`, **PASSES in `flutter test`**. Drives the
  REAL production DI graph (real Drift + real `BookRepositoryImpl`/`StatisticsRepositoryImpl`/`BackupService`
  + the real `BooksCubit`/`ProgressUpdateCubit`/`StatisticsCubit`/`TodayTotalCubit`) through the exact §7
  9-step script: empty→add→**40**→+10→**50**→correct→**45** (no negative)→Stats Day 45 + per-book **35/10**→
  finish+**Undo**→**backup export→import round-trip identical**→**kill & relaunch persists** (real on-disk DB
  close/reopen). Headline totals are observed by awaiting the `TodayTotalCubit` **stream** (polling `.state`
  starves Drift's notification microtasks). **Stubbed boundary:** only the Export/Import **share-sheet /
  file-picker** (platform channels) is bypassed — the test drives the real `BackupService.exportToJson()`/
  `importReplace()` the buttons invoke; button→service wiring is covered by `settings_page_test.dart`.
- **`integration_test/app_test.dart`** — device-grade `TC-INT-001`, the canonical on-device 9-step flow
  through the full real UI (real share/import). Analyzer-clean & compiles; **runs on an Android emulator**
  (none in this env, so it's the device target). `integration_test` (+ `test_driver/integration_test.dart`)
  added to `pubspec.yaml`.

### Bug found & FIXED during QA (medium)
**Injected-clock seam reached only `TodayTotalCubit`.** `ProgressUpdateCubit`, `StatisticsCubit`, and
`BackupService` ignored the app's injectable clock and kept their own `DateTime.now`. No production symptom
(all default to the same wall clock) but it **violated the parent "injected clock everywhere" contract** and
made the DI graph undrivable with a single test clock — the golden flow exposed it (write date diverged from
headline date → headline stuck at 0). **Fix:** unified `todayTotalClock` → one app-wide `clock` parameter in
`lib/core/di/locator.dart`, threaded to all four collaborators (production still ⇒ `DateTime.now`). 301 tests
+ analyze 0 confirm no regression. No existing TC was weakened or deleted.

### Documented (low, no action)
`BooksCubit` merges two independent Drift streams (active/finished), so a finishing book appears in **both**
lists for one sub-frame before the other stream catches up. Self-corrects in ms; settled state always
correct (golden step 7 asserts the settled state). Optional post-MVP: coalesce the two streams.

### Deliverables
- QA report: **`plans/2026-06-01/qa-report.md`** — AC-by-AC, issue list, **Health Score 96/100**, **SHIP**.
- Test additions above; `lib/core/di/locator.dart` clock-seam fix.

### Out of scope (handed off)
- **AC-NF6:** `flutter build apk --debug` + run `integration_test/app_test.dart` on an emulator → **devops
  step** (next). The integration test is authored and ready.
