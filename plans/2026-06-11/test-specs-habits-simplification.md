# Test Specs — Habits Simplification (`habits-simplification.md`, Epic B)

> **⚠ SCHEMA RENUMBER (updated 2026-06-12): this epic takes the next free schema version at
> implementation time — now v8, not v6/v7.** Epic C (Bookmarks/Highlights) took v6 and the reader
> font-weight + line-spacing display settings took v7. The ladder is `v4→v5 (controls)
> →v6 (bookmarks/highlights) →v7 (font-weight/line-spacing) →v8 (habits delete)`. EVERYWHERE below
> that reads `v6` / `v7` / `from < 6` / `from < 7` / `schemaVersion 6` / `schemaVersion 7` / `v4→v6`
> / `v4→v7` / `v5→v6` / `v6→v7`, substitute `v8` / `from < 8` / `schemaVersion 8` / `v4→v8` / `v7→v8`.
> Reconcile the literals when Habits is implemented.
>
> **Mode:** Test-first / contract specs. These are the acceptance contracts the
> `flutter-developer` implements **to**, and the `flutter-tester` realises. They
> define behaviour, not implementation. Tests come first; code second.
>
> **Plan:** `plans/2026-06-11/habits-simplification.md` (AC-B1…AC-B5, AC-NF +
> ADR-B1/B2/B3; Goals G1–G4; Tasks B1–B6).
> **Toolchain:** `fvm flutter test` (headless). Tests mirror `lib/` under `test/`.
> **Schema:** Epic A takes **v5** (per the renumber banner above, the next free
> version at implementation time is now **v8**). The v4→v8 migration deletes
> legacy `type='yesno'` habits; the backup importer skips them on restore
> (migrations don't run on restore — the critical second ingress, AC-B3b).

---

## 0. Conventions every TC below inherits (read once)

These match the existing habits + migration + backup suites — follow them
verbatim so the new tests drop into the established harness.

- **Mocks** (`test/helpers/mocks.dart`): `MockHabitRepository`,
  `MockBookRepository`, `MockReadingEntryDao`, `MockBackupService`. Call
  `setUpAll(registerCommonFallbacks)` once. **`registerCommonFallbacks` must
  change** — the `registerFallbackValue(HabitType.yesno)` at `mocks.dart:80` and
  the fallback `Habit(type: HabitType.yesno, …)` at `mocks.dart:82–88` reference
  the removed enum value; both flip to `HabitType.count` (with a non-null
  `targetPages`, since a count `Habit` requires a target). This is a casualty,
  listed in §8.
- **Fixtures** (`test/helpers/habit_fixtures.dart`): `kAnchorToday`
  (Mon 2026-06-15 09:00), `habitFiftyADay()` (count, target 50 — **kept**),
  `dayTotal(date, pages)`, `gridEndingToday(...)`. The yes/no fixture
  `habitReadToday()` (`habit_fixtures.dart:12–19`) is **removed** (no callers
  remain after B6). The fixed clock is `DateTime clock() => kAnchorToday`.
- **Real DB** for migration/backup/repo specs — the migration tests build a
  prior-version file from a frozen DDL fixture, stamp `PRAGMA user_version`,
  close it, then open the **current** `AppDatabase` on the same file so the real
  `onUpgrade` runs (see `app_database_migration_test.dart` + `v2_schema.dart` /
  `v3_schema.dart`). New work follows that pattern verbatim for **`v4_schema.dart`**.
- **`bloc_test`** for cubits (form/stats); `testWidgets` for widget/nav specs;
  plain `test()` over real cubits+DB for the e2e flow (mounting a real Drift DB
  inside `testWidgets` hangs the runner — see `habits_flow_test.dart` header).
- **The intentional string seed stays** — `v2_schema.dart:117` seeds
  `type='yesno'` as a **raw string** (it predates count-only and is a fixture
  *proving deletion*); **do not** "fix" it to `'count'`. Same for the new
  `v4_schema.dart` yesno seed (§3, AC-B3a) and the AC-B3b synthetic snapshot —
  they are deliberate corruption fixtures.

**Key invariants the whole epic rests on (do not violate in any test):**
1. **One `isMet`** — `HabitEngine.isMet` is the single "met" rule;
   `TC-HENG-GREP-001a` (one `bool isMet(` in `lib/`) must stay GREEN after the
   `type`-param collapse (AC-B2).
2. **Strict `fromStorage`** — after removing the `'yesno'` case it still throws a
   loud `FormatException` on any unknown token (no silent default) — corruption
   surfaces, it is not coerced (ADR-B1).
3. **`itemCount`/grid math unchanged** — streak/grid/midnight-rollover are
   type-agnostic; their suites stay green (regression, AC-NF).

---

## Summary tables

### New / rewritten test files

| Test File | Type | Covers | New TCs |
|---|---|---|---|
| `test/features/habits/domain/habit_engine_test.dart` | unit | AC-B2 | **EDIT** — drop 5 yesno cases, retarget `isMet` (−5, edit 4) |
| `test/features/habits/domain/habit_test.dart` | unit | AC-B1,B2 | **EDIT** — strict-`fromStorage`, single-variant enum, `isValidShape` (rewrite 3) |
| `test/features/habits/presentation/cubit/habit_form_cubit_test.dart` | cubit | AC-B1,B2 | **EDIT** — count-only submit/validate, drop type-switch (rewrite ~6) |
| `test/features/habits/presentation/widgets/habit_form_page_test.dart` | widget | AC-B1 | **EDIT** — no type selector; target default 1 + helper (rewrite ~4) |
| `test/core/database/app_database_migration_test.dart` | migration | AC-B3a | extend — new `v4 → v6` group (4) |
| `test/helpers/v4_schema.dart` *(new)* | — | AC-B3a (support) | frozen v4 DDL + dual-habit seed |
| `test/features/backup/data/backup_yesno_skip_test.dart` *(new)* | db+backup | **AC-B3b (CRITICAL)** | 3 |
| `test/features/statistics/presentation/widgets/statistics_habits_tab_test.dart` *(new)* | widget | AC-B4 | 5 |
| `test/app/home_shell_nav_test.dart` *(new/extend)* | widget | AC-B4 | 3 |
| `test/features/habits/presentation/widgets/habits_list_body_test.dart` *(new)* | widget | AC-B4 | 4 |
| `test/features/habits/presentation/widgets/habit_detail_page_test.dart` | widget | AC-B5 | edit + 1 |
| `test/features/habits/presentation/widgets/habit_tile_test.dart` | widget | AC-B5 | edit + 1 |
| `test/core/grep/habits_yesno_purge_grep_test.dart` *(new)* | grep | AC-B1,B5 | 2 |
| `test/features/habits/domain/habit_engine_grep_test.dart` | grep | AC-B2 (single-`isMet`) | re-run (no edit) |
| `test/e2e/habits_flow_test.dart` | e2e | AC-NF | edit — `type` param (regression) |
| `test/helpers/mocks.dart` | — | (support) | retarget yesno fallbacks → count |
| `test/helpers/habit_fixtures.dart` | — | (support) | remove `habitReadToday()` |

### AC → TC coverage matrix (every AC mapped)

| AC | TCs |
|----|-----|
| AC-B1 | TC-B-DOM-001/002/003, TC-B-FORM-001/002, TC-B-PURGE-001, TC-B-COPY-001/002 |
| AC-B2 | TC-B-ENG-001/002/003, TC-B-GREP-ISMET (existing TC-HENG-GREP-001a, stays green) |
| AC-B3a | TC-B-MIG-001/002/003/004 |
| AC-B3b | TC-B-BKP-001 (CRITICAL), TC-B-BKP-002, TC-B-BKP-003 |
| AC-B4 | TC-B-NAV-001/002, TC-B-STATS-001/002/003/004/005, TC-B-BODY-001/002/003/004 |
| AC-B5 | TC-B-COPY-001/002, TC-B-PURGE-002 |
| AC-NF | Gate G-1 (analyze/format/suite), Gate G-2 (snapshot guard), TC-B-REG-001 (e2e), TC-B-REG-002 (streak/grid/midnight stay green), TC-B-ENG-GREP (single-`isMet`) |

---

# B1 — Count-only domain (G1)

> Files under test: `habit.dart` (single-variant `HabitType` + `'count'` token,
> strict `fromStorage`, `isValidShape` collapsed), `habit_engine.dart`
> (`isMet(int? targetPages, int dayTotalPages)` — **drops the `type` param**),
> `habit_repository_impl.dart` (normalization removed), `habit_form_cubit.dart`
> (`_HabitTarget.withTarget` deleted).
>
> **Contracts named so tests can assert them:**
> - `HabitType` has exactly one value, `count`; `count.toStorage() == 'count'`.
> - `HabitType.fromStorage('count') == count`; **any** other token (incl.
>   `'yesno'`) throws `FormatException` (strict, no default).
> - `Habit.isValidShape(int? targetPages) == (targetPages != null &&
>   targetPages >= 1)` (no `type` param / no switch). `Habit.isCount` removed (or
>   always-true and uncalled — the test asserts it has no callers via the grep).
> - `HabitEngine.isMet(int? targetPages, int dayTotalPages) ==
>   (dayTotalPages >= targetPages)`; null target → throws.

## TC-B-ENG-001 — `isMet` is `dayTotal >= target`; the type param is gone

- **Proves:** AC-B2
- **File:** `habit_engine_test.dart` (edit — retarget the `isMet` group)
- **Type:** unit
- **Given:** the collapsed signature `HabitEngine.isMet(int? targetPages, int dayTotalPages)`.
- **When:** called table-driven over the **surviving** count cases (the former
  TC-HENG-ISMET-004…009, now 2-arg): `(50,50)→true`, `(50,49)→false`,
  `(50,51)→true`, `(50,0)→false`, `(1,1)→true`, `(1,0)→false`; plus the
  property test (random `target∈[1,500]`, `dayTotal∈[0,1000]` → `isMet == dayTotal>=target`).
- **Then:** each matches `dayTotalPages >= targetPages`. **Remove** the five
  yes/no cases (TC-HENG-ISMET-001/002/003 + the "yes/no ignores target"
  defensive test) — they reference the deleted enum value and won't compile.

## TC-B-ENG-002 — a null target is a programming error → throws

- **Proves:** AC-B2 (the kept `ArgumentError.checkNotNull` guard)
- **File:** `habit_engine_test.dart`
- **Type:** unit
- **Given:** the 2-arg `isMet`.
- **When:** `HabitEngine.isMet(null, 10)`.
- **Then:** throws (`isA<Error>()` — `ArgumentError`). Reaching `isMet` with a
  null target is a bug, never "always met". (Carries forward the existing
  "count with a null target throws" intent onto the new signature.)

## TC-B-ENG-003 — `bestStreak` is unchanged (regression anchor)

- **Proves:** AC-B2 (the collapse touches only `isMet`)
- **File:** `habit_engine_test.dart`
- **Type:** unit
- **Given:** the existing `bestStreak` group (TC-HENG-BEST-001…009 + property).
- **When/Then:** **all stay green, unedited** — `bestStreak` never referenced
  `type`. Listed here so the tester re-runs them explicitly after the edit.

## TC-B-DOM-001 — single-variant enum + strict `fromStorage`

- **Proves:** AC-B1 (ADR-B1: keep the `'count'` token; strict parse)
- **File:** `habit_test.dart` (rewrite the storage-mapping group)
- **Type:** unit
- **Given:** the one-variant `HabitType { count }`.
- **When/Then:**
  - `HabitType.values` has length **1** and contains only `count`.
  - `HabitType.count.toStorage() == 'count'`.
  - `HabitType.fromStorage('count') == HabitType.count`.
  - Round-trip identity over `HabitType.values` holds.
  - `HabitType.fromStorage('yesno')` → throws `FormatException` (the **strict**
    contract — the removed case must NOT silently map; this is what makes the
    backup-skip in AC-B3b necessary). **Replaces** the old TC-HENG-MAP-001
    (`fromStorage("yesno") → yesno`), which is now an error path.
  - `HabitType.fromStorage('weekly')` → still throws `FormatException`.

## TC-B-DOM-002 — `isValidShape` is `target != null && target >= 1` (no switch)

- **Proves:** AC-B1 (dead-branch removal — CEO C3)
- **File:** `habit_test.dart` (rewrite the `isValidShape` group)
- **Type:** unit
- **Given:** the collapsed `Habit.isValidShape(int? targetPages)` (no `type` arg).
- **When/Then:**
  - `isValidShape(null) == false`; `isValidShape(0) == false`;
    `isValidShape(-3) == false`; `isValidShape(1) == true`;
    `isValidShape(50) == true`.
  - A `Habit(type: count, targetPages: 50)` has `isValid == true`,
    `isArchived` per `archivedAt`. **Remove** the yes/no validity assertions
    (the `isValidShape(yesno, …)` lines) — the enum value is gone. If `isCount`
    is retained as always-true, assert it `== true`; the no-callers guarantee is
    enforced by TC-B-PURGE-001.

## TC-B-DOM-003 — `copyWith` / construction reject a no-target count habit shape at the form boundary

- **Proves:** AC-B1 (no `_HabitTarget.withTarget` / no null-branch ternary)
- **File:** `habit_test.dart`
- **Type:** unit
- **Given:** the domain entity post-collapse.
- **When/Then:** a `Habit` built with `targetPages: null` has `isValid == false`
  (the form/cubit must supply a target ≥ 1 — see TC-B-FORM-002); a `Habit` with
  `targetPages: 5` has `isValid == true`. (Documents that "count with no target"
  is an invalid shape the form prevents, not a runtime branch — the
  `withTarget(null)` helper that used to null the yes/no target is **deleted**.)

---

# B2 — Simpler setup (G2)

> Files under test: `habit_form_page.dart` (remove `SegmentedButton<HabitType>`,
> always show target, default **1** + helper text), `habit_form_cubit.dart`
> (drop `typeChanged`/`_HabitTarget.withTarget`; `submit` always builds a count
> habit; simplify the now-tautological edit guard), `habit_form_state.dart`
> (default `count`, drop `showsTarget` / pin true).
>
> **Contracts:** the add form's initial state is a count habit with target text
> `'1'`; `submit` with a blank/zero/non-numeric target is rejected inline; a
> valid submit calls `repo.addHabit(name:, type: count, targetPages:, now:)`.

## TC-B-FORM-001 — add form: no type selector; target shown with default 1 + helper

- **Proves:** AC-B1 / G2
- **File:** `habit_form_page_test.dart` (edit/rewrite)
- **Type:** widget
- **Given:** pump `HabitFormView` over a real `HabitFormCubit` (mock repo), no
  `editing`.
- **When:** the form renders.
- **Then:**
  - `find.byKey(const Key('habit_type_segmented'))` `findsNothing` (the
    `SegmentedButton<HabitType>` is removed); no "Type" label, no "Yes/No"
    segment text (`find.text('Yes/No')` `findsNothing`).
  - `find.byKey(const Key('habit_target_field'))` `findsOneWidget` and is
    **always visible** (not gated on a type).
  - The target field pre-fills **`'1'`** and shows the helper text (the approved
    "set 1 to just keep a daily reading streak" / "Met when you read at least
    this many pages" copy — pin the exact string the implementer chooses; assert
    `find.textContaining('1')` in the helper or a `Key`).
  - The submit button reads "Add habit".

## TC-B-FORM-002 — submit: builds a count habit; rejects empty/zero/non-numeric target

- **Proves:** AC-B1 / G2 (validation)
- **File:** `habit_form_cubit_test.dart` (rewrite the add/validate group)
- **Type:** cubit (`bloc_test`)
- **Given:** `HabitFormCubit(mockRepo, clock: () => kAnchorToday)`; `addHabit`
  stubbed `→ Result.success(1)`.
- **When/Then (sub-cases):**
  1. `nameChanged('Read 30 pages a day')`, target default `'1'`, `submit()`
     → `verify(() => repo.addHabit(name: 'Read 30 pages a day',
     type: HabitType.count, targetPages: 1, now: kAnchorToday)).called(1)`;
     emits `…submitting → success`.
  2. `targetChanged('')` → `submit()` → **no** `addHabit` call; state has a
     `targetError` (≥1 message), status `failure`.
  3. `targetChanged('0')` → `submit()` → rejected, `targetError` set, no call.
  4. `targetChanged('50')`, blank name → `submit()` → `nameError` set, no call.
  - **Remove** `typeChanged`/`showsTarget` tests (TC-HBLOC-FORM-007/008
    lineage) — the type selector is gone; there is no `yesno` branch to clear
    the target.

## TC-B-FORM-003 — edit: changing a count target still prompts the re-evaluation confirm

- **Proves:** AC-B1 / G2 (keep the `confirmDestructive` edit warning; simplify
  its now-tautological `type==count` guard)
- **File:** `habit_form_page_test.dart`
- **Type:** widget
- **Given:** pump `HabitFormView` with `editing: habitFiftyADay()` (count, 50).
- **When:** change the target to `60`, tap Save.
- **Then:** the "Change daily target?" `confirmDestructive` dialog appears;
  Cancel → no `updateHabit`; Confirm → `updateHabit` called once with
  `targetPages: 60`. (The guard is now `editing != null && target changed` — no
  `state.type == count && editing.type == count` since both are tautologies.)

---

# B3a — On-disk upgrade: v4 → v6 deletes legacy yes/no (Ingress 1)

> Files under test: `app_database.dart` (`schemaVersion → 6`; new
> `if (from < 6) { DELETE FROM habits WHERE type = 'yesno'; }` step). Fixture:
> **new** `test/helpers/v4_schema.dart` (frozen v4 DDL — the current schema —
> able to seed BOTH a `'yesno'` and a `'count'` habit at v4, plus a book +
> entries), mirroring `v3_schema.dart` exactly.
>
> **Note on Epic A (v5):** if Epic A's v5 migration has landed first, the new
> step is `if (from < 6)` and `schemaVersion == 6`; the v4 fixture upgrades
> through v5→v6. If specs are authored before Epic A lands, the fixture/test
> assert `schemaVersion == 6` and that the yesno row is gone post-upgrade — the
> intermediate version count is incidental. **Pin to: the delete happens in the
> `from < 6` block and is order-independent of Epic A's `from < 5` block (R-B4).**

## TC-B-MIG-001 — v4 fixture upgrades to v6; a `type='yesno'` habit is deleted

- **Proves:** **AC-B3a** (the headline on-disk delete)
- **File:** `app_database_migration_test.dart` (new `migration v4 -> v6` group)
- **Type:** migration (real Drift over a temp file)
- **Given:** `buildV4DatabaseFile(file, books: [V4BookSeed(title:'Dune')],
  entries: [V4EntrySeed(bookId:1, isoDate:'2026-06-14', endPage:40, pagesRead:40)],
  habits: [V4HabitSeed(name:'Read every day', type:'yesno'),
  V4HabitSeed(name:'Read 50 a day', type:'count', targetPages:50)])` (stamps
  `PRAGMA user_version = 4`). Two habits seeded; one yes/no, one count.
- **When:** open the current `AppDatabase(NativeDatabase(file))` and force-open
  (`customSelect('SELECT 1')`) so `onUpgrade(4 → 6)` runs.
- **Then:**
  - `db.schemaVersion == 6`; `foreignKeysEnabled(db) == true`.
  - `db.habitDao.getAllHabits()` has length **1**; its `name == 'Read 50 a day'`,
    `type == HabitType.count`, `targetPages == 50`. The yes/no row is **gone**.
  - `watchActiveHabits()` (the read path that maps `type` via `fromStorage`)
    emits without throwing — proving no `'yesno'` token survives to crash the
    now-strict parser.

## TC-B-MIG-002 — the count habit AND its derived inputs survive untouched

- **Proves:** AC-B3a (additive / non-destructive to count habits + reading data)
- **File:** `app_database_migration_test.dart`
- **Type:** migration
- **Given:** the same dual-habit v4 fixture as TC-B-MIG-001.
- **When:** upgrade to v6.
- **Then:**
  - The book row (`getById(1)`) is intact: `title`, `totalChars`, offsets,
    `uuid`, `format` unchanged.
  - The reading entry survives: `watchEntriesInRange(...)` has the seeded row,
    `pagesRead == 40` (migration never recomputes).
  - The count habit's id/sortOrder/createdAt are preserved (only the yesno row
    was removed; the count row's primary key is untouched).

## TC-B-MIG-003 — a v4 DB with ONLY count habits is unchanged by v4→v6

- **Proves:** AC-B3a (the delete is scoped to `type='yesno'` only)
- **File:** `app_database_migration_test.dart`
- **Type:** migration
- **Given:** a v4 fixture seeding **two** count habits (no yesno).
- **When:** upgrade to v6.
- **Then:** both habits survive (`getAllHabits()` length 2, both `count`); the
  `DELETE … WHERE type='yesno'` matched nothing. Confirms the delete is not
  over-broad.

## TC-B-MIG-004 — fresh v6 `onCreate` has no yesno path; a count habit round-trips

- **Proves:** AC-B3a (clean-install correctness at v6)
- **File:** `app_database_migration_test.dart`
- **Type:** migration
- **Given:** `newTestDatabase()` (fresh, takes `onCreate`/`createAll`).
- **When/Then:** `schemaVersion == 6`; insert a `HabitsCompanion.insert(name:…,
  type: 'count', targetPages: Value(30), createdAt:…)` → reads back `count`,
  `targetPages == 30`. (A `type: 'yesno'` insert is not exercised here — count
  is the only valid token now; corruption-injection is covered by the migration
  + backup fixtures.)

> **`v4_schema.dart` fixture contract (support — not a TC):** frozen v4 DDL
> (current schema, captured the same way as `v3_schema.dart` — books with all
> v3 cols, `reading_entries` with `uuid`, `reader_settings` **with**
> `reading_margin`, plus the v3 unique indices), `PRAGMA user_version = 4`. Seed
> classes `V4BookSeed`, `V4EntrySeed`, **`V4HabitSeed({type, targetPages})`** that
> insert `type` as a **raw string** (so `'yesno'` can be seeded). `driftEpochSeconds`
> helper. Must NOT be regenerated.

---

# B3b — Backup restore skips legacy yes/no (Ingress 2, CRITICAL)

> Files under test: `backup_service.dart` `_insertRow` (or `_restoreDatabase`):
> when inserting into the `habits` table, **skip any row where `type == 'yesno'`**
> (migrations don't run on restore, so a v4/v5 backup's yesno row would be
> generic-inserted into a v6 DB and crash `_toDomain`→`fromStorage('yesno')` on
> the next read — R-B2). ADR-B2 = migration-for-upgrade + importer-skip-for-restore.
>
> **Contracts:** `importFromBytes(zip)` over a snapshot containing a
> `habits` row with `type='yesno'` completes without throwing; that row is
> **absent** post-import; `watchActiveHabits()` does not throw; **count** habits
> in the same snapshot restore and recompute correctly.

## TC-B-BKP-001 — a v-snapshot with a yesno habit imports cleanly; the row is dropped (THE CRITICAL ONE)

- **Proves:** **AC-B3b** (R-B2 — the headline catch)
- **File:** `backup_yesno_skip_test.dart` (new)
- **Type:** db + backup (real `BackupService` over real in-memory Drift +
  `BookFileStore` over a temp dir — follow `backup_service_v3_test.dart` wiring)
- **Given:** build a **synthetic backup zip** whose `backup.json` snapshot
  contains a `habits` table with TWO rows — one `{type:'yesno', name:'Read every
  day', target_pages: null}` and one `{type:'count', name:'Read 50 a day',
  target_pages: 50}` — plus a book + a couple of reading entries. The
  `schemaVersion` in the manifest is `<= _db.schemaVersion` (so the version gate
  passes). (Construct it by exporting a real DB then editing the snapshot JSON to
  inject the yesno row, OR by hand-assembling the snapshot map + zipping via
  `BackupArchive.write` — pin whichever the tester finds least brittle; the
  yesno row text is the load-bearing part.)
- **When:** `await service.importFromBytes(zip)`.
- **Then:**
  - The call **completes without throwing** (no `FormatException` from the
    strict parser — the row was skipped before insert).
  - `db.habitDao.getAllHabits()` has length **1**: the count habit only
    (`name == 'Read 50 a day'`, `targetPages == 50`). The yesno row is **absent**.
  - `getIt`/repo `watchActiveHabits().first` emits without throwing (the read
    path maps every surviving `type` via the now-strict `fromStorage`, and no
    `'yesno'` token reached the table).

## TC-B-BKP-002 — the surviving count habit restores AND recomputes correctly

- **Proves:** AC-B3b (the skip doesn't corrupt the rest of the restore)
- **File:** `backup_yesno_skip_test.dart`
- **Type:** db + backup
- **Given:** the same synthetic snapshot (yesno + count habit + a book with
  reading entries `06-03 endPage 30`, `06-04 endPage 60`).
- **When:** `importFromBytes(zip)`.
- **Then:**
  - The book restored; its derived `pagesRead`/`currentPage`/`finishedAt` were
    **recomputed** from the entry `endPage` sequence (the "never trust derived
    values" rule — `ProgressEngine.recomputeBook`), unaffected by the habits skip.
  - The count habit's derived today-grid/streak read back correctly via the
    repo over the restored `ReadingEntries` (e.g. `watchHistory` over a window
    that includes `06-04` reflects the entries). Confirms the skip is surgical:
    only the yesno **habit row** is dropped, never any reading data.

## TC-B-BKP-003 — a yesno-free backup round-trips unchanged (the skip is a no-op when absent)

- **Proves:** AC-B3b (no regression to the normal round-trip; ties to AC-NF
  backup round-trip green)
- **File:** `backup_yesno_skip_test.dart`
- **Type:** db + backup
- **Given:** export a real DB seeded with a **count-only** habit + a book.
- **When:** `exportToBytes()` → `importFromBytes(zip)`.
- **Then:** the count habit and book survive verbatim (the `WHERE type='yesno'`
  skip matched nothing); `getAllHabits()` unchanged; the schema-coverage guard
  (Gate G-2 / TC-R8-SNAP-004) stays green (the `type` column is still
  snapshotted — the column was deliberately KEPT, ADR-B1).

---

# B4 — Fold into Stats (G4)

> Files under test: `home_shell.dart` (nav 3→2: `tab_books` | `tab_stats`;
> remove the Habits destination + IndexedStack child; `_booksTab = 0` stays
> valid, Stats index → 1; pass `onOpenBooksTab` into `StatisticsPage`),
> `statistics_page.dart` (drop `const`; add `final VoidCallback? onOpenBooksTab`
> threaded `StatisticsPage → StatisticsView → _StatisticsBody`; add a
> **"Charts | Habits" `SegmentedButton` sub-toggle**; Habits view = a header with
> a **`+` `IconButton`** → `context.push('/habit/new')` over a Scaffold-less
> `HabitsListBody` wrapped in a local `BlocProvider<HabitsCubit>(create: getIt)`),
> `habits_page.dart` (extract `HabitsListBody` — Scaffold-LESS — from
> `HabitsView`'s `BlocBuilder` switch; takes `{onOpenDetail, onOpenNew, onNudge}`;
> `HabitsView` keeps its own Scaffold/AppBar/FAB for the standalone route, OR is
> removed if no longer routed — pin to: `HabitsListBody` has NO Scaffold/AppBar/FAB).
>
> **Contracts:** the bottom nav has exactly **2** destinations; Stats renders a
> Charts|Habits toggle; selecting Habits shows `HabitsListBody`; the header `+`
> pushes `/habit/new`; a tile nudge calls `onOpenBooksTab` (switch to Books);
> `HabitsListBody` introduces **no** nested `Scaffold`/`AppBar`/`FAB`.

## TC-B-NAV-001 — bottom nav has exactly two destinations (Books | Stats)

- **Proves:** AC-B4 (nav 3→2)
- **File:** `home_shell_nav_test.dart` (new/extend)
- **Type:** widget
- **Given:** pump `HomeShell` (DI seeded with the cubits the tabs resolve; mock
  repos with empty streams).
- **When:** the shell renders.
- **Then:** `find.byType(NavigationDestination)` `findsNWidgets(2)`;
  `find.byKey(const Key('tab_books'))` and `find.byKey(const Key('tab_stats'))`
  each `findsOneWidget`; `find.byKey(const Key('tab_habits'))` `findsNothing`;
  the labels are "Books" and "Stats" (no "Habits" label).

## TC-B-NAV-002 — the IndexedStack has two children; Books is index 0, Stats index 1

- **Proves:** AC-B4 (the Habits child is removed; `_booksTab = 0` stays valid)
- **File:** `home_shell_nav_test.dart`
- **Type:** widget
- **Given:** pump `HomeShell`.
- **When:** tap the Stats destination.
- **Then:** the `IndexedStack` has **2** children; tapping Stats shows the
  `StatisticsView` (`find.text('Statistics')` or a stats key); tapping Books
  shows `BookshelfPage`. No `HabitsPage`/`HabitsView` is mounted by the shell.

## TC-B-STATS-001 — Stats renders a Charts|Habits sub-toggle, Charts selected by default

- **Proves:** AC-B4 (the sub-toggle)
- **File:** `statistics_habits_tab_test.dart` (new)
- **Type:** widget
- **Given:** pump `StatisticsView` (or `StatisticsPage(onOpenBooksTab: …)`) with
  mock `StatisticsCubit` (`StatisticsLoaded`), `TodayTotalCubit`, and a
  `HabitsCubit` resolvable from DI for the Habits sub-view.
- **When:** the body renders.
- **Then:** a `SegmentedButton` (or equivalent, keyed e.g.
  `Key('stats_subtoggle')`) with **Charts** and **Habits** segments is present;
  **Charts** is selected; the chart/period/breakdown (`PeriodSelector`,
  `PeriodBarChart`/`PerBookBreakdown` or the stats empty state) is visible; the
  habits list is NOT.

## TC-B-STATS-002 — toggling to Habits shows the habits list (HabitsListBody) + a `+` header

- **Proves:** AC-B4 (sub-toggle switches Charts↔Habits; the create entry)
- **File:** `statistics_habits_tab_test.dart`
- **Type:** widget
- **Given:** Stats with a `HabitsCubit` emitting `HabitsLoaded([habitFiftyADay()
  item])`.
- **When:** tap the **Habits** segment; `pumpAndSettle`.
- **Then:** `find.byType(HabitsListBody)` `findsOneWidget`; the seeded
  `HabitTile` is visible; a `+` `IconButton` (`Key('stats_add_habit')`) is in the
  Habits-view header; the Charts content (`PeriodBarChart`/`PeriodSelector`) is
  no longer shown. Toggling back to **Charts** restores the chart and hides the
  list.

## TC-B-STATS-003 — the `+` button pushes `/habit/new`

- **Proves:** AC-B4 (create entry relocates into Stats)
- **File:** `statistics_habits_tab_test.dart`
- **Type:** widget
- **Given:** Stats on the Habits sub-view, wrapped in a router that records
  pushes (a `GoRouter` with a `/habit/new` route, or a spy on `context.push`).
- **When:** tap `Key('stats_add_habit')`.
- **Then:** navigation to `/habit/new` occurred exactly once (assert the route
  location, or that the `/habit/new` page mounted). The `/habit/*` routes
  themselves are unchanged (Non-Goal).

## TC-B-STATS-004 — empty habits state renders inside Stats (no nested Scaffold)

- **Proves:** AC-B4 (empty state + the Scaffold-less guarantee)
- **File:** `statistics_habits_tab_test.dart`
- **Type:** widget
- **Given:** Stats on the Habits sub-view with `HabitsCubit` emitting
  `HabitsLoaded([])` (empty).
- **When:** the Habits sub-view renders.
- **Then:** the first-run empty state ("Add your first reading habit" /
  "Auto-tracked from your reading") shows; **and** there is exactly **one**
  `Scaffold` in the subtree (the Stats `StatisticsView` one) and exactly **one**
  `AppBar` — `find.byType(Scaffold)` `findsOneWidget`, `find.byType(AppBar)`
  `findsOneWidget`, no `FloatingActionButton` from the habits body
  (`find.byKey(const Key('add_habit_fab'))` `findsNothing` — the FAB does not
  leak into Stats; create is the header `+`).

## TC-B-STATS-005 — a tile nudge from Stats switches to the Books tab

- **Proves:** AC-B4 (Eng HIGH-2: `onOpenBooksTab` threaded through Stats)
- **File:** `statistics_habits_tab_test.dart` (+ cross-check in `home_shell_nav_test.dart`)
- **Given:** `HomeShell` (real wiring), Stats on the Habits sub-view, a
  `HabitsLoaded` item whose `pagesToGoToday > 0` (so the tile shows the nudge).
- **When:** tap the tile's nudge (the "X pages to go today" affordance →
  `onNudge`).
- **Then:** the shell switches to the **Books** tab (`selectedIndex == 0`;
  `BookshelfPage` visible) — a **tab switch**, not a pushed route
  (`find.byType(BookshelfPage)` visible, still inside the same `HomeShell`). This
  exercises `HabitsListBody.onNudge → _StatisticsBody → StatisticsView →
  StatisticsPage.onOpenBooksTab → home_shell `() => _onTabSelected(_booksTab)``.

## TC-B-BODY-001 — `HabitsListBody` is Scaffold-less (no Scaffold/AppBar/FAB)

- **Proves:** AC-B4 / R-B3 (the extraction contract — do NOT reuse `HabitsView`)
- **File:** `habits_list_body_test.dart` (new)
- **Type:** widget
- **Given:** pump `HabitsListBody(onOpenDetail:…, onOpenNew:…, onNudge:…)` over a
  mock `HabitsCubit` (`HabitsLoaded` with one item), wrapped only in a bare
  `MaterialApp`/`Directionality` (NO Scaffold supplied by the test harness beyond
  MaterialApp's own).
- **When:** it renders.
- **Then:** `HabitsListBody` introduces **no** `Scaffold`, **no** `AppBar`, **no**
  `FloatingActionButton` of its own — `find.byType(AppBar)` `findsNothing` within
  the body subtree and `find.byKey(const Key('add_habit_fab'))` `findsNothing`.
  The list of `HabitTile`s renders directly. (Guards against the nested-Scaffold
  regression — R-B3.)

## TC-B-BODY-002 — `HabitsListBody` shows tiles + routes taps via its callbacks

- **Proves:** AC-B4 (the body's wiring)
- **File:** `habits_list_body_test.dart`
- **Type:** widget
- **Given:** `HabitsListBody` with `HabitsLoaded([item(id:7)])` and spy callbacks.
- **When/Then:** tapping the tile calls `onOpenDetail(7)`; tapping the nudge calls
  `onNudge`; (the `+`/create lives in the Stats header, so `onOpenNew` is invoked
  from there — assert `onOpenNew` is the callback the empty-state action uses).

## TC-B-BODY-003 — `HabitsListBody` renders the empty + loading + error states

- **Proves:** AC-B4 (state coverage moved into the extracted body)
- **File:** `habits_list_body_test.dart`
- **Type:** widget
- **Given:** drive `HabitsLoading` / `HabitsError('boom')` / `HabitsLoaded([])`.
- **When/Then:** loading → a `CircularProgressIndicator`; error → an `EmptyState`
  with the message; empty → the first-run empty state with its "Auto-tracked from
  your reading" subtitle and an action that calls `onOpenNew`.

## TC-B-BODY-004 — count-only copy in the extracted body (no Yes/No)

- **Proves:** AC-B4 + AC-B5 (the body shows count phrasing only)
- **File:** `habits_list_body_test.dart`
- **Type:** widget
- **Given:** `HabitsLoaded([habitFiftyADay() item with pagesToGoToday: 20])`.
- **When/Then:** the tile shows "20 pages to go" (count nudge), never "Read
  anything today"; no "Yes/No" text anywhere in the body.

---

# B5 — Copy cleanup

> Files under test: `habit_detail_page.dart` 156–158 (drop the
> `isCount ? 'Count · …' : 'Yes/No · read anything'` false branch → always
> "N pages a day"), `habit_tile.dart` 45–50 (drop the "Read anything today"
> yesno nudge branch → always "X pages to go"), `tables.dart` comments → count
> (then regen `app_database.g.dart`).

## TC-B-COPY-001 — habit detail header shows only count phrasing

- **Proves:** AC-B5
- **File:** `habit_detail_page_test.dart` (edit + 1)
- **Type:** widget
- **Given:** pump the detail header over `habitFiftyADay()` (count, target 50).
- **When/Then:** the header reads the count form (e.g. "50 pages a day");
  `find.textContaining('Yes/No')` `findsNothing`,
  `find.textContaining('read anything')` `findsNothing`. **Update** the existing
  detail-page test if it asserted the `Count · …` / `Yes/No · …` dual format.

## TC-B-COPY-002 — habit tile nudge shows "X pages to go", never "Read anything today"

- **Proves:** AC-B5
- **File:** `habit_tile_test.dart` (edit + 1)
- **Type:** widget
- **Given:** a `HabitTile` over a count item with `pagesToGoToday: 12`.
- **When/Then:** the nudge reads "12 pages to go" (or the approved count copy);
  `find.text('Read anything today')` `findsNothing`. **Remove** any existing
  tile test asserting the yes/no "Read anything today" branch (the `isCount`
  false branch at `habit_tile.dart:45–50` is deleted).

---

# Grep purge + single-`isMet` guard

## TC-B-PURGE-001 — no `HabitType.yesno` / `'yesno'` token anywhere in `lib/`

- **Proves:** AC-B1 / B5 (the blast-radius purge; R-B1)
- **File:** `habits_yesno_purge_grep_test.dart` (new)
- **Type:** grep (reads `lib/` source)
- **Given:** recurse every `.dart` under `lib/` (mirror `habit_engine_grep_test.dart`'s
  `_dartFilesIn`).
- **When/Then:**
  - **Zero** matches for `HabitType.yesno` across `lib/`.
  - **Zero** matches for the bare `'yesno'` / `"yesno"` string literal across
    `lib/` **except** any token inside the `from < 6` migration delete
    (`DELETE FROM habits WHERE type = 'yesno'`) — that ONE occurrence in
    `app_database.dart` is the legitimate cleanup and is the **only** allowed
    `'yesno'` in `lib/`. Assert the count is exactly 1 and that the matching file
    is `app_database.dart` (and the line is the migration delete). `tables.dart`
    comments and `app_database.g.dart` doc-comments must be updated to count
    (the regen drops the `'yesno'` doc text) — so they contribute **zero**.
  - Doc-comment mentions of "yesno" (the word in prose) are excluded from the
    failure — pin the regex to the **enum value** `HabitType.yesno` and the
    **quoted token** `'yesno'`/`"yesno"`, not the substring in free text.

## TC-B-PURGE-002 — no "Yes/No" / "read anything" user-facing strings in habits UI

- **Proves:** AC-B5
- **File:** `habits_yesno_purge_grep_test.dart`
- **Type:** grep
- **Given:** recurse `lib/features/habits/presentation/`.
- **When/Then:** **zero** matches for the literals `Yes/No`, `read anything`,
  `Read anything` in the presentation source (the copy is count-only).

## TC-B-ENG-GREP — single-`isMet` guard stays GREEN after the collapse

- **Proves:** AC-B2 (one definition survives the `type`-param drop)
- **File:** `habit_engine_grep_test.dart` (existing — **no edit**, re-run)
- **Type:** grep
- **Given:** the existing `TC-HENG-GREP-001a` regex `\bbool\s+isMet\s*\(`.
- **When/Then:** still exactly **1** match in `lib/` — the collapsed
  `static bool isMet(int? targetPages, int dayTotalPages)` is the only
  definition. The purity check (`TC-HENG-PURITY-001`) and the `max(0,`-once and
  no-`currentStreak`-redef checks (`001b`/`001c`) also stay green (the engine
  stays framework-free; the collapse touches no clamp/streak). **Re-run
  explicitly** post-B1.

---

# Regression / gates

## TC-B-REG-001 — `habits_flow_test.dart` stays green count-only (e2e)

- **Proves:** AC-NF (the headless habit golden flow survives the simplification)
- **File:** `test/e2e/habits_flow_test.dart` (edit — minimal)
- **Type:** e2e (real DI graph + real Drift, plain `test()`)
- **Given:** the existing flow already creates a **count** habit (target 50) and
  drives the whole ✗→✓ / streak / multi-book / persist script — it is already
  count-only in spirit.
- **When/Then:** the only change is the `addHabit(...)` call signature if the
  repo drops/keeps the `type` param: keep `type: HabitType.count` (the enum value
  still exists). The flow stays green: create count habit → 30 pages neutral →
  55 pages ✓ streak 1 → 21-day detail grid → 2nd book stays ✓ → export/import
  relaunch persists. **No yesno path is exercised** (there is none). Confirms the
  backup round-trip in step g (export → import) still works with the importer's
  yesno-skip in place (the flow has no yesno row, so the skip is inert — ties to
  TC-B-BKP-003).

## TC-B-REG-002 — streak / grid / midnight-rollover suites stay green

- **Proves:** AC-NF (type-agnostic engine/cubit behaviour unchanged — Non-Goal)
- **Files (re-run, no edit expected beyond fixture/mocks fallout):**
  `habit_engine_test.dart` `bestStreak` group, `habit_day_test.dart`,
  `habit_history_grid_test.dart`, `habit_detail_cubit_test.dart`,
  `habits_cubit_test.dart` (midnight-rollover / `MidnightScheduler` re-anchor),
  `habit_repository_impl_test.dart` (derived grid/streak over `ReadingEntries`),
  `habit_dao_test.dart`.
- **Then:** all pass after the `mocks.dart` / `habit_fixtures.dart` casualty
  edits (§8). Any test that constructed a `HabitType.yesno` habit is retargeted
  to `count` with a target (the behaviour under test — streak/grid math — is
  identical for a met-day regardless of how "met" was computed, since these
  suites feed met-dates directly or count-target reads).

## Gate G-1 (AC-NF) — analyze + format + full suite green

- **Type:** CI gate (not a test)
- **Procedure:** `fvm flutter analyze` → **0 issues** (the removed enum value
  must leave no unreachable `switch` arm / dead code — CEO C3); `dart format
  --set-exit-if-changed .` → idempotent; `fvm flutter test` → **all green** (the
  existing suite minus the removed yesno cases, plus the new TCs). Regen
  `app_database.g.dart` via `build_runner` after the `tables.dart` comment edits
  (never hand-edit the `.g.dart`).

## Gate G-2 (AC-NF) — backup schema-coverage guard stays green

- **Type:** existing test (must remain green)
- **Procedure:** the schema-coverage guard (`TC-R8-SNAP-004` in
  `backup_service_v3_test.dart`) asserts every column is snapshotted or
  denylisted. Because the `type` column is **kept** (ADR-B1 — not dropped), the
  guard needs **no** edit. Run it explicitly to confirm the `habits.type` key is
  still covered and the denylist (reminder cols) is unchanged.

---

# Existing tests to update / remove (the ~12 yesno casualties)

The plan pre-agreed the blast radius (R-B1). Precise change per file:

| File | Change |
|---|---|
| `test/helpers/mocks.dart` | **EDIT** — `registerFallbackValue(HabitType.yesno)` (line ~80) → `HabitType.count`; the fallback `Habit(type: HabitType.yesno)` (lines ~82–88) → `type: HabitType.count, targetPages: 1`. Required or every `any<Habit>()`/`any<HabitType>()` call site fails to register. |
| `test/helpers/habit_fixtures.dart` | **EDIT** — remove `habitReadToday()` (the yes/no fixture, lines 12–19); keep `habitFiftyADay()` and the grid helpers. Update the doc comment ("yes/no, no target") if it lingers. |
| `test/features/habits/domain/habit_test.dart` | **REWRITE** the storage-mapping + `isValidShape` groups → TC-B-DOM-001/002/003: single-variant enum, strict `fromStorage('yesno')→throws`, `isValidShape(int?)` (no `type` arg), drop yes/no getter assertions. |
| `test/features/habits/domain/habit_engine_test.dart` | **EDIT** — TC-B-ENG-001/002: drop the 5 yesno `isMet` cases (TC-HENG-ISMET-001/002/003 + "yes/no ignores target") and retarget the survivors + property test to the 2-arg `isMet`. `bestStreak` group untouched (TC-B-ENG-003). |
| `test/features/habits/presentation/cubit/habit_form_cubit_test.dart` | **REWRITE** the add/type/validate groups → TC-B-FORM-002: count-only submit, drop `typeChanged`/`showsTarget` tests, default-1 target, reject empty/zero/non-numeric. Keep the edit-confirm/repo-failure tests (retargeted to count). |
| `test/features/habits/presentation/widgets/habit_form_page_test.dart` | **EDIT** → TC-B-FORM-001/003: assert NO `habit_type_segmented`, target always visible + default '1' + helper; keep the edit-target confirm test. |
| `test/features/habits/presentation/widgets/habit_tile_test.dart` | **EDIT** → TC-B-COPY-002: remove the "Read anything today" yes/no branch test; assert count nudge only. |
| `test/features/habits/presentation/widgets/habit_detail_page_test.dart` | **EDIT** → TC-B-COPY-001: drop the `Yes/No · read anything` format assertion; assert "N pages a day" only. |
| `test/features/habits/presentation/widgets/habits_page_test.dart` | **EDIT/SPLIT** — the standalone `HabitsView` route may remain (with its own Scaffold/FAB) OR be superseded by the Stats-hosted body. Move the list-state coverage to `habits_list_body_test.dart` (TC-B-BODY-*); retarget any yesno habit fixture to count. If `HabitsView` is removed from routing, delete its page-level tests that assert the bottom-nav-hosted Habits tab. |
| `test/features/habits/presentation/cubit/habits_cubit_test.dart` | **EDIT** (minimal) — retarget any `HabitType.yesno` fixture/`any()` to count; midnight-rollover + shared-totals-stream behaviour is unchanged (TC-B-REG-002). |
| `test/features/habits/data/habit_repository_impl_test.dart` | **EDIT** (minimal) — retarget yesno fixtures to count; drop any `addHabit(type: yesno)` / target-normalization-to-null assertions (the normalization is removed — B1). Derived grid/streak math unchanged. |
| `test/features/habits/data/habit_dao_test.dart` | **EDIT** (minimal) — any raw `type:'yesno'` insert used to prove the DAO round-trips a yesno token: either retarget to `'count'`, OR keep it as a **raw-string corruption fixture** ONLY if it now asserts the read path rejects it (align with strict `fromStorage`). Pin to: no DAO test relies on `'yesno'` being a *valid* domain token post-B1. |
| `test/core/database/app_database_migration_test.dart` | **EXTEND** — TC-HMIG-001 inserts a habit with `type: 'yesno'` (line ~137) to prove the v1→v2 Habits table is queryable; **retarget that insert to `type: 'count'` with a target** (it isn't testing yesno semantics, just table presence). Add the new `migration v4 -> v6` group (TC-B-MIG-001…004). Bump the `schemaVersion` expectations from `4` to **`6`** across the file (every `expect(db.schemaVersion, 4)` → `6`, and the `onUpgrade(1→4)` / `(2→4)` / `(3→4)` prose to the new top). |
| `test/helpers/v2_schema.dart` | **KEEP UNCHANGED** — line 117 (`type = 'yesno'` default on `V2HabitSeed`) is the intentional raw-string seed proving deletion (R-B1). Do NOT change it to count. |

---

# Test placement rationale

- **Domain (`isMet`/`fromStorage`/`isValidShape`)** → `test/features/habits/domain/`
  (where `habit_engine_test.dart` / `habit_test.dart` live; pure, no Drift/Flutter).
- **Form** → cubit logic in `…/presentation/cubit/habit_form_cubit_test.dart`;
  widget in `…/presentation/widgets/habit_form_page_test.dart` (existing split).
- **Migration** → `test/core/database/app_database_migration_test.dart` with the
  frozen-DDL fixture in `test/helpers/v4_schema.dart` (mirrors v2/v3 pattern).
- **Backup yesno-skip (AC-B3b)** → a dedicated `test/features/backup/data/`
  file next to `backup_service_v3_test.dart` (the backup service is the home of
  restore tests).
- **Nav / Stats sub-toggle** → `test/app/home_shell_nav_test.dart` (shell-level)
  + `test/features/statistics/presentation/widgets/` (the Stats-hosted habits
  sub-view); the extracted Scaffold-less body → `test/features/habits/presentation/widgets/`.
- **Copy** → the existing detail/tile widget tests.
- **Grep purge** → `test/core/grep/` (or alongside `habit_engine_grep_test.dart`
  under `test/features/habits/domain/` — keep one home for source-introspection
  guards).

---

# Conflict Analysis

Ran the existing habits / migration / backup suites mentally against the planned
changes; the **casualties are exactly the plan's list** (R-B1, §8) — no surprises.

### Expected breakage (intentional — update, don't delete)
- The five yesno `isMet` cases, the yesno `fromStorage`/`isValidShape`
  assertions, the form type-selector tests, the tile/detail yes/no copy tests —
  all behaviour-intended removals enumerated in §8. The `mocks.dart` /
  `habit_fixtures.dart` fallback retargeting is mechanical but **mandatory**
  (mocktail can't register a removed enum value).

### The two non-obvious hazards (flagged, with tests)
- **AC-B3b (the headline):** the importer **must** skip `type='yesno'` rows
  **before** insert — because restore does **not** run migrations, the v4→v6
  delete (B3a) never fires on a restored snapshot, and the strict `fromStorage`
  (B1) would crash `watchActiveHabits()` on the next read. `TC-B-BKP-001` makes
  this explicit: a synthetic yesno-bearing snapshot must import cleanly, drop the
  row, and not throw. **Without B3b + this test, strict `fromStorage` is a
  latent crash** (R-B2). This is the single place B1's "strict parse" and the
  restore path collide — designed, not discovered.
- **Strict `fromStorage` ↔ kept `type` column:** the `type` column is KEPT
  (ADR-B1) so the backup snapshot/guard (G-2) needs no churn, and legacy backups
  still carry a `type` key. Strict parse is only **safe** because BOTH ingresses
  (B3a delete + B3b skip) guarantee no `'yesno'` token ever reaches a read.
  TC-B-DOM-001 + TC-B-MIG-001 + TC-B-BKP-001 together prove the closure.

### Unexpected breakage
- **None at the logic level.** Streak/grid/midnight-rollover are type-agnostic
  (operate on met-dates / count targets); `ProgressEngine`/`HabitEngine.bestStreak`
  are untouched, so the AC-NF5 / single-`isMet` greps stay green. The nav fold is
  pure widget composition — no cubit/repo contract changes (the `HabitsCubit`
  is reused verbatim; only its host relocates).

### Verdict: **CLEAR** — no implementation-strategy rethink. All breakage is the
pre-agreed casualty set; the one real hazard (restore re-introducing yesno) is
covered by a mandatory, explicit test (TC-B-BKP-001) so it cannot be missed.
