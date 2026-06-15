---
name: habits-simplification
status: ready
created: 2026-06-11
revised: 2026-06-11
epic: B
owner: musa
reviews: CEO ship-with-cuts · Eng approve-with-changes (both folded in)
---

# ReadLog — Epic B: Habits Simplification

> **⚠ SCHEMA RENUMBER (updated 2026-06-12):** this epic takes the **next free schema version at
> implementation time** — which is now **v8**, NOT v6/v7. Epic C (Bookmarks/Highlights) took **v6**
> and the reader **font-weight + line-spacing** display settings took **v7**, so the ladder is
> `v4 → v5 (ReaderControls) → v6 (Bookmarks/Highlights) → v7 (font-weight/line-spacing) → v8 (delete
> legacy yes/no)`. **Everywhere below that says `v6` / `v7` / `from < 6` / `from < 7` /
> `schemaVersion 6` / `schemaVersion 7` / `v4→v6` / `v4→v7`, read `v8` / `from < 8` /
> `schemaVersion 8` / `v4→v8`.** The v4 fixture upgrades through v5→v6→v7→v8. Reconcile the literals
> at implementation time (Bookmarks + the display settings land first; Habits isn't built yet). This
> is an additive, order-independent block — no collision once renumbered.

> Item 4: habits are auto-derived from reading, so the **yes/no** type is redundant — make
> habits **count-only** (just a page target), simplify setup, **delete existing yes/no habits**,
> and **fold the Habits feature out of the bottom nav into the Stats/Tracking tab** (3 tabs → 2)
> with a **"Charts | Habits" sub-toggle** and a **'+'** to create a habit.

## Context (grounded in the code)
- Bottom nav (`home_shell.dart` 44–48, 80–99): `BookshelfPage | HabitsPage | StatisticsPage`.
- `HabitType` enum (`habit.dart` 6–31) = `yesno|count`; `Habit.isValidShape` (88–91),
  `HabitEngine.isMet` (30–39) branch on it; `targetPages` null for yesno, ≥1 for count. Full
  `yesno` blast radius = ~20 files (8 production: `habit.dart`, `habit_engine.dart`,
  `habit_repository_impl.dart` 74/97, `habit_form_page.dart` 139–155, `habit_form_cubit.dart`
  61–75/144–155, `habit_form_state.dart` 25, `habit_detail_page.dart` 156–158, `habit_tile.dart`
  45; + `tables.dart` comments + ~12 test files).
- `HabitsCubit`/`HabitDetailCubit` are **type-agnostic** (operate on `metDates`) — no rule
  change; just remove dead `yesno` branches/labels. `HabitsView` (`habits_page.dart:51`) is
  already split from the page wrapper, **but it wraps its own `Scaffold`+`AppBar`+FAB** (73–83).
- Stats host: `statistics_page.dart` `_StatisticsBody` (78–125); `StatisticsPage` is `const`,
  no ctor args (24). Routes `/habit/new`, `/habit/:id`, `/habit/:id/edit` (router 80–101) — kept.
- **Backup restore does NOT re-run migrations** — `BackupService._restoreDatabase` (266–328)
  wipes + **generic-inserts raw snapshot rows**. Snapshot is generic (no habits denylist).
  Migration at schema **v4**; `HabitType.fromStorage` (`habit.dart:21`) **throws** on unknown tokens.

## Goals
1. **G1 — Count-only:** remove `HabitType.yesno` from domain/engine/UI; `isMet` keeps only
   `dayTotalPages >= target`. Keep the `type` column ('count' literal) for schema/backup stability.
2. **G2 — Simpler setup:** form drops the type selector — **name + page target only**; target
   **defaults to 1** with helper text ("set 1 to just keep a daily reading streak") to preserve
   the gentle "read anything" on-ramp.
3. **G3 — Delete legacy yes/no, BOTH ingresses:** a **v6** migration cleans on-disk upgrades AND
   the **backup importer skips `type='yesno'` rows** on restore (migrations don't run on restore).
4. **G4 — Fold into Stats:** remove the Habits bottom-nav tab (nav 3→2: Books | Stats); host the
   habits list inside Stats behind a **"Charts | Habits" sub-toggle**, with a **'+'** → `/habit/new`.

## Non-Goals
- New habit semantics (streak/grid/midnight-rollover/nudge unchanged — already type-agnostic).
- Removing nullable `categoryId` forward-compat columns (keep).
- Changing `/habit/*` routes or the detail/edit pages' existence (only the list's home + create
  entry relocate).
- Re-theming Stats; dropping the `type` column (explicitly rejected — would churn snapshot/guard).

## Design

### B1 — Count-only domain (G1) — keep the column, remove ALL dead branches
- **`HabitType`:** remove `yesno`. **Keep the one-variant enum + `type` column** ('count'
  literal) — dropping the column would force editing the schema-coverage guard (TC-R8-SNAP-004)
  and silently skip the `type` key on every legacy backup restore. **`fromStorage` stays STRICT**
  (remove the `yesno` case; keep the loud `FormatException` default) — corruption must surface,
  not be coerced. Both yes/no ingresses are closed by G3, so strict is safe.
- **`HabitEngine.isMet`:** collapse to `dayTotalPages >= targetPages`; **drop the `type` param**
  → `isMet(int? targetPages, int dayTotalPages)`; keep `ArgumentError.checkNotNull(targetPages)`
  (AC: null target throws). Update the one caller (`_gridFrom`, repo 211). `bestStreak` unchanged.
  Single-`isMet` grep guard stays green (still one definition).
- **Dead-branch removal is a HARD task, not a "lean"** (CEO C3): `Habit.isValidShape` switch →
  unconditional `targetPages != null && targetPages >= 1`; delete `_HabitTarget.withTarget`
  (form cubit 144–155, exists only to null the yesno target); repo `addHabit/updateHabit`
  normalization (74/97) → pass `targetPages` directly; `Habit.isCount` always-true → remove
  callers; no leftover `? : null` ternaries that can't take the null branch.

### B2 — Simpler setup (G2)
- `habit_form_page.dart`: remove the `SegmentedButton<HabitType>`; always show the **target**
  field ("Pages per day", **default 1** + helper text). `habit_form_cubit`: drop `typeChanged`
  + `showsTarget` (always true); `submit` always builds a count habit. `habit_form_state`:
  default count (drop the `type` field or pin it to `count`). Keep the edit-target
  `confirmDestructive` re-evaluation warning; simplify its now-tautological `type==count` guard.

### B3 — Delete legacy yes/no — BOTH ingresses (CRITICAL, from both reviews)
- **Ingress 1 — on-disk upgrade:** schema **v4→v6** *(Epic A took v5)* — add
  `if (from < 6) { await m.database.customStatement("DELETE FROM habits WHERE type = 'yesno'"); }`.
  Bump `schemaVersion` to 6. Additive/non-destructive to count habits.
- **Ingress 2 — backup restore (the one the plan first got wrong):** `_restoreDatabase` never
  re-runs migrations, so a v4 backup's `type='yesno'` row would be inserted into a v6 DB and
  **crash** `_toDomain`→`fromStorage('yesno')` on the next read. **Fix: the importer skips rows
  where `type='yesno'`** when inserting into the `habits` table (the single cleanup path for
  restore). ADR-B2 = "migration for upgrade + importer-skip for restore" (exhaustive together).
- **Fixtures/tests:** a new **`v4_schema.dart`** fixture able to seed both a yesno and a count
  habit at v4; migration test asserts the yesno row is gone, the count row + its `ReadingEntries`
  survive. A new backup test: synthetic v4 snapshot with a yesno habit → import → habit absent,
  `watchActiveHabits()` does not throw. (Note: existing `v2_schema.dart:117` intentionally seeds
  `'yesno'` as a *string* — don't "fix" those to count.)

### B4 — Fold into Stats (G4) — sub-toggle, Scaffold-less body, threaded callback
- `home_shell.dart`: remove the Habits destination + IndexedStack child → `Books | Stats` (keys
  `tab_books`/`tab_stats`); `_booksTab = 0` stays valid (Stats index → 1).
- **Extract a Scaffold-less `HabitsListBody`** from `HabitsView`'s `BlocBuilder` switch
  (`habits_page.dart:84–117`) — **do NOT reuse `HabitsView` as-is** (it nests `Scaffold`+`AppBar`+
  FAB → duplicate app bars/FAB inside Stats). The body takes `{onOpenDetail, onOpenNew, onNudge}`.
- `statistics_page.dart`: add a **"Charts | Habits" segmented sub-toggle** to `_StatisticsBody`
  (matches the owner's "internal tab section"). Charts view = today/period/chart/breakdown
  (unchanged). Habits view = a header with a **`+` `IconButton`** (→ `context.push('/habit/new')`)
  over `HabitsListBody`, wrapped in a local `BlocProvider<HabitsCubit>(create: getIt)`.
  `TodayTotalCubit` is already provided by the shell above Stats (no double-provide).
- **Thread the nudge callback (Eng HIGH-2):** add `final VoidCallback? onOpenBooksTab;` to
  `StatisticsPage`→`StatisticsView`→`_StatisticsBody`→`HabitsListBody.onNudge` (drop `const` on
  `StatisticsPage`; `home_shell.dart` passes `() => _onTabSelected(_booksTab)`). Verify no other
  `const StatisticsPage()` call site. `/habit/*` routes + detail/edit pages unchanged.

### B5 — Copy cleanup
- `habit_detail_page.dart` 156–158: drop the `isCount ? 'Count · …' : 'Yes/No · read anything'`
  false branch → always "N pages a day". `habit_tile.dart` 45: drop the "Read anything today"
  yesno nudge branch → always "X pages to go". No "Yes/No"/"read anything" strings remain (AC-B5).
- `tables.dart` 114/124/127 comments → count-only; then **regen `app_database.g.dart`** via
  `build_runner` (never hand-edit). Update `docs/architecture.md` + `CLAUDE.md` yesno prose.

## Tasks
| ID | Task | Touches |
|----|------|---------|
| B1 | Remove `yesno` + ALL dead branches; `isMet` drops `type` param; strict `fromStorage` | `features/habits/domain/*`, `data/habit_repository_impl.dart` |
| B2 | Simplify form (name + target only, default 1 + helper) | `habit_form_page.dart`, `habit_form_cubit.dart`, `habit_form_state.dart` |
| B3a | **v6** migration `DELETE … WHERE type='yesno'` + bump + `v4_schema.dart` + migration test | `app_database.dart`, `test/.../*` |
| B3b | Backup importer **skips `type='yesno'`** on restore + backup-restore test | `backup_service.dart`, `test/features/backup/*` |
| B4 | Nav 3→2; extract `HabitsListBody`; Stats sub-toggle + `+`; thread `onOpenBooksTab` | `home_shell.dart`, `statistics_page.dart`, `habits_page.dart` |
| B5 | Detail/tile copy + `tables.dart` comments + `.g.dart` regen + docs | habits widgets, `tables.dart`, docs |
| B6 | Purge yesno from tests/fixtures/mocks (~12 files; keep the intentional `v2_schema` string seed) | `test/helpers/*`, `test/features/habits/*` |

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-B1 | New habits are count-only: setup asks name + pages/day (default 1, ≥1); no Yes/No anywhere. |
| AC-B2 | `isMet` = `dayTotalPages >= target`; single-`isMet` grep guard passes; null target throws. |
| AC-B3a | Upgrading a v4 DB containing a yes/no habit deletes it; count habits + entries + stats untouched. |
| AC-B3b | Restoring a v4 backup containing a yes/no habit drops that row (no crash); count habits restore + recompute correctly. |
| AC-B4 | Nav = Books | Stats; Stats has a Charts|Habits sub-toggle; `+` → create; nudge switches to Books tab; detail/edit still open via `/habit/:id`; no nested Scaffold/duplicate app-bar. |
| AC-B5 | Only count phrasing renders ("N pages a day" / "X pages to go"); no "Yes/No"/"read anything" strings remain. |
| AC-NF | analyze 0 · format idempotent · full suite green · backup round-trip green · no regression to streaks/grid/nudge/midnight-rollover. |

## Test Strategy (specs authored in Phase 4)
- **Domain:** `isMet`/`isValidShape` count-only; null-target throws; remove the 5 yesno `isMet`
  cases; `bestStreak` unchanged.
- **Form (bloc/widget):** no type selector; target defaults to 1; submit builds count; reject
  empty/zero target.
- **Migration:** new `v4_schema.dart`; v4→v6 deletes yesno, preserves count (+ entries).
- **Backup:** v4-snapshot-with-yesno import → row skipped, no throw (AC-B3b); existing round-trip
  green; schema guard green.
- **Nav/Stats (widget):** 2 destinations; sub-toggle switches Charts↔Habits; `+` → `/habit/new`;
  empty state; nudge-from-Stats switches to Books tab.
- **Regression:** `habits_flow_test.dart` stays count-only (update the `addHabit` call if the
  `type` param is dropped); streak/grid/midnight suites green.
- **Grep purge:** no `HabitType.yesno`/`'yesno'` in lib.

## Risks
- **R-B1 (blast radius):** ~20 files; mechanical, but mocks (`registerFallbackValue(HabitType.yesno)`,
  `mocks.dart:80`), `habit_fixtures.dart:16`, and the intentional `v2_schema.dart:117` string seed
  must be handled carefully (the last is a *fixture proving deletion* — keep it a string).
- **R-B2 (restore ingress):** the headline catch — without B3b the importer reintroduces yesno +
  crashes. B3b is mandatory, with a test.
- **R-B3 (Stats nesting):** reusing `HabitsView` verbatim nests Scaffolds/app-bars/FABs → extract
  `HabitsListBody` (B4).
- **R-B4 (schema collision resolved):** Epic A = v5, Epic B = v6 — two clean additive blocks,
  order-independent.
- **R-B5 (lost yes/no on upgrade):** dev/test DBs lose yes/no habits — owner chose delete; app
  unpublished; note in release notes.

## ADRs
- **ADR-B1** Habits count-only; **keep** the one-variant `HabitType` + `type` column ('count')
  for schema/backup stability; `fromStorage` stays strict; remove all `yesno` branching.
- **ADR-B2** Delete legacy yes/no via **TWO** paths — v6 migration for on-disk upgrade +
  importer-skip for backup restore (migrations don't run on restore).
- **ADR-B3** Habits move into the Stats tab (nav 3→2) behind a Charts|Habits sub-toggle;
  `/habit/*` routes + detail/edit pages retained; only the list's home + create entry relocate.
