# Test Specs — Epic A: Configurable Reading Controls (`reading-controls.md`)

> **Mode:** Test-first / contract specs. These are the acceptance contracts the
> `flutter-developer` implements **to**, and the `flutter-tester` realises. They
> define behaviour, not implementation. Tests come first; code second.
>
> **Plan:** `plans/2026-06-11/reading-controls.md` (AC-A1…AC-A6, AC-NF +
> ADR-A1…A6). **Autoscroll is OUT of scope** — no TC below specs it.
> **Toolchain:** `fvm flutter test` (headless), `fvm flutter test
> integration_test` (device-only gates). Tests mirror `lib/` under `test/`.

---

## 0. Conventions every TC below inherits (read once)

These match the existing reader suite (`reader_cubit_test.dart`,
`reader_pop_scope_test.dart`, `reader_offset_mapping_test.dart`,
`reader_settings_store_test.dart`) — follow them verbatim so the new tests drop
into the established harness.

- **Mocks** (`test/helpers/mocks.dart`): `MockReaderRepository`,
  `MockReaderSettingsStore`, `MockBookRepository` (mocktail). Call
  `setUpAll(registerCommonFallbacks)` once. A **new**
  `MockReaderControlsStore` (mocktail over the `ReaderControlsStore` interface)
  is added to `mocks.dart`; if any `when(...any())` ever passes a
  `ReaderControlsConfig` or `ReaderAction` via `any()`, register fallbacks
  (`registerFallbackValue(ReaderControlsConfig.defaults)` /
  `registerFallbackValue(ReaderAction.none)`) in `registerCommonFallbacks`.
- **Pure layer first** — `ReaderAction`, `ReaderControlsConfig`,
  `ReaderControlsCodec`, and the `cellForLocal` / `isAnyCellMappedToControls`
  helpers are **pure** (no Flutter/Drift, no `DateTime.now()`); their tests are
  plain `test(...)` with no widget pump (mirrors `synthetic_pages_test.dart`).
- **Fake clock** — the mutable `_Now` helper (`call()` returns now, `advance(d)`
  moves it). The dwell floor `kReadingDwellFloor` = 1500 ms is unchanged this
  epic (no autoscroll). **OVERRIDE (2026-06-11):** volume/tap `scrollUp/Down` is
  a **contiguous scroll; it confirms only via the normal dwell model (not
  suppressed)** — reading by a volume/tap scroll advances confirmed progress
  through the existing dwell pipeline (the position listener fires as content
  scrolls → `onScrollOffset` → tracker → confirms on the ≥ dwell-floor dwell),
  exactly like a finger-fling. It is **not** treated as a TOC-style jump and the
  `_programmaticJump` guard is **not** set for it. Tests may assert only that
  confirmed is unchanged **immediately** after a scroll (no dwell elapsed) — never
  "no confirm even after dwelling following a scroll". Only discontinuous TOC /
  go-to **jumps** keep the suppression guard.
- **Fake parse runner** — never spawn a real isolate headlessly. Use the inline
  `parseRunner: (b, {required timeout}) async => document` / the `okRunner`
  delayed variant (see `reader_cubit_test.dart`).
- **Driving the real `ReaderScreen`** in a `testWidgets` — push it as a real
  `MaterialPageRoute` (see `reader_pop_scope_test.dart::pumpReaderRoute`) so
  `PopScope`, `Focus`, `HardwareKeyboard`, and `SelectionArea` behave as in
  production. Drive **real** system back via `tester.binding.handlePopRoute()`.
- **Real DB** for DAO/migration/store specs — `newTestDatabase()`
  (`db_harness.dart`); migration specs follow the `v3_schema.dart` /
  `app_database_migration_test.dart` fixture pattern (hand-rolled prior-version
  DDL on a temp file, then open the real `AppDatabase`).
- **Hardware key events** — synthesize via
  `tester.sendKeyDownEvent(LogicalKeyboardKey.audioVolumeUp)` /
  `sendKeyUpEvent(...)` (and `audioVolumeDown`). Assert the handler's return by
  observing the **effect** (action ran / didn't) since the framework swallows
  the bool; HUD suppression itself is the device gate (TC-A-VOL-DEVICE).
- **`ReaderControlsConfig.defaults`** invariant referenced throughout: 10×9
  grid, all 90 cells `none` **except the center single-tap = `toggleControls``;
  `volumeKeysEnabled = true`, `volumeUpAction = scrollUp`,
  `volumeDownAction = scrollDown`; `brightness = 1.0`.

**Key invariants no test may violate:** (1) the dispatch switch lives in
**exactly one** place (`ReaderActionDispatcher`) — TC-A-GREP-001; (2) the
runtime tap box and the editor preview box are the **same** box
(TC-A-TAP-006); (3) the brightness scrim is `IgnorePointer` and **below** the
overlay/badge in the Stack (TC-A-BRIGHT-003).

---

## Summary tables

### New / edited test files

| Test File | Type | Covers | New TCs |
|---|---|---|---|
| `test/features/reader/domain/reader_action_test.dart` *(new)* | unit | AC-A2a, A0 enum | 3 |
| `test/features/reader/domain/reader_controls_config_test.dart` *(new)* | unit | AC-A2a default-map | 3 |
| `test/features/reader/domain/reader_controls_codec_test.dart` *(new)* | unit | AC-A2a persistence | 5 |
| `test/features/reader/domain/cell_for_local_test.dart` *(new)* | unit | AC-A2b hit math | 5 |
| `test/core/database/reader_controls_dao_test.dart` *(new)* | db | AC-A2a, A0b | 3 |
| `test/core/database/app_database_migration_test.dart` | migration | AC-A2a, A0b | extend — 2 |
| `test/features/reader/data/reader_controls_store_test.dart` *(new)* | unit+db | AC-A2a lazy default | 4 |
| `test/features/reader/presentation/reader_action_dispatcher_test.dart` *(new)* | widget | AC-A1, A2b, A4, A5 | 6 |
| `test/features/reader/presentation/reader_volume_keys_test.dart` *(new)* | widget | AC-A1, A1b | 6 |
| `test/features/reader/presentation/reader_tap_zone_runtime_test.dart` *(new)* | widget | AC-A2b, A6 | 6 |
| `test/features/reader/presentation/widgets/tap_zone_editor_test.dart` *(new)* | widget | AC-A2a | 5 |
| `test/features/reader/presentation/widgets/reader_brightness_scrim_test.dart` *(new)* | widget | AC-A4 | 5 |
| `test/features/reader/presentation/widgets/reader_controls_overlay_test.dart` | widget | AC-A5 | edit — 5 |
| `test/features/reader/presentation/cubit/reader_cubit_test.dart` | bloc | AC-A4, A2b | extend — 3 |
| `test/features/backup/data/backup_service_controls_test.dart` *(new)* | db+backup | AC-A2a, AC-NF | 2 |
| `test/core/backup/snapshot_test.dart` | unit+db | AC-NF (TC-R8-SNAP-004) | confirm — 1 |
| `test/core/reader_controls_dispatch_grep_test.dart` *(new)* | grep | AC-NF (ADR-A1) | 2 |
| `test/helpers/mocks.dart` | — | (support) | add `MockReaderControlsStore` + fallbacks |
| `integration_test/reader_test.dart` | device | AC-A1, A4 | add — 2 |

### Regression suites that MUST stay green (hard gates — AC-NF publish-blocker)

| Suite | Why it gates Epic A |
|---|---|
| `test/features/reader/presentation/reader_pop_scope_test.dart` | exit-commit / system-back path must NOT regress (volume/tap/brightness add no new commit; the single-top-bar back button still pops). |
| `test/features/reader/presentation/reader_offset_mapping_test.dart` | restore / jump / confirmed-monotonic must NOT regress (a volume `scrollUp/Down` is navigation, never confirms; tap dispatch replaces canvas-tap but `toggleControls` is unchanged). |
| `test/core/progress/ac_nf5_grep_test.dart` (TC-R9-GREP-001/002) | single clamp / single recompute — Epic A adds **no** new math. |
| `test/features/reader/data/reader_settings_store_test.dart` | the cubit↔settings-store-interface grep + merge tests stay green; `ReaderControlsStore` is a *second* interface seam, never a concrete import in the cubit. |

---

# A0 — Shared foundation: `ReaderAction` + `ReaderControlsConfig` + `ReaderControlsCodec` (pure)

> Files under test: `features/reader/domain/reader_action.dart` (the 7-case
> enum + `toStorage`/`fromStorage` + UI label/icon map kept presentation-side),
> `features/reader/domain/reader_controls_config.dart` (the persisted value
> object + `defaults` + `isAnyCellMappedToControls`),
> `features/reader/domain/reader_controls_codec.dart` (pure encode/decode,
> mirrors `ReaderSettingsCodec`).
>
> **Contract:** `ReaderAction { none, toggleControls, scrollUp, scrollDown,
> brightnessUp, brightnessDown, toggleDayNight }` — exactly **7** cases, no
> autoscroll. Each has a stable string token via `toStorage()`; `fromStorage`
> maps an unknown token → `none`. `ReaderControlsConfig` holds
> `volumeKeysEnabled`, `volumeUpAction`, `volumeDownAction`, `tapGridColumns`
> (10), `tapGridRows` (9), `tapSingleActions` (length 90), `tapDoubleActions`
> (length 90), `brightness` (0.15..1.0).

## TC-A-ENUM-001 — the enum has exactly the 7 spec cases, no autoscroll

- **Proves:** A0 (enum shape) · ADR-A6 (autoscroll dropped — no slot reserved)
- **File:** `reader_action_test.dart`
- **Type:** unit
- **Given:** the `ReaderAction` enum.
- **When:** reading `ReaderAction.values`.
- **Then:** `values.length == 7`; the set of names is exactly
  `{none, toggleControls, scrollUp, scrollDown, brightnessUp, brightnessDown,
  toggleDayNight}`; **no** `autoscroll`/`autoScroll` member exists (assert by
  name absence). *(Guards against a sneaky reserved slot — ADR-A6 says future
  autoscroll is a pure additive case, not a placeholder now.)*

## TC-A-ENUM-002 — every action round-trips through `toStorage`/`fromStorage`

- **Proves:** AC-A2a (token stability — every token survives persistence)
- **File:** `reader_action_test.dart`
- **Type:** unit
- **Given:** each `action in ReaderAction.values`.
- **When:** `ReaderAction.fromStorage(action.toStorage())`.
- **Then:** equals the original `action` for **all 7**; each `toStorage()` token
  is non-empty and unique across the 7 (assert the 7 tokens form a 7-element
  set — no collisions that would silently remap on decode).

## TC-A-ENUM-003 — unknown / empty token decodes to `none` (forward-compat)

- **Proves:** AC-A2a (malformed-token safety)
- **File:** `reader_action_test.dart`
- **Type:** unit
- **Given:** tokens `'autoscroll'` (a future/removed name), `'garbage'`, `''`.
- **When:** `ReaderAction.fromStorage(token)`.
- **Then:** each returns `ReaderAction.none` (never throws; an unknown maps to
  the safe no-op so a forward-saved map can't crash an older build).

## TC-A-CFG-001 — `ReaderControlsConfig.defaults` matches the spec default map

- **Proves:** AC-A2a (the default-map invariant — center = show-controls)
- **File:** `reader_controls_config_test.dart`
- **Type:** unit
- **Given:** `ReaderControlsConfig.defaults`.
- **When:** inspecting its fields.
- **Then:** `tapGridColumns == 10`, `tapGridRows == 9`,
  `tapSingleActions.length == 90`, `tapDoubleActions.length == 90`;
  `volumeKeysEnabled == true`, `volumeUpAction == scrollUp`,
  `volumeDownAction == scrollDown`, `brightness == 1.0`; **exactly one** single
  cell is non-`none` and it is `toggleControls`, located at the center cell
  (`row 4, col 5` for 10×9 → index `4*10+5 == 45`, or whatever the documented
  center formula yields — pin it to the formula `centerIndex = (rows~/2)*cols +
  (cols~/2)`); **all** double-tap cells are `none`.

## TC-A-CFG-002 — `isAnyCellMappedToControls` predicate is true for default, false when cleared

- **Proves:** AC-A2a · AC-A6 (the predicate the G6 handle deliberately does
  NOT depend on — see TC-A-TAP-005)
- **File:** `reader_controls_config_test.dart`
- **Type:** unit
- **Given:** `defaults` (center = toggleControls) and a copy with **every** cell
  forced to `none` (single + double).
- **When:** calling `config.isAnyCellMappedToControls` on each.
- **Then:** `true` for defaults, `false` for the all-`none` copy. *(This is the
  buggy-predicate-must-never-trap scenario: the value is correct, but A6 proves
  the edge handle ignores it regardless.)*

## TC-A-CFG-003 — `brightness` is constrained to `[0.15, 1.0]` on construction/copy

- **Proves:** AC-A4 (the 0.15 floor lives in the value object, single home)
- **File:** `reader_controls_config_test.dart`
- **Type:** unit
- **Given:** `defaults.copyWith(brightness: 0.0)` and `copyWith(brightness: 2.0)`.
- **When:** reading back `brightness`.
- **Then:** clamps to `0.15` and `1.0` respectively (never below 0.15, never
  above 1.0). A value already in range (e.g. `0.5`) is preserved exactly.

## TC-A-CODEC-001 — full config round-trips through `encode`/`decode` (every token)

- **Proves:** AC-A2a (persistence fidelity — every action token in both maps)
- **File:** `reader_controls_codec_test.dart`
- **Type:** unit
- **Given:** a **non-default** config where the two 90-length action lists are
  seeded so **every one of the 7 actions appears at least once** in
  `tapSingleActions` and in `tapDoubleActions` (e.g. cycle the actions across
  cells), `volumeUpAction = brightnessUp`, `volumeDownAction = toggleDayNight`,
  `volumeKeysEnabled = false`, `brightness = 0.4`.
- **When:** `ReaderControlsCodec.decode(ReaderControlsCodec.encode(config))`.
- **Then:** the decoded config `==` the original (every scalar + both 90-length
  lists element-for-element). Confirms the CSV-of-tokens encoding preserves all
  7 tokens and the grid dimensions.

## TC-A-CODEC-002 — a wrong-length action map decodes to the default map (stale reset)

- **Proves:** AC-A2a (decode of a wrong-length map → default, not a crash)
- **File:** `reader_controls_codec_test.dart`
- **Type:** unit
- **Given:** an encoded form whose `tapSingleActions` CSV has the **wrong**
  number of tokens for the declared grid (e.g. 50 tokens but `cols*rows == 90`),
  built by tampering with the stored string/map.
- **When:** `ReaderControlsCodec.decode(tampered)`.
- **Then:** the result's tap maps fall back to **the default map** (center =
  `toggleControls`, rest `none`) rather than mis-indexing; the scalar fields
  (brightness/volume) still decode from their own (valid) tokens. *(A
  length≠cols×rows mismatch must reset the grid, never silently truncate/pad and
  mis-assign actions to cells.)*

## TC-A-CODEC-003 — a grid-dimension change self-describes → a stale map resets

- **Proves:** AC-A2a (grid-dim self-describe: a future 10×9 → e.g. 12×9 resize
  detects a stale persisted map and resets rather than mis-indexing)
- **File:** `reader_controls_codec_test.dart`
- **Type:** unit
- **Given:** an encoded blob declaring `cols=10,rows=9` with a valid 90-token
  map; then **decode it against a runtime expecting `cols=12,rows=9`** (simulate
  the resize by passing the expected dims to `decode`, or by re-encoding with
  new dims and asserting the old map isn't reused).
- **When:** decoding under the new dimensions.
- **Then:** the stored cols/rows that don't match the expected dims cause the tap
  maps to reset to the new-dimension **default map** (length `12*9`), so no cell
  is mis-indexed. The persisted dims being part of the blob is what makes the
  staleness detectable — assert the encoded blob carries `cols`+`rows`.

## TC-A-CODEC-004 — a malformed / missing map (null, empty, junk) decodes to defaults

- **Proves:** AC-A2a (robustness of the whole-config decode)
- **File:** `reader_controls_codec_test.dart`
- **Type:** unit
- **Given:** `null`, an empty string/map, and a structurally-junk blob
  (`'{not json'` or a map missing required keys).
- **When:** `ReaderControlsCodec.decode(input)`.
- **Then:** each returns `ReaderControlsConfig.defaults` (no throw). Mirrors
  `ReaderSettingsCodec`'s decode-of-garbage → defaults behaviour.

## TC-A-CODEC-005 — an unknown action token inside an otherwise-valid map → that cell is `none`

- **Proves:** AC-A2a (cell-level forward-compat — one bad token doesn't reset
  the whole map)
- **File:** `reader_controls_codec_test.dart`
- **Type:** unit
- **Given:** a valid 90-token `tapSingleActions` CSV where **one** token is
  `'autoscroll'` (unknown) and the length is still exactly 90.
- **When:** decode.
- **Then:** the map decodes normally and that single cell becomes
  `ReaderAction.none` (per `fromStorage`); all other cells keep their actions.
  *(Distinguish from TC-A-CODEC-002: a length match with one bad token degrades
  one cell; a length mismatch resets the whole map.)*

---

# A0b — `ReaderControls` table + DAO + migration v4→v5 + DI

> Files under test: `core/database/tables.dart` (new `ReaderControls` single-row
> table), `core/database/app_database.dart` (`schemaVersion 5` + `if (from < 5)`
> step), `core/database/daos/reader_controls_dao.dart` (new DAO),
> `core/di/locator.dart`. The two action maps persist as compact CSV via
> `ReaderControlsCodec`; cols/rows/brightness/volume as their own columns.
>
> **Contract:** `ReaderControls` is a **single-row** table keyed `id = 1`. The
> migration creates the table **only** (no row insert — avoid a double-insert);
> the **store** lazy-inits the default row on first read. v4→v5 is additive +
> non-destructive (every prior table/row intact).

## TC-A-DAO-001 — DAO upsert-by-id-1 writes and reads back the single row

- **Proves:** A0b (DAO read/write of the single-row table)
- **File:** `reader_controls_dao_test.dart`
- **Type:** db (real in-memory Drift via `newTestDatabase()`)
- **Given:** a fresh DB (table exists, empty).
- **When:** `dao.upsert(row)` for a non-default row (`id = 1`,
  `brightness = 0.4`, encoded maps), then `dao.watchRow().first` (or `getRow`).
- **Then:** the read-back row equals what was written; a second `upsert` with a
  different `brightness` overwrites the **same** row (`id = 1`) — the row count
  stays **1** (assert `SELECT COUNT(*)` == 1). No second row is ever created.

## TC-A-DAO-002 — `watchRow` emits on every write (reactive)

- **Proves:** A0b (reactive stream — the store/cubit watch it)
- **File:** `reader_controls_dao_test.dart`
- **Type:** db
- **Given:** subscribe to `dao.watchRow()`.
- **When:** `upsert` twice with different `brightness` values.
- **Then:** the stream emits the successive states in order (collect via
  `emitsInOrder` or a captured list); confirms a live update drives the reader
  config without a re-open.

## TC-A-DAO-003 — empty table → `watchRow` emits "no row" (the store handles lazy default, not the DAO)

- **Proves:** A0b (the DAO is row-agnostic; lazy-init is the store's job — ADR-A2)
- **File:** `reader_controls_dao_test.dart`
- **Type:** db
- **Given:** a fresh DB, no `upsert` yet.
- **When:** `dao.watchRow().first` / `dao.getRow()`.
- **Then:** returns `null` / empty (the DAO does **not** fabricate a default).
  *(This pins the boundary: the migration didn't insert, the DAO doesn't insert
  — only the store does, lazily; see TC-A-STORE-001.)*

## TC-A-MIG-001 — v4→v5 creates the `ReaderControls` table; prior data preserved

- **Proves:** AC-A2a · A0b (additive, non-destructive migration)
- **File:** `app_database_migration_test.dart` (extend — add a v4→v5 group,
  follow the `v3_schema.dart` fixture pattern; a `v4_schema.dart` fixture is
  added under `test/helpers/`)
- **Type:** migration (temp-file DB, hand-rolled v4 DDL → open real `AppDatabase`
  at `schemaVersion 5`)
- **Given:** a v4 database file (schemaVersion 4 — books/entries/habits/
  reader_settings, **no** `reader_controls`), seeded with ≥1 book + ≥1 reading
  entry + a per-book `reader_settings` row.
- **When:** constructing the real `AppDatabase` on the same file (triggers
  `onUpgrade(from: 4, to: 5)`).
- **Then:** the `reader_controls` table now **exists** (queryable, no throw); the
  seeded books / entries / habits / reader_settings rows are **all intact**
  (count + key fields unchanged); `PRAGMA foreign_keys` still ON. *(Mirror
  TC-R1-MIG-* additive-non-destructive proof.)*

## TC-A-MIG-002 — the migration does NOT insert a controls row (lazy-default is the store's)

- **Proves:** A0b · ADR-A2 (no double-insert)
- **File:** `app_database_migration_test.dart`
- **Type:** migration
- **Given:** the just-migrated v5 DB from TC-A-MIG-001.
- **When:** `SELECT COUNT(*) FROM reader_controls` immediately post-migration
  (before any store access).
- **Then:** the count is **0** (the migration created the table empty; the
  default row is materialised only on first store read — TC-A-STORE-001). Guards
  against the migration + store **both** inserting (a duplicate-row bug).

---

# A0b (store) — interface-typed `ReaderControlsStore` (lazy default row)

> Files under test: `features/reader/domain/reader_controls_store.dart` (the
> `abstract interface class` — `watch()` / `save()`),
> `features/reader/data/reader_controls_store_impl.dart` (wraps the DAO + codec,
> lazy-inits the default row). The cubit/page depend on the **interface** only
> (a concrete import would fail the store-interface grep — mirror
> `reader_settings_store`'s seam).

## TC-A-STORE-001 — first `watch()`/read on an empty table lazily yields the default config

- **Proves:** AC-A2a (lazy default row — single-row guarantee)
- **File:** `reader_controls_store_test.dart`
- **Type:** unit+db (real DAO over `newTestDatabase()`)
- **Given:** a fresh DB (empty `reader_controls`).
- **When:** the store's `watch().first` (or `current()`).
- **Then:** yields `ReaderControlsConfig.defaults` (center = toggleControls,
  volume on, brightness 1.0); **and** a row now exists in the table
  (`COUNT(*) == 1`, id 1) — the read **materialised** the default exactly once.

## TC-A-STORE-002 — lazy-init is idempotent (concurrent/repeated reads make exactly one row)

- **Proves:** AC-A2a (single-row guarantee under repeated access)
- **File:** `reader_controls_store_test.dart`
- **Type:** unit+db
- **Given:** a fresh DB.
- **When:** `watch().first` **twice** (and/or two near-simultaneous reads) before
  any `save`.
- **Then:** `COUNT(*) FROM reader_controls == 1` (never 2). The default row is
  created once; a second read reuses it. *(Upsert-by-id-1 makes this safe even
  if both race.)*

## TC-A-STORE-003 — `save()` persists a non-default config and `watch()` re-emits it

- **Proves:** AC-A2a (write-through + reactive)
- **File:** `reader_controls_store_test.dart`
- **Type:** unit+db
- **Given:** the store over a real DAO; subscribe to `watch()`.
- **When:** `save(defaults.copyWith(brightness: 0.3, volumeKeysEnabled: false))`.
- **Then:** `watch()` re-emits a config with `brightness == 0.3` and
  `volumeKeysEnabled == false`; re-reading via a fresh store instance over the
  **same** DB returns the same persisted config (survives "restart").

## TC-A-STORE-004 — the cubit/page reference the store INTERFACE, never the impl (grep)

- **Proves:** AC-NF · ADR-A1/A2 (interface seam, mirrors the settings-store grep)
- **File:** `reader_controls_store_test.dart` (a grep-style sub-test) **or**
  folded into `reader_controls_dispatch_grep_test.dart`
- **Type:** grep
- **Given:** the production sources `reader_cubit.dart`, `reader_page.dart`,
  `reader_action_dispatcher.dart`.
- **When:** scanning their imports/usages.
- **Then:** none imports `reader_controls_store_impl.dart` or names the concrete
  `ReaderControlsStoreImpl` (only `ReaderControlsStore`). *(A new concrete import
  in the cubit/page would fail this — same guard shape as the existing
  reader-settings-store-interface test.)*

---

# A0c — `ReaderActionDispatcher` (presentation; one dispatch switch)

> Files under test: `features/reader/presentation/reader_action_dispatcher.dart`
> (holds the `ReaderCubit` + the view's `ItemScrollController` /
> `ScrollOffsetController` + a brightness setter callback). One
> `dispatch(ReaderAction)` switch; `scrollUp/Down` route to a single
> `scrollByViewport(fraction)` helper; `toggleDayNight` / brightness / overlay
> route to the cubit/store.
>
> **Contract:** `dispatch(action)` maps each `ReaderAction` to exactly one
> effect; `none` is a no-op; `scrollUp/Down` move the scroll controller and do
> **not** confirm progress; the dispatch `switch` exists in exactly one file
> (TC-A-GREP-001).

## TC-A-DISP-001 — each action triggers exactly its one effect

- **Proves:** AC-A1 · AC-A2b · AC-A4 · A0c (the dispatch table)
- **File:** `reader_action_dispatcher_test.dart`
- **Type:** widget (needs a real `ItemScrollController` attached to a pumped
  `ScrollablePositionedList`; cubit is real over mock repos; brightness setter
  is a captured spy callback)
- **Given:** a dispatcher wired to a real cubit, a scroll controller attached to
  a small pumped list, and a `recordedBrightness` spy.
- **When:** calling `dispatch(action)` for each non-`none` action.
- **Then:**
  - `toggleControls` → `cubit.state.overlayVisible` flips.
  - `scrollUp` → the list scrolls toward the top by ≈ one viewport fraction;
    `scrollDown` → toward the bottom (assert the controller's reported position
    moved in the right direction; assert **`cubit.confirmedOffset` unchanged
    IMMEDIATELY** — no dwell elapsed. Per the 2026-06-11 OVERRIDE the scroll is a
    contiguous scroll that confirms via the normal dwell model, so this asserts
    only the instantaneous post-scroll state, NOT "never confirms after a dwell").
  - `brightnessUp`/`brightnessDown` → the store's `save` is called with
    brightness stepped up/down (clamped at 1.0 / 0.15) and persists.
  - `toggleDayNight` → `cubit.settings` palette toggles day↔night and
    `saveForBook`/`saveGlobal` is invoked.

## TC-A-DISP-002 — `none` is a guaranteed no-op

- **Proves:** AC-A2b (an unmapped cell does nothing — not a hidden default)
- **File:** `reader_action_dispatcher_test.dart`
- **Type:** widget
- **Given:** the wired dispatcher; capture overlay/scroll/brightness state.
- **When:** `dispatch(ReaderAction.none)`.
- **Then:** nothing changes — overlay unchanged, no scroll, no brightness write,
  no day/night flip, no exception.

## TC-A-DISP-003 — `scrollUp/Down` use ONE `scrollByViewport` primitive (no duplicated math)

- **Proves:** A0c · AC-NF (single scroll primitive, mirrors AC-NF5 single-home)
- **File:** `reader_action_dispatcher_test.dart` (asserted via behaviour) +
  cross-ref TC-A-GREP-001 (asserted via grep)
- **Type:** widget
- **Given:** the dispatcher.
- **When:** `dispatch(scrollUp)` then `dispatch(scrollDown)`.
- **Then:** both move by the **same** magnitude viewport fraction in opposite
  directions (assert the up delta == −down delta in scroll units). The grep
  (TC-A-GREP-001) proves there is one `scrollByViewport` helper.

---

# A1 — Volume keys (G1)

> Files under test: `reader_page.dart` (a single high-level
> `HardwareKeyboard.instance.addHandler` **or** an app-root `Focus`, plus
> focus-restoration on selection-mode / sheet transitions), the dispatcher
> (A0c), and the config's `volumeKeysEnabled` / `volumeUp/DownAction`.
>
> **Contract:** a `KeyDownEvent` for `audioVolumeUp`/`audioVolumeDown` dispatches
> the mapped action and returns `handled` (suppressing the system volume change)
> **iff** `volumeKeysEnabled`; when disabled it returns `ignored` (normal
> volume). The handler survives selection-mode enter/exit and sheet open/close.

## TC-A-VOL-001 — volume up/down run the default actions (scrollUp / scrollDown)

- **Proves:** AC-A1 (the default mapping)
- **File:** `reader_volume_keys_test.dart`
- **Type:** widget (real `ReaderScreen` route, `ReaderControlsConfig.defaults`)
- **Given:** the reader open with default controls (volume up = scrollUp, down =
  scrollDown), overlay hidden, content scrollable.
- **When:** `tester.sendKeyDownEvent(LogicalKeyboardKey.audioVolumeUp)` then
  `sendKeyDownEvent(audioVolumeDown)` (with matching up-events).
- **Then:** the canvas scrolled toward the top on volume-up and toward the bottom
  on volume-down (assert via the reported position / a visible heading moving);
  **`confirmedOffset` is unchanged IMMEDIATELY after the scrolls** (no dwell
  elapsed). Per the 2026-06-11 OVERRIDE a volume scroll is a **contiguous scroll
  that confirms via the normal dwell model (not suppressed)** — so do NOT assert
  "never confirms even after dwelling"; assert only the instantaneous state right
  after the key event (and that `updateCurrentPage` was not driven upward by the
  scroll itself, absent a dwell).

## TC-A-VOL-002 — volume keys honour a non-default mapping

- **Proves:** AC-A1 (assignable actions)
- **File:** `reader_volume_keys_test.dart`
- **Type:** widget
- **Given:** the controls store seeded with `volumeUpAction = brightnessUp`,
  `volumeDownAction = toggleDayNight`.
- **When:** send volume-up, then volume-down.
- **Then:** volume-up steps brightness up (store `save` with higher brightness);
  volume-down toggles day↔night. Confirms the keys dispatch through the same
  `ReaderActionDispatcher`, not a hard-wired scroll.

## TC-A-VOL-003 — master toggle OFF: keys are ignored, system volume unaffected (headless proxy)

- **Proves:** AC-A1 (master on/off)
- **File:** `reader_volume_keys_test.dart`
- **Type:** widget
- **Given:** controls store seeded `volumeKeysEnabled = false`.
- **When:** send volume-up / volume-down.
- **Then:** **no** reader action runs (no scroll, no brightness change, no
  day/night flip); the handler returned `ignored` so the framework would pass the
  key to the OS (HUD/actual-volume suppression is the device gate
  TC-A-VOL-DEVICE — here assert only "reader did nothing").

## TC-A-VOL-004 — volume keys survive entering+exiting SELECTION mode (focus restored) [GAP]

- **Proves:** **AC-A1b** (the review-flagged focus-survival gap)
- **File:** `reader_volume_keys_test.dart`
- **Type:** widget
- **Given:** reader open, default controls; confirm volume-up scrolls (baseline).
- **When:** enter selection mode (tap the "Select text" overlay action →
  `selectionMode == true`, focus may move to `SelectionArea`); send volume-up
  **while in selection mode**; then exit selection mode (system back, per the
  existing R-E branch); send volume-up again.
- **Then:** during selection mode the volume key still dispatches its mapped
  action (or is intentionally suppressed alongside taps — pin to the plan: A1
  keys remain active; **selection mode suppresses tap+edge-handle, not volume**);
  **after** exiting, volume-up scrolls again exactly as the baseline — focus was
  **restored**, the handler was not orphaned. *(Pre-fix, a body-level autofocus
  fighting `SelectionArea` would swallow the key after selection mode — this
  catches that.)*

## TC-A-VOL-005 — volume keys survive opening+closing a SHEET (settings / go-to / editor) [GAP]

- **Proves:** **AC-A1b** (focus restored after a `TextField`/sheet/dropdown)
- **File:** `reader_volume_keys_test.dart`
- **Type:** widget
- **Given:** reader open, default controls; baseline volume-up scrolls.
- **When:** open the settings sheet (`showReadingSettingsSheet`), interact with a
  `TextField` (e.g. focus the go-to-page field), close the sheet; **then** send
  volume-up.
- **Then:** volume-up scrolls again post-close — the handler is reinstated when
  the sheet's focus scope is popped (no permanent focus theft by the field).
  Repeat the assertion across opening the **tap-zone editor** and closing it.

## TC-A-VOL-006 — a volume key with no reader effect doesn't crash when content can't scroll

- **Proves:** AC-A1 (robustness at content edges)
- **File:** `reader_volume_keys_test.dart`
- **Type:** widget
- **Given:** a tiny single-page document already fully on screen.
- **When:** send volume-down repeatedly (nothing more to scroll).
- **Then:** no exception (`tester.takeException()` isNull); the key is still
  `handled` (volume HUD stays suppressed); confirmed offset still 0.

## TC-A-VOL-DEVICE — volume keys suppress the system volume HUD on a real device

- **Proves:** **AC-A1** (the native HUD-suppression hard gate — like AC-PERF)
- **File:** `integration_test/reader_test.dart` (add)
- **Type:** device (emulator/phone)
- **Given:** the real app, a book open, default controls (master on).
- **When:** press the physical volume-up/down keys.
- **Then:** the reader scrolls **and** the system volume slider/HUD does **not**
  appear and the media volume does **not** change. With the master toggle OFF,
  the HUD appears and volume changes normally. *(Manual/flutter-debugger
  verification; if some OEM skin still shows the HUD, the
  `MainActivity.dispatchKeyEvent` MethodChannel fallback — TODO-A3 — is engaged.
  This gate decides "A1 done.")*

---

# A2 — Tap-zone editor + runtime dispatch + edge handle (G2, G6)

> Files under test: a pure `cellForLocal(...)` (in
> `features/reader/domain/` or a `core/reader/` helper), the runtime tap
> dispatch replacing the bare canvas-tap `toggleOverlay` in `reader_page.dart`
> (single `onTapUp` / armed-only `onDoubleTap`), the always-on edge handle in
> `reader_page.dart`, and the new `tap_zone_editor.dart`.
>
> **Contract:** `cellForLocal(dx, dy, size, cols, rows)` is a **pure** function
> returning a cell index in `[0, cols*rows)`, clamping out-of-box taps to the
> nearest edge cell. The grid spans the **full runtime tap box** (ignores the
> reading margin); the editor preview renders the grid in the **same** box. A
> cell fires its single action via `onTapUp` instantly **unless** its double
> action ≠ `none`, in which case it arms `onDoubleTap` (accepting the delay).
> Selection mode suppresses **all** tap actions **and** the edge handle. The edge
> handle is rendered **unconditionally** (not gated on
> `isAnyCellMappedToControls`).

## TC-A-CELL-001 — `cellForLocal` maps interior points to the correct cell index

- **Proves:** AC-A2b (the hit math — pure)
- **File:** `cell_for_local_test.dart`
- **Type:** unit
- **Given:** `size = Size(1000, 900)`, `cols = 10`, `rows = 9` (each cell
  100×100).
- **When:** `cellForLocal` at the **center** of several known cells, e.g.
  `(50, 50)` → cell (col 0,row 0) index 0; `(150, 50)` → (col 1,row 0) index 1;
  `(550, 450)` → (col 5,row 4) index `4*10+5 == 45` (the center cell);
  `(950, 850)` → (col 9,row 8) index 89.
- **Then:** each returns the expected index, using the documented row-major
  formula `row*cols + col`. *(Pin the major-order so the editor and runtime agree
  with the codec's list order.)*

## TC-A-CELL-002 — cell boundaries are deterministic (no off-by-one at edges)

- **Proves:** AC-A2b (boundary correctness)
- **File:** `cell_for_local_test.dart`
- **Type:** unit
- **Given:** the same `1000×900` / `10×9` box.
- **When:** evaluating exactly on a vertical boundary `(100, 50)` and a
  horizontal boundary `(50, 100)`.
- **Then:** the rule is documented and consistent (e.g. a boundary belongs to the
  **higher** cell: `(100,50)` → col 1; `(50,100)` → row 1) — assert whichever the
  contract documents, and assert it's the **same** convention the editor uses.

## TC-A-CELL-003 — out-of-box taps clamp to the nearest edge cell (never throws / negative)

- **Proves:** AC-A2b (out-of-box clamp)
- **File:** `cell_for_local_test.dart`
- **Type:** unit
- **Given:** the `1000×900` / `10×9` box.
- **When:** `cellForLocal(-30, -30, ...)`, `(2000, 50, ...)`, `(50, 5000, ...)`,
  `(1000, 900, ...)` (the exact far corner).
- **Then:** indices clamp to `0`, `9` (top-right), `80` (bottom-left), and `89`
  (bottom-right) respectively; always in `[0, 89]`, never negative, never ≥ 90,
  never throws. *(A drift/jitter tap just outside the canvas must resolve to an
  edge cell, not crash.)*

## TC-A-CELL-004 — index reconciles with the codec list order (cellForLocal ↔ tapSingleActions[index])

- **Proves:** AC-A2b · AC-A2a (the hit index addresses the same slot the codec
  stores)
- **File:** `cell_for_local_test.dart`
- **Type:** unit
- **Given:** `ReaderControlsConfig.defaults`; the center cell index from
  `cellForLocal` at the box center.
- **When:** indexing `config.tapSingleActions[centerIndex]`.
- **Then:** it is `ReaderAction.toggleControls` (the default center mapping) —
  proving `cellForLocal`'s row-major index and the codec's list order are the
  **same** addressing (a mismatch here would silently mis-fire every cell).

## TC-A-CELL-005 — the grid spans the runtime tap box, IGNORING the reading margin [GAP]

- **Proves:** **AC-A2b** (coordinate-space gap: grid uses the full canvas box,
  not the margin-inset reading area)
- **File:** `cell_for_local_test.dart`
- **Type:** unit
- **Given:** the **tap box** the runtime uses (full canvas `Size`, derived
  without subtracting the reading horizontal margin) and a config with a known
  margin.
- **When:** `cellForLocal` at the box's left edge `(0, 450)`.
- **Then:** it resolves to col 0 (the leftmost cell), **not** offset by the
  reading margin — confirming the grid covers the full tap box. The contract that
  the **editor preview** uses this identical box is asserted at the widget level
  in TC-A-TAP-006.

## TC-A-TAP-001 — a single tap on a single-action cell fires INSTANTLY (no double-tap delay) [GAP]

- **Proves:** **AC-A2b** (double-tap delay applies ONLY to cells with a non-none
  double action; single-only cells fire on `onTapUp`)
- **File:** `reader_tap_zone_runtime_test.dart`
- **Type:** widget (real `ReaderScreen` route)
- **Given:** controls seeded so the center cell has single = `toggleControls`,
  double = `none` (the default).
- **When:** a **single** `tester.tap` on the center, then a single `pump()` (NO
  `pumpAndSettle` waiting out a double-tap timer).
- **Then:** the overlay toggles on the **first** tap immediately — the action did
  not wait for a ~300 ms double-tap timeout. *(Pre-fix, arming `onDoubleTap`
  globally would have delayed every single tap; this asserts the armed-only
  optimisation.)*

## TC-A-TAP-002 — a double-armed cell distinguishes single vs double action

- **Proves:** AC-A2b (single + double both reachable on an armed cell)
- **File:** `reader_tap_zone_runtime_test.dart`
- **Type:** widget
- **Given:** a cell configured single = `scrollDown`, double = `toggleDayNight`
  (double ≠ none → the cell arms `onDoubleTap`).
- **When:** (a) one tap (wait the double-tap window) → single fires; (b) two
  quick taps → double fires.
- **Then:** a lone tap (after the timeout) runs `scrollDown`; a quick
  double-tap runs `toggleDayNight` (day↔night flip) and **not** `scrollDown`.
  Only armed cells incur the timeout — corroborates TC-A-TAP-001.

## TC-A-TAP-003 — selection mode suppresses ALL tap actions [GAP]

- **Proves:** **AC-A2b** (selection mode suppresses taps — carried forward)
- **File:** `reader_tap_zone_runtime_test.dart`
- **Type:** widget
- **Given:** reader in `selectionMode == true` (entered via the overlay action).
- **When:** tap the center cell (whose action is `toggleControls`).
- **Then:** the overlay does **not** toggle and no zone action runs — taps are
  inert while selecting text (so taps don't fight the selection gesture).

## TC-A-TAP-004 — selection mode ALSO suppresses the edge handle [GAP]

- **Proves:** **AC-A2b** (the new edge-handle suppression in selection mode)
- **File:** `reader_tap_zone_runtime_test.dart`
- **Type:** widget
- **Given:** reader in `selectionMode == true`; the always-on edge handle exists.
- **When:** tap the top-center edge handle.
- **Then:** the overlay does **not** appear (the handle is suppressed in
  selection mode) — assert the overlay stays hidden. *(Exiting selection mode
  restores both the handle and taps — assert one round-trip.)*

## TC-A-TAP-005 — the edge handle reveals the overlay even with NO cell mapped to show-controls [GAP]

- **Proves:** **AC-A6** · G6 (the lock-out safety net, rendered unconditionally)
- **File:** `reader_tap_zone_runtime_test.dart`
- **Type:** widget
- **Given:** controls seeded with **every** tap cell `none` (no cell maps to
  `toggleControls`; `isAnyCellMappedToControls == false`), overlay hidden, NOT in
  selection mode.
- **When:** a body tap does nothing (assert overlay still hidden); **then** tap
  the top-center edge handle.
- **Then:** the overlay appears — the handle is rendered/active **regardless** of
  the predicate (it is NOT gated on `isAnyCellMappedToControls`). Confirms a
  user who unmaps every controls cell can never be trapped (the buggy-predicate
  scenario from TC-A-CFG-002).

## TC-A-TAP-006 — the editor preview uses the SAME tap box as runtime dispatch [GAP]

- **Proves:** **AC-A2b** (editor/runtime coordinate-space parity)
- **File:** `tap_zone_editor_test.dart`
- **Type:** widget
- **Given:** the tap-zone editor open over a known canvas size and a config with
  a non-zero reading margin.
- **When:** comparing the editor grid's painted cell rects against the runtime
  `cellForLocal` partition for the same `Size`.
- **Then:** the editor's 10×9 cell rects tile the **full** canvas box (same box
  `cellForLocal` partitions — margin ignored in both), so tapping a screen
  location in the editor toggles the **same** cell index the runtime would fire
  there. *(Single source: assert both derive from the same box `Size`, e.g. by
  checking the editor's top-left cell rect starts at `(0,0)` and the
  bottom-right ends at the canvas extent — no margin inset.)*

## TC-A-EDIT-001 — tapping cells toggles them into the selected zone (paint by tap-toggle)

- **Proves:** AC-A2a (the editor's core interaction)
- **File:** `tap_zone_editor_test.dart`
- **Type:** widget
- **Given:** the editor open; the default map (only center mapped).
- **When:** tap two empty cells to add them to the current zone, then tap one of
  them again (toggle off).
- **Then:** after the taps the editor's in-progress map shows the two cells
  added then one removed (the tapped-twice cell back to `none`); cells colour by
  zone membership. No drag-paint is required (tap-to-toggle only — v1).

## TC-A-EDIT-002 — the zone's Single-tap and Double-tap dropdowns assign actions; Done persists

- **Proves:** AC-A2a (dual-action assignment + global persist)
- **File:** `tap_zone_editor_test.dart`
- **Type:** widget (editor over a real `ReaderControlsStore` or a
  `MockReaderControlsStore` capturing `save`)
- **Given:** a zone selected with cells toggled on.
- **When:** pick `scrollDown` in the **Single tap** dropdown and `toggleDayNight`
  in the **Double tap** dropdown, tap **Done**.
- **Then:** `store.save(config)` is called once with those cells'
  `tapSingleActions[i] == scrollDown` and `tapDoubleActions[i] == toggleDayNight`
  for every cell in the zone; the dropdowns list **all 7** `ReaderAction`s
  (assert each option present).

## TC-A-EDIT-003 — "Reset to defaults" restores center = toggleControls and clears the rest

- **Proves:** AC-A2a (reset)
- **File:** `tap_zone_editor_test.dart`
- **Type:** widget
- **Given:** an editor with a heavily customised map.
- **When:** tap **Reset to defaults**, then **Done**.
- **Then:** the saved config equals `ReaderControlsConfig.defaults` (center
  single = `toggleControls`, every other cell single+double = `none`); a
  `confirmDestructive`-style guard is shown if the design specifies one (assert
  the confirm gate before the wipe if present).

---

# A4 — Brightness dim scrim (G4)

> Files under test: `reader_page.dart` Stack — a semi-transparent black
> `IgnorePointer` scrim painted **above the canvas, below the page badge and
> below the controls overlay** (Stack order: canvas → **scrim** → badge →
> selecting-bar → overlay), driven by `config.brightness` (1.0 invisible, lower
> darker; floor 0.15); `brightnessUp/Down` step + persist via the store; a
> brightness step reachable from the overlay (not only the settings sheet).
>
> **Contract:** opacity = `1.0 - brightness` (so brightness 1.0 → fully
> transparent, 0.15 → 85% black); the scrim never intercepts touches
> (`IgnorePointer`); the controls overlay and page badge render **above** it and
> stay readable at min brightness.

## TC-A-BRIGHT-001 — the scrim dims/undims live with `config.brightness`

- **Proves:** AC-A4 (live dim/undim)
- **File:** `reader_brightness_scrim_test.dart`
- **Type:** widget (real `ReaderScreen` route; controls store seeded)
- **Given:** reader open at `brightness = 1.0` (scrim transparent).
- **When:** push `brightness = 0.5` then `brightness = 0.15` through the controls
  `watch()` stream.
- **Then:** the scrim widget's effective opacity goes `0.0 → 0.5 → 0.85`
  (`1.0 - brightness`), read off the scrim's color alpha / `Opacity`. The page
  content is still present beneath it.

## TC-A-BRIGHT-002 — brightness never goes below 0.15 (floor enforced end-to-end)

- **Proves:** AC-A4 (the 0.15 floor — value object + step actions)
- **File:** `reader_brightness_scrim_test.dart`
- **Type:** widget
- **Given:** reader at `brightness = 0.2`.
- **When:** dispatch `brightnessDown` repeatedly (e.g. ×10).
- **Then:** brightness clamps at exactly `0.15` and stops (the store is saved
  with `0.15`, never lower); the scrim opacity never exceeds `0.85`. Dispatch
  `brightnessUp` ×many → clamps at `1.0` (scrim fully transparent).

## TC-A-BRIGHT-003 — z-order + IgnorePointer: scrim is below overlay/badge and never intercepts touches [GAP]

- **Proves:** **AC-A4** (the review-flagged z-order/readability gap)
- **File:** `reader_brightness_scrim_test.dart`
- **Type:** widget
- **Given:** reader at `brightness = 0.15` (max dim) with the overlay **visible**
  and the page badge showing (after a page change).
- **When:** inspecting the Stack order and tapping a control on the overlay.
- **Then:**
  - The scrim is wrapped in `IgnorePointer` (assert `find` of the scrim is inside
    an `IgnorePointer` whose `ignoring == true`).
  - In the Stack child order, the scrim's index is **less than** the badge's and
    the overlay's (scrim painted first/under) — assert via the Stack's children
    order or that the overlay/badge `Offstage`/paint above.
  - A tap on an overlay button (e.g. the back button) still **works** at
    brightness 0.15 (the scrim doesn't eat the touch and the button is readable
    above the dim) — assert the back action ran / overlay responded.
  - The page badge text remains findable/visible (`find.textContaining('p.')` or
    the badge key) at min brightness — it renders above the scrim.

## TC-A-BRIGHT-004 — a brightness step is reachable from the OVERLAY (not only the sheet) [GAP]

- **Proves:** AC-A4 (anti-lock-out: a dark screen is never a trap)
- **File:** `reader_brightness_scrim_test.dart` (or
  `reader_controls_overlay_test.dart`)
- **Type:** widget
- **Given:** reader at `brightness = 0.15`, overlay visible.
- **When:** tap the overlay's brightness-up control (or the `toggleDayNight` /
  brightness affordance the plan places on the overlay).
- **Then:** brightness increases (store saved higher) directly from the overlay
  — the user can un-dim without first finding the settings sheet. *(Combined with
  the always-on edge handle from A6, this closes the brightness-lock-out risk
  R-A3.)*

## TC-A-BRIGHT-005 — brightness persists across reader re-open

- **Proves:** AC-A4 (persistence)
- **File:** `reader_brightness_scrim_test.dart`
- **Type:** widget+db (real store over `newTestDatabase()`)
- **Given:** reader open; set `brightness = 0.3` via a dispatch + store save.
- **When:** pop the reader, re-open it (re-read the controls store).
- **Then:** the scrim re-mounts at opacity `0.7` (brightness 0.3 persisted) — the
  dim level survived the round-trip via `ReaderControlsStore`.

---

# A5 — Single top bar (G5)

> Files under test: `reader_controls_overlay.dart` (`_BottomBar` **removed**; the
> single `_TopBar` now carries back · title · day/night · **TOC** · settings,
> overflow ⋮ on narrow widths; the serif/sans **family-flash label**
> re-homed off the deleted bar). `reader_page.dart` Stack no longer mounts a
> bottom bar.
>
> **Contract:** exactly one control bar (top); TOC is **on the bar** and is the
> only path to the TOC (not in the sheet); the `familyLabelVisible` flash label
> still renders and still flashes, now anchored to the top bar / a canvas toast;
> all former bottom-bar capabilities (font ±, family, orientation) remain via the
> settings sheet.

## TC-A-BAR-001 — exactly one control bar; NO bottom bar [GAP]

- **Proves:** **AC-A5** (single top bar)
- **File:** `reader_controls_overlay_test.dart` (edit — drop the `_BottomBar`
  expectations)
- **Type:** widget
- **Given:** the overlay pumped over a real cubit (existing `pumpOverlay`).
- **When:** inspecting the overlay tree.
- **Then:** the former `_BottomBar` (its key/type) is **absent**
  (`findsNothing`); a single top bar is present. *(Update any existing
  TC-R6-OVL that asserted a bottom bar.)*

## TC-A-BAR-002 — back · day/night · TOC · settings all present and reachable on the top bar

- **Proves:** AC-A5 (no capability lost; all on one bar)
- **File:** `reader_controls_overlay_test.dart`
- **Type:** widget
- **Given:** overlay visible.
- **When:** searching for each action by key:
  `Key('reader_back')`, `Key('reader_action_daynight')`,
  `Key('reader_action_toc')`, `Key('reader_action_settings')`.
- **Then:** each is `findsOneWidget` on the top bar; tapping day/night flips the
  palette; tapping settings opens the sheet; tapping back triggers the
  exit/pop path (cross-ref `reader_pop_scope_test.dart` — must still commit+pop).

## TC-A-BAR-003 — TOC is on the bar and is the ONLY path (not in the settings sheet) [GAP]

- **Proves:** **AC-A5** (TOC re-homed to the bar; non-negotiable)
- **File:** `reader_controls_overlay_test.dart` + a sheet cross-check in
  `reading_settings_sheet_test.dart`
- **Type:** widget
- **Given:** overlay visible and, separately, the settings sheet open.
- **When:** tap `Key('reader_action_toc')` on the bar; and inspect the sheet.
- **Then:** the TOC sheet/panel opens from the bar action (and jumps on entry tap
  — cross-ref the existing TOC jump behaviour); the settings sheet contains **no**
  TOC entry (TOC lives only on the bar). Confirms the only TOC path survived the
  bottom-bar removal.

## TC-A-BAR-004 — the serif/sans family-flash label is re-homed and STILL flashes [GAP]

- **Proves:** **AC-A5** (re-homed family-flash label still works)
- **File:** `reader_controls_overlay_test.dart`
- **Type:** widget (fake-async for the flash timer)
- **Given:** the overlay with `familyLabelVisible` driven by a family switch.
- **When:** toggle the font family (the former bottom-bar serif/sans action, now
  on the bar or in the sheet) so `familyLabelVisible` becomes true; `pump()`;
  then `pump(flashDuration)`.
- **Then:** the family label appears (its key/text, e.g. "Serif"/"Sans") **not**
  inside any bottom bar (the bottom bar is gone) — it renders in its new home
  (top bar or a transient canvas toast) and **auto-hides** after the flash
  duration (opacity/visibility back to hidden). Confirms the label wasn't lost
  with `_BottomBar`.

## TC-A-BAR-005 — narrow width: overflow (⋮) hosts the spill-over actions without dropping any

- **Proves:** AC-A5 (responsive overflow — no capability lost on narrow screens)
- **File:** `reader_controls_overlay_test.dart`
- **Type:** widget (pump at a narrow `MediaQuery` width)
- **Given:** the overlay at a deliberately narrow width.
- **When:** the bar can't fit all actions inline.
- **Then:** an overflow (⋮) menu appears and, opened, exposes the actions that
  didn't fit (TOC/day-night/settings still reachable — none silently dropped).

---

# Backup / schema-coverage (AC-NF)

> Files under test: `core/backup/snapshot.dart` (generic — auto-includes the new
> `reader_controls` table), `features/backup/data/backup_service.dart`
> (export/import). No denylist entry for `reader_controls` (control prefs ARE
> worth restoring, unlike device-local reminders).

## TC-A-BACKUP-001 — export→import round-trips a NON-default `ReaderControls` row [GAP]

- **Proves:** **AC-NF** (backup fidelity for the new table)
- **File:** `backup_service_controls_test.dart`
- **Type:** db + backup (real `BackupService` over `newTestDatabase()` +
  `BookFileStore` over a temp dir — follow `backup_service_v3_test.dart` /
  `fb2_golden_flow_test.dart` step 8 wiring)
- **Given:** a DB seeded (via the store/DAO) with a **non-default**
  `reader_controls` row (e.g. `brightness = 0.4`, `volumeKeysEnabled = false`,
  `volumeUpAction = brightnessUp`, a customised tap map with several non-`none`
  cells).
- **When:** `service.exportToBytes()` → wipe → `service.importFromBytes(zip)`.
- **Then:** the restored `reader_controls` row equals the seeded one exactly
  (brightness, volume flags/actions, both 90-token maps decode identically).
  Reminders' denylist exclusion is **not** mimicked here — controls **are**
  restored. *(Generic snapshot ⇒ no backup-code change needed.)*

## TC-A-BACKUP-002 — a single-row table restores to exactly one row (no duplicate from lazy-init)

- **Proves:** AC-NF (import + lazy-default don't double-insert)
- **File:** `backup_service_controls_test.dart`
- **Type:** db + backup
- **Given:** export from a DB whose `reader_controls` already has its row.
- **When:** import into a fresh DB; **then** the store reads (which would lazily
  init if no row).
- **Then:** `COUNT(*) FROM reader_controls == 1` after import; the subsequent
  store read does **not** add a second row (the restored row pre-exists). Pins
  the single-row guarantee across the backup path.

## TC-A-SNAP-004 — schema-coverage guard stays green: `reader_controls` auto-included, NO denylist [GAP]

- **Proves:** **AC-NF** (TC-R8-SNAP-004 keeps passing with the new table)
- **File:** `test/core/backup/snapshot_test.dart` (confirm — the existing guard
  iterates `db.allTables` against the denylist)
- **Type:** unit+db
- **Given:** the real `AppDatabase` at schemaVersion 5 (includes
  `reader_controls`).
- **When:** running the existing TC-R8-SNAP-004 assertion (every live column of
  every `db.allTables` table is either snapshotted or on the denylist).
- **Then:** it passes with **no** new denylist entry — every `reader_controls`
  column flows through the generic snapshot automatically. *(If a column were
  silently dropped this fails — exactly the guard we want for the new table.)*

---

# Grep / single-source gates (AC-NF · ADR-A1)

## TC-A-GREP-001 — exactly ONE `ReaderAction` dispatch switch (single home) [GAP]

- **Proves:** **AC-NF** · ADR-A1 (mirror the AC-NF5 single-definition greps —
  TC-R9-GREP-001/002)
- **File:** `test/core/reader_controls_dispatch_grep_test.dart` (new; follow the
  `ac_nf5_grep_test.dart` source-reading pattern)
- **Type:** grep
- **Given:** all `.dart` files under `lib/` (excluding `*.g.dart`).
- **When:** counting files containing the `ReaderAction` dispatch switch — the
  `switch (action)` / `switch (<ReaderAction>)` over every case — and the
  `scrollByViewport(` helper definition.
- **Then:** the dispatch `switch` over `ReaderAction` appears in **exactly one**
  file, and that file is
  `lib/features/reader/presentation/reader_action_dispatcher.dart`; the
  `scrollByViewport` scroll primitive is **defined once** (same file). No second
  copy of the action-routing switch exists in `reader_page.dart` or the cubit.
  *(Volume keys, tap dispatch, and the editor must all route through the one
  dispatcher — no behaviour drift.)*

## TC-A-GREP-002 — cubit/page reference the `ReaderControlsStore` INTERFACE only

- **Proves:** AC-NF · ADR-A2 (interface seam — no concrete store import leaks)
- **File:** `test/core/reader_controls_dispatch_grep_test.dart`
- **Type:** grep
- **Given:** `reader_cubit.dart`, `reader_page.dart`,
  `reader_action_dispatcher.dart`.
- **When:** scanning imports.
- **Then:** none imports `reader_controls_store_impl.dart`; they reference only
  `ReaderControlsStore`. (Cross-ref TC-A-STORE-004 — one of these two is the
  canonical home; the other may delegate.)

---

# Regression hard gates (AC-NF — publish-blocker)

> Epic A must add **no** regression to restore / jump / exit-commit. These are
> existing suites that MUST be re-run and stay green; they are cited verbatim as
> the AC-NF gate.

## TC-A-REG-001 — restore / jump / confirmed-monotonic suite stays green

- **Proves:** **AC-NF** (no regression to restore/jump)
- **File:** `test/features/reader/presentation/reader_offset_mapping_test.dart`
  (existing — re-run, no edit expected)
- **Type:** widget (regression)
- **Given:** Epic A landed (volume keys, tap dispatch, brightness, single bar).
- **When:** running the full `reader_offset_mapping` suite (TC-NAV-CORRUPT-*,
  TC-NAV-JUMP-*, TC-NAV-RESTORE-*).
- **Then:** all green. Specifically (per the 2026-06-11 OVERRIDE): a **volume/tap
  `scrollUp/Down`** is a **contiguous scroll that confirms only via the normal
  dwell model (not suppressed)** — it does NOT set the `_programmaticJump` guard
  and is NOT a TOC-style jump. It does not advance `confirmedOffset`
  **immediately** (no dwell), but reading via it CAN confirm after the dwell floor
  exactly like a finger-fling. Only discontinuous TOC / go-to jumps keep the
  `_programmaticJump` guard (unchanged); the top-visible-item rule is unchanged;
  replacing the bare canvas-tap `toggleOverlay` with the tap dispatch did not
  change the restore/jump confirmed semantics.

## TC-A-REG-002 — exit-commit / system-back PopScope suite stays green

- **Proves:** **AC-NF** (no regression to exit-commit; the single-top-bar back
  still commits+pops)
- **File:** `test/features/reader/presentation/reader_pop_scope_test.dart`
  (existing — re-run, no edit expected)
- **Type:** widget (regression)
- **Given:** Epic A landed (the back button now lives on the single top bar; the
  brightness scrim and edge handle are in the Stack).
- **When:** running the full PopScope suite (C-2 system-back commit, throwing
  write, race, selection-mode back branch).
- **Then:** all green — `updateCurrentPage` still runs exactly once on the
  commit path, the bookmark still flushes, and the scrim/handle/edge widgets do
  **not** intercept the system back or the bar's back button. Brightness/volume/
  tap add **no** new commit.

## TC-A-REG-003 — single-clamp / single-recompute greps stay green (no new math)

- **Proves:** **AC-NF** (Epic A adds no progress math — AC-NF5 intact)
- **File:** `test/core/progress/ac_nf5_grep_test.dart` (TC-R9-GREP-001/002,
  existing — re-run)
- **Type:** grep (regression)
- **Given:** Epic A landed.
- **When:** running the AC-NF5 grep suite.
- **Then:** still exactly one `max(0,` clamp and one `recomputeBook` walk —
  `ReaderActionDispatcher`'s `scrollByViewport` and the brightness/volume paths
  introduce **no** page-delta or recompute math.

## Gate G-A1 (AC-NF) — analyze + format + full suite green

- **Type:** CI gate (not a test)
- **Procedure:** `fvm flutter analyze` → **0 issues**; `dart format
  --set-exit-if-changed .` → idempotent; `fvm flutter test` → **all green** (the
  existing 709 + the new Epic-A TCs; the **edited** `reader_controls_overlay_test`
  must compile and pass).

## Gate G-A2 (AC-NF) — `pubspec.lock` pin guard (if any new dep)

- **Type:** Eng gate (not a test)
- **Procedure:** Epic A adds **no native plugin** (brightness is a Dart scrim;
  volume keys are pure `HardwareKeyboard`/`Focus`). If a dep is nonetheless
  added, assert the `analyzer` / `test` / `test_api` / `drift` / `drift_dev`
  version lines in `pubspec.lock` are **UNCHANGED** (the analyzer-7 pin holds).
  The native `dispatchKeyEvent` fallback (TODO-A3) is Kotlin in `MainActivity`,
  **not** a pub dep — no lock change.

---

# AC → TC coverage matrix (every AC mapped)

| AC | TCs |
|----|-----|
| **AC-A1** (volume ± mapped action, no system-volume change, master off, default up=scroll-up/down=scroll-down) | TC-A-VOL-001/002/003/006 · TC-A-DISP-001 · TC-A-VOL-DEVICE (device HUD gate) |
| **AC-A1b** (volume keys survive selection enter/exit + sheet open/close — focus restored) | TC-A-VOL-004 · TC-A-VOL-005 |
| **AC-A2a** (editor: tap cells into zones; single+double map; persisted globally; reset → center=show-controls) | TC-A-ENUM-002 · TC-A-CFG-001/002 · TC-A-CODEC-001/002/003/004/005 · TC-A-DAO-001/002/003 · TC-A-MIG-001/002 · TC-A-STORE-001/002/003/004 · TC-A-CELL-004 · TC-A-EDIT-001/002/003 |
| **AC-A2b** (single/double tap runs its action; double-tap delay ONLY on non-none double cells; selection suppresses taps AND edge handle) | TC-A-CELL-001/002/003/004/005 · TC-A-TAP-001/002/003/004/006 · TC-A-DISP-001/002 |
| **AC-A4** (brightness step dims/undims live; persists; never <0.15; never intercepts touches; controls/badge readable at min — scrim below overlay) | TC-A-CFG-003 · TC-A-BRIGHT-001/002/003/004/005 · TC-A-DISP-001 · TC-A-VOL-DEVICE (night look) |
| **AC-A5** (one top bar; no bottom bar; back/TOC/day-night/settings reachable; TOC the only path; serif/sans flash re-homed + still flashes; former bottom-bar caps via the sheet) | TC-A-BAR-001/002/003/004/005 |
| **AC-A6** (always-on edge handle reveals overlay even with no cell mapped to show-controls) | TC-A-TAP-005 · TC-A-CFG-002 (predicate) · TC-A-TAP-004 (selection-mode suppression boundary) |
| **AC-NF** (analyze 0 · format idempotent · suite green · schema-coverage guard green · store-interface grep green · one-dispatch grep · NO regression to restore/jump/exit-commit) | Gate G-A1 · Gate G-A2 · TC-A-SNAP-004 · TC-A-BACKUP-001/002 · TC-A-GREP-001/002 · TC-A-STORE-004 · TC-A-REG-001/002/003 · TC-A-DISP-003 |
| **A0** (enum shape, no autoscroll slot — ADR-A6) | TC-A-ENUM-001/003 |
| **A0b** (table + DAO + DI; lazy default is the store's, not the migration's) | TC-A-DAO-001/002/003 · TC-A-MIG-001/002 · TC-A-STORE-001/002 |
| **A0c** (dispatcher: one switch, one scroll primitive) | TC-A-DISP-001/002/003 · TC-A-GREP-001 |

### Review-flagged gap → TC (explicit traceability)

| Review gap | TC(s) |
|---|---|
| Volume keys survive selection enter/exit + sheet open/close (focus restored) | TC-A-VOL-004 · TC-A-VOL-005 |
| Double-tap delay ONLY on cells with a non-none double action; single-only fire instantly | TC-A-TAP-001 · TC-A-TAP-002 |
| Selection mode suppresses BOTH tap actions AND the edge handle | TC-A-TAP-003 · TC-A-TAP-004 |
| Brightness scrim z-order: overlay+badge readable at 0.15; scrim never intercepts touches | TC-A-BRIGHT-003 (+ TC-A-BRIGHT-004 overlay-reachable) |
| `cellForLocal` pure over grid+edges+out-of-box clamp; grid spans the runtime tap box (ignores margin); editor preview uses the same box | TC-A-CELL-001/002/003/005 · TC-A-TAP-006 |
| Codec round-trips every token; wrong-length/malformed → default; grid-dim self-describe → stale map resets | TC-A-CODEC-001/002/003/004/005 |
| Single top bar renders all actions, TOC present (only path), family-flash re-homed + still flashes, NO bottom bar | TC-A-BAR-001/002/003/004/005 |
| Backup round-trips a non-default `ReaderControls` row; TC-R8-SNAP-004 stays green (new table auto-included, no denylist) | TC-A-BACKUP-001 · TC-A-SNAP-004 |
| v4→v5 migration creates the table + lazy-default row (store-side) | TC-A-MIG-001/002 · TC-A-STORE-001 |
| HARD regression gate: no regression to restore/jump/exit-commit | TC-A-REG-001 (offset-mapping) · TC-A-REG-002 (pop-scope) · TC-A-REG-003 (AC-NF5 grep) |
| Grep: one `ReaderAction` dispatch switch (mirror AC-NF5 single-definition) | TC-A-GREP-001 |

---

# Test placement rationale

- **Pure foundation** (`ReaderAction` / config / codec / `cellForLocal`) →
  `test/features/reader/domain/` — plain `test(...)`, no widget pump (mirrors
  `synthetic_pages_test.dart` purity).
- **Table / DAO / migration** → `test/core/database/` (next to
  `reader_settings_dao_test.dart` + `app_database_migration_test.dart`).
- **Store (lazy default)** → `test/features/reader/data/` (home of the
  reader-settings store/codec tests).
- **Dispatcher / volume / tap-runtime / scrim / overlay** →
  `test/features/reader/presentation/` (+ `widgets/`) — route-level widget tests
  driving the real `ReaderScreen` (`reader_pop_scope_test.dart` pattern).
- **Editor** → `test/features/reader/presentation/widgets/` (focused widget).
- **Backup round-trip** → `test/features/backup/data/` + the schema-coverage
  confirm in `test/core/backup/snapshot_test.dart`.
- **Greps** → `test/core/` (epic-level ship gate, like `ac_nf5_grep_test.dart`).
- **Device gates** (volume HUD, night brightness look) → `integration_test/`
  (excluded from headless `flutter test`).
