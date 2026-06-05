---
name: test-specs
status: spec
created: 2026-06-05
parent: fb2-reader-feature
type: test-specification
mode: test-first
author: testing-agent
---

# FB2 Reader + Library — Test Specifications (Test-First / Contracts)

> **What this is:** the complete, implementation-ready **test contract** for the FB2 Reader + Library
> epic (schema v3 / backup v3). These are SPECIFICATIONS (Given/When/Then + stable TC IDs + fixtures +
> mocking strategy + coverage targets), **not** test code. Actual `.dart` test files are authored during
> `/implement` by the owning agent (pure-core unit specs FIRST — TDD — before the engine code; DAO/repo
> and bloc specs before/with their owning code per the build order r1→r9).
>
> **These TCs are the acceptance contract.** Implementing agents write code to make them pass. They do
> **not** weaken or delete a TC; if a TC looks wrong, escalate to the Architect, who decides whether to
> amend the AC and re-run this spec.
>
> Toolchain: **FVM Flutter 3.35.7 / Dart 3.9.2**. All commands are `fvm flutter test` / `fvm flutter
> analyze` / `fvm dart format`. Existing testing stack reused: `flutter_test`, `bloc_test`, `mocktail`,
> in-memory Drift (`NativeDatabase.memory()`), `test/e2e/` headless golden flow, device `integration_test/`.

---

## 0. Authoritative decisions this spec is built on (locked — do NOT contradict)

The parent plan's **RESOLVED block + Eng Review (C1–C9)** override any stale wording in the subplan stubs.
This spec encodes the locked decisions:

| # | Locked decision | Source | Drives |
|---|---|---|---|
| L1 | **Peek-prevention IN the MVP**: dwell-floor **AND** the conditional on-exit Save/Keep dialog. AC-R12 + AC-R14 are MVP. | RESOLVED D-A | sp-r7 |
| L2 | **FB2-only**: manual book/page entry removed (AC-R6). `BookDao.insertBookWithId` retained **for import only** (C8). | RESOLVED D-B / C8 | sp-r1, sp-r5 |
| L3 | **Fully-generic, schema-driven backup snapshot** (ADR-8/D-D) zipped with FB2 files; derived progress recomputed on import; reminders excluded; newer version rejected; **+ schema-coverage guard test**. | RESOLVED D-D / C1 | sp-r8 |
| L4 | **UUID identity + id-generator seam wired into `AppDatabase`'s constructor** (migration runs before DI); v2→v3 additive; legacy v2 books kept (read-only, fully preserved). | C2 / AC-R17 | sp-r1 |
| L5 | Synthetic **char-based** pages (`pageSize ≈ 1500`); **monotonic up-only** progress; **bookmark (char offset) decoupled** from confirmed progress. | ADR-2/3/4 | sp-r2, sp-r7 |
| L6 | **"Finished" = furthest confirmed char offset reaches `totalChars`** (do not rely on floor/ceil coinciding at the tail). Reader commits stay in `[startPage, totalPages]`; clamp untouched (AC-NF5). | C3 | sp-r7 |
| L7 | Reading position stored as **CHAR OFFSETS** on `Books`: `bookmarkOffset INT` + `confirmedOffset INT` (device-independent; a `pageSize` tune won't invalidate saved positions). | C4 | sp-r1, sp-r7 |
| L8 | `ReaderSettings` = a **table keyed by nullable `bookId`** (null row = global default; per-book row overrides). NOT a KV blob. | C5 | sp-r1, sp-r6 |
| L9 | **DRY recompute**: extract `ProgressEngine.recomputeBook(...)` (pure) from `backup_service.dart:197`; called by both the v2 service and the v3 import (one math home, AC-NF5). | C6 | sp-r7, sp-r8 |
| L10 | **Parse in an isolate** with timeout + error state; `Fb2Document` is a plain transferable structure; **FB2 images decoded lazily** with `cacheWidth` caps (the real OOM risk). | C7 / AC-PERF | sp-r6 |
| L11 | **3 shelves** from a single `watchAllBooks()` split in the cubit (the established `HabitsCubit` pattern), not three DB watch queries. | C9 / AC-R4 | sp-r5 |
| L12 | **`BookRepository` interface frozen in sp-r1**; `test/helpers/mocks.dart` updated **once**; r3/r5/r7 build on the stable contract. | C8 | sp-r1 |

**Baseline:** clean tree at `6526057` — **schema v2 / backup v2** (Books + ReadingEntries + Habits;
per-book reminders). This epic lands as **schema v3 / backup v3**.

### CEO/Eng-added ACs this spec must cover (named, ship gates)

| AC name | Criterion | Covered in |
|---|---|---|
| **AC-PERF** | p95 frame < 16 ms on a ≥2 MB / ≥10-image fixture; bounded memory (lazy image decode). **Ship gate.** | sp-r6, sp-r9 |
| **AC-PARSE-ROBUST** | No crash / no raw-XML leak on malformed/odd-encoding; corpus of ≥5 real-ish files; content never dropped. | sp-r2, sp-r9 |
| **AC-IMPORT-INTENT** | Android `.fb2` intent-filter import + helpful empty-state guidance. | sp-r5, sp-r9 |
| **AC-CONTENT-LEGIBLE** | Deferred constructs (footnotes/tables/verse) degrade legibly, never dropped, never raw XML. | sp-r2, sp-r6 |
| **AC-MIGRATE-COMPAT** | Legacy v2 books stay **fully trackable** (preserved + read-only, drive stats). | sp-r1 |
| **AC-BACKUP-CRASHSAFE** | Interrupted import leaves the prior library intact (DB-txn + temp-dir swap + crash-window reconcile). | sp-r8 |
| **AC-NF1** | `fvm flutter analyze` = 0 issues; tests green; `dart format` idempotent; **single clamp** home (AC-NF5). | sp-r9 |

Health score must land **≥ 96/100** (explicit ship gate in sp-r9).

---

## 1. Test Strategy, Determinism, Layout

### 1.1 Layer → test type → tool (extends the v1/v2 pyramid)

| Layer | What (new this epic) | Tool | Mocking strategy |
|---|---|---|---|
| **Pure unit** | `Fb2Parser`, `SyntheticPages`, `Fb2Metadata`, `ReadingTracker`, `ProgressEngine.recomputeBook`, id-generator | `flutter_test` (`test`) | none — pure; **injected clock / injected `newId`** |
| **DAO / repo (real DB)** | v3 migration, `Books` new cols, `ReaderSettings` table, `BookFileStore`, `BookRepositoryImpl.importBook` / `resetReadingProgress`, backup v3 snapshot/restore | `flutter_test` + **in-memory Drift** + temp dirs | **no mocks** — real DB + real files; inject a throwing collaborator only for rollback/crash-window tests |
| **Bloc** | `BookshelfCubit` (3-shelf split), `ImportCubit`, `ReaderCubit`, exit-commit flow cubit | `bloc_test` + `mocktail` | **mock repositories / stores**; fake clock; controllable `StreamController` |
| **Widget** | cover-card, 3-shelf scaffold, reader node widgets, controls overlay, missing-metadata prompt, save/keep + reset dialogs, empty states | `flutter_test` + `pumpApp` | mock cubits or seed real cubits with fakes |
| **E2E (headless)** | `test/e2e/fb2_golden_flow_test.dart` — import→read→track→backup round-trip | `flutter_test` + real Drift + temp dirs + **injected clock + synthetic scroll/dwell events** | none — real app graph, deterministic seams |
| **Integration (device)** | `integration_test/reader_test.dart` — real isolate-parse + real scroll on a multi-MB fixture | `integration_test` | none — real device/emulator |

### 1.2 Mocking & seam rules (precise)

- **Pure cores take seams, never `now()`/`uuid()` directly.** `ReadingTracker` takes a **fake clock**
  (`DateTime Function()` or injected dwell ms per event). The id-generator is `String Function() newId`,
  seeded in `locator.dart`, **and wired into `AppDatabase`'s constructor** so the v2→v3 migration backfill
  can mint UUIDs *before* `getIt` exists (C2/L4). Tests pass a **deterministic sequence generator**
  (`uuid-0001`, `uuid-0002`, …) so backfilled ids are assertable.
- **DAO/migration/file tests → real in-memory Drift + real temp dirs.** The v3 migration test uses a
  **frozen v2 schema fixture** `test/helpers/v2_schema.dart` (mirrors `v1_schema.dart`) built with the raw
  `sqlite3` API and stamped `PRAGMA user_version = 2`, so a fresh `AppDatabase` (v3) re-opening the file
  runs `onUpgrade(from: 2, to: 3)`.
- **Backup file+DB atomicity tests** wrap the real DB + a real temp `books/` dir and inject a failure at a
  **specific step** (after extract / mid DB-txn / between DB-commit and dir-swap) to prove the crash window
  reconciles. Prefer forcing the throw inside the flow over mocking Drift/file internals.
- **`registerFallbackValue`** in `setUpAll` for any custom types passed to `any()` (e.g. `Book`,
  `ReaderSettings`, `Fb2Document`, `ReadingEvent`).

### 1.3 Determinism rules (mandatory for every TC)

1. Fixed clock anchor: **`2026-06-05` (Friday)**, time `09:00` local unless a TC says otherwise.
2. Deterministic `newId` sequence — no random UUIDs under test.
3. No real wall-clock, no real `DateTime.now()` in production paths under test.
4. File I/O only against `Directory.systemTemp.createTemp(...)`; `tearDown` deletes recursively.
5. Parser/tracker are **pure** — same input ⇒ byte-identical output across runs/devices (AC-R10).
6. Each test fully independent; fresh DB / fresh cubit / fresh temp dir in `setUp`.

### 1.4 Coverage targets

| Target | Threshold | Enforced by |
|---|---|---|
| `lib/core/fb2/fb2_parser.dart` | **≥ 95 %** line | `fvm flutter test --coverage` + lcov gate |
| `lib/core/fb2/synthetic_pages.dart` | **100 %** line | same |
| `lib/core/fb2/fb2_metadata.dart` | **≥ 95 %** line | same |
| `lib/core/reader/reading_tracker.dart` | **100 %** line/branch | same |
| `lib/core/progress/progress_engine.dart` (incl. `recomputeBook`) | **≥ 90 %** (preserved) | same |
| All new cubits | every public transition covered | review of TC list |
| Backup v3 snapshot/restore | happy + every named failure path | review |
| Single clamp + single recompute | grep shows exactly ONE `max(0,` day-delta **and** one `recomputeBook` caller-set | AC-NF5 / TC-R9-GREP-* |

### 1.5 New test files (mirror `lib/`, per project convention)

```
test/
  core/
    database/
      app_database_migration_test.dart   # EXTEND: add v2→v3 group (TC-R1-MIG-*)
      reader_settings_dao_test.dart       # TC-R1-RS-*
      books_v3_columns_test.dart          # TC-R1-COL-*
    fb2/
      fb2_parser_test.dart                # TC-R2-PARSE-*
      synthetic_pages_test.dart           # TC-R2-PAGE-*
      fb2_metadata_test.dart              # TC-R2-META-*
    reader/
      reading_tracker_test.dart           # TC-R7-TRACK-*
    progress/
      recompute_book_test.dart            # TC-R7-RECMP-* (ProgressEngine.recomputeBook)
    backup/
      snapshot_test.dart                  # TC-R8-SNAP-* (generic schema dump + denylist)
      backup_archive_test.dart            # TC-R8-ZIP-*  (zip read/write, zip-slip)
  features/
    books/
      data/
        book_file_store_test.dart         # TC-R3-FILE-*
        book_repository_import_test.dart   # TC-R3-IMPORT-*
        book_repository_reset_test.dart    # TC-R7-RESET-*
        no_manual_surface_test.dart        # TC-R1-NOMAN-* / TC-R5-NOMAN-* (grep)
      presentation/cubit/
        bookshelf_cubit_test.dart          # TC-R5-SHELF-*
        import_cubit_test.dart             # TC-R5-IMP-*
      presentation/widgets/
        cover_card_test.dart               # TC-R5-WID-*
        missing_metadata_prompt_test.dart  # TC-R5-WID-META-*
    reader/
      presentation/cubit/
        reader_cubit_test.dart             # TC-R6-CUBIT-* / TC-R7-EXIT-*
      presentation/widgets/
        reader_node_widgets_test.dart      # TC-R6-NODE-*
        controls_overlay_test.dart         # TC-R6-OVL-*
        save_keep_dialog_test.dart         # TC-R7-DLG-*
        reset_progress_dialog_test.dart    # TC-R7-DLG-RESET-*
    backup/
      data/
        backup_service_v3_test.dart        # TC-R8-SVC-*
  helpers/
    v2_schema.dart                         # NEW frozen v2 DDL fixture (mirror of v1_schema.dart)
    fb2_fixtures.dart                       # NEW: sample FB2 builders + corpus loader
    fake_id_generator.dart                  # NEW: deterministic newId sequence
    reader_event_harness.dart               # NEW: synthetic (page,dwellMs,isJump) event feeder
  fixtures/
    fb2/                                    # NEW corpus (see sp-r9 fixtures list)
test/e2e/
  fb2_golden_flow_test.dart                # TC-R9-E2E-001 (headless golden flow)
integration_test/
  reader_test.dart                          # TC-R9-INT-001 (device isolate-parse + scroll)
```

### 1.6 Canonical fixtures (realistic — no `foo`/`bar`)

Defined in `test/helpers/fb2_fixtures.dart`:

```
fb2WarAndPeace   : title "War and Peace", author "Leo Tolstoy", series "—",
                   multi-section, has <coverpage> binary, UTF-8, ~5 MB (the perf/large fixture)
fb2Metamorphosis : title "The Metamorphosis", author "Franz Kafka", single section, NO cover
fb2NoMetadata    : valid body, <description> missing book-title + author (drives the prompt)
fb2NonUtf8       : windows-1251 encoded (legacy Cyrillic) — odd-encoding robustness
fb2Malformed     : truncated mid-<section> / unclosed tag — fatal parse → Fb2ParseException
fb2ImageHeavy    : ≥10 inline <image>/<binary> entries (OOM/lazy-decode fixture)
fb2WithFootnote  : a <body name="notes"> + a footnote marker (degrade-legibly fixture)
ANCHOR_TODAY     : 2026-06-05 (Friday)   // default injected "today"
PAGE_SIZE        : 1500                  // synthetic-page char unit (named constant)
ID_SEQ           : uuid-0001, uuid-0002, … // deterministic newId() under test
```

The corpus directory `test/fixtures/fb2/` holds the **≥5 real-ish files** (sp-r9 list) loaded by the
parser-robustness corpus test and the E2E/device flows.

---

## 2. Subplan Specs

> Each unit covers **happy + failure** paths. TC IDs are stable and map to the AC(s) in §3.

---

### sp-r1 — Data layer / schema v3 (migration, UUID + id-seam, reading-settings, FB2-only)

**Files under test:** `core/database/tables.dart`, `app_database.dart` (schemaVersion 3 + onUpgrade
from<3), `core/database/daos/book_dao.dart`, `core/database/daos/reader_settings_dao.dart`, the
id-generator wrapper + seam, `core/di/locator.dart`. **Harness:** in-memory Drift + the new frozen
**`test/helpers/v2_schema.dart`** fixture + `fake_id_generator.dart`.

#### 2.1.1 v2→v3 migration via a frozen v2 fixture — `app_database_migration_test.dart` (new group)

Pattern mirrors the existing v1→v2 group: build a v2 file via `buildV2DatabaseFile(...)` (raw `sqlite3`,
stamped `user_version = 2`), seed legacy rows, then construct the real **v3** `AppDatabase` on the SAME
file with an **injected deterministic `newId`** so backfilled UUIDs are assertable, and force-open to run
`onUpgrade(from: 2, to: 3)`.

| TC ID | Given (v2 fixture) | When | Then (expected) | AC |
|---|---|---|---|---|
| **TC-R1-MIG-001** | v2 file, 1 legacy book + 2 entries | open as v3 | `schemaVersion == 3`; legacy book row **intact** (title/author/totalPages/startPage/currentPage/finishedAt/reminder cols all preserved) | AC-R17 / AC-MIGRATE-COMPAT |
| **TC-R1-MIG-002 (uuid backfill non-null)** | v2 book has no `uuid` col | open as v3 | book's `uuid` is **non-null**, equals the injected `uuid-0001`; `ReadingEntries.uuid` backfilled non-null too | AC-R17 |
| **TC-R1-MIG-003 (uuid unique index)** | v2 file, 3 legacy books | open as v3 | each book gets a distinct uuid (`uuid-0001..0003`); a raw INSERT of a **duplicate** uuid **throws** (UNIQUE index active) | AC-R17 |
| **TC-R1-MIG-004 (new cols created)** | v2 book | open as v3 | new `Books` cols exist & default sanely: `format == 'fb2'`(legacy default documented), `filePath`/`fileHash` nullable null, `totalChars` null/0, `seriesName`/`seriesIndex` null, `bookmarkOffset == 0`, `confirmedOffset == 0` | AC-R17 / C4 |
| **TC-R1-MIG-005 (ReaderSettings table created)** | v2 file | open as v3 | `reader_settings` table exists & is queryable & empty; a global-default row can be inserted/read | AC-R8 / C5 |
| **TC-R1-MIG-006 (FK pragma after upgrade)** | v2 file | open as v3 | `PRAGMA foreign_keys` is **ON** post-upgrade (cascade preserved) | AC-R17 |
| **TC-R1-MIG-007 (additive / non-destructive)** | v2 file, 2 books + entries + 1 habit | open as v3 | **no rows lost or duplicated**; habit row intact; entry `pagesRead` unchanged (no recompute on migrate) | AC-R17 |
| **TC-R1-MIG-008 (legacy fully trackable)** | legacy book with entries on 06-03/06-04 | open as v3, then `updateCurrentPage(legacyId, p, 06-05)` | write succeeds; today total reflects it; legacy book drives stats/streak exactly like a v3 book | **AC-MIGRATE-COMPAT** |
| **TC-R1-MIG-009 (fresh v3 onCreate)** | brand-new empty DB | open | takes `onCreate` (createAll), `schemaVersion == 3`; all tables incl. `reader_settings` present & empty; FK ON | AC-R17 |
| **TC-R1-MIG-010 (failure: backfill before unique index)** | v2 file with ≥2 books | open as v3 | order proof — adding `uuid NOT NULL UNIQUE` directly would throw; the migration adds **nullable → backfill via seam → CREATE UNIQUE INDEX**, so open **succeeds** (regression guard for C2) | AC-R17 |

> **Failure-path note:** TC-R1-MIG-010 is the named failure guard — it documents that a naive
> `addColumn(uuid NOT NULL UNIQUE)` on a populated table throws; the spec'd 3-step path must not.

#### 2.1.2 id-generator seam (pure) — wired into `AppDatabase` constructor

| TC ID | Given | When | Then | AC |
|---|---|---|---|---|
| **TC-R1-ID-001** | real uuid-v4 generator | call `newId()` twice | two distinct, well-formed v4 strings (matches `/^[0-9a-f-]{36}$/`) | AC-R17 |
| **TC-R1-ID-002 (seam override)** | inject fake sequence into `AppDatabase` ctor | run migration | backfill consumes the **injected** sequence (not real uuids); deterministic & assertable | AC-R17 / C2 |
| **TC-R1-ID-003 (migration uses ctor seam, not locator)** | construct `AppDatabase` before `getIt` configured | run migration | migration mints ids **without** reaching into `getIt` (no locator access in migration path — grep/architecture guard) | AC-R17 / AC-R19 |

#### 2.1.3 `ReaderSettings` table — global vs per-book override — `reader_settings_dao_test.dart`

`ReaderSettings` keyed by **nullable `bookId`** (null row = global default; per-book row overrides) (C5/L8).

| TC ID | Given | When | Then | AC |
|---|---|---|---|---|
| **TC-R1-RS-001 (global default)** | empty table | upsert global row {fontSize 18, family serif, theme day, orientationLock none} with `bookId == null` | one row; `effectiveFor(bookId: 7)` returns the **global** values (no per-book row) | AC-R8 |
| **TC-R1-RS-002 (per-book override)** | global {serif,18}; per-book row for book 7 {sans,22} | `effectiveFor(bookId: 7)` | returns **per-book** {sans,22}; `effectiveFor(bookId: 9)` still returns global | AC-R8 |
| **TC-R1-RS-003 (partial override semantics)** | global {serif,18,day}; per-book 7 overrides only theme→night | `effectiveFor(7)` | **defined merge rule** documented (per-book row is full-row, not field-merge, unless spec says merge) — assert the locked rule once | AC-R8 |
| **TC-R1-RS-004 (upsert idempotent)** | per-book 7 row exists | upsert per-book 7 again | still exactly ONE row for book 7 (keyed unique on `bookId`) | AC-R8 |
| **TC-R1-RS-005 (reactive)** | listen `watchEffectiveFor(7)` | change global, then per-book | stream emits updated effective settings on each write | AC-R8 |
| **TC-R1-RS-006 (failure: missing book row)** | per-book row for non-existent book | read | no crash; returns global (or typed null per locked rule) | AC-R8 |

#### 2.1.4 `Books` v3 columns + reading-position offsets — `books_v3_columns_test.dart`

`bookmarkOffset INT` + `confirmedOffset INT` store **char offsets** (device-independent) (C4/L7).

| TC ID | Given | When | Then | AC |
|---|---|---|---|---|
| **TC-R1-COL-001** | insert FB2 book {format 'fb2', filePath, fileHash, totalChars 90000} | read back | all cols round-trip; `totalPages` derived populated from `totalChars` by importer (not hand-set) | AC-R6/R10 |
| **TC-R1-COL-002 (offsets default 0)** | freshly imported book | read | `bookmarkOffset == 0` && `confirmedOffset == 0` | C4 |
| **TC-R1-COL-003 (persist offsets)** | book | persist `bookmarkOffset 4200`, then `confirmedOffset 3000` | both round-trip independently (bookmark ≠ confirmed) | AC-R13 |
| **TC-R1-COL-004 (offset independent of pageSize)** | confirmedOffset 3000, pageSize 1500 | re-read with pageSize tuned to 2000 (hypothetical) | stored offset unchanged; `pageForOffset` recomputes — saved position survives a tune | AC-R10 / C4 |

#### 2.1.5 No manual write surface (FB2-only) — grep/architecture guards — `no_manual_surface_test.dart`

| TC ID | Then | AC |
|---|---|---|
| **TC-R1-NOMAN-001 (interface)** | the frozen `BookRepository` interface exposes **`importBook(...)` + `resetReadingProgress(...)` + `updateCurrentPage(...)`** but **no** `addBook(manual)` / `updateBook(title/total/start)` write surface | AC-R6 / C8 |
| **TC-R1-NOMAN-002 (import path retained)** | `BookDao.insertBookWithId` **still exists** (import + backup-restore use it) — the no-manual grep must **not** false-positive on it | AC-R6 / C8 |
| **TC-R1-NOMAN-003 (domain Drift-free)** | grep: no `package:drift` / Drift row types imported under any `features/**/domain/` or `core/**` domain interface; cubits depend only on repository interfaces | AC-R19 |
| **TC-R1-NOMAN-004 (frozen interface stable)** | `test/helpers/mocks.dart` `MockBookRepository` compiles against the frozen interface (updated **once** in r1); r3/r5/r7 add no new repo methods | C8 / L12 |

---

### sp-r2 — Pure FB2 parser + synthetic-page engine + TOC + metadata

**Files under test:** `core/fb2/fb2_parser.dart`, `core/fb2/fb2_document.dart`, `core/fb2/synthetic_pages.dart`,
`core/fb2/fb2_metadata.dart`. **Pure** — no Flutter/Drift imports (asserted). **Coverage ≥ 95 % (engine 100 %).**

#### 2.2.1 Parser — well-formed → nodes / TOC / metadata / binaries — `fb2_parser_test.dart`

| TC ID | Given | When | Then | AC |
|---|---|---|---|---|
| **TC-R2-PARSE-001 (paragraphs)** | well-formed `<body><section><p>…</p></section>` | parse | ordered content nodes incl. paragraph node(s) with text; node order preserved | AC-R7 |
| **TC-R2-PARSE-002 (section titles)** | nested `<section><title>…</title>` | parse | heading node(s) emitted; nesting depth captured | AC-R7 |
| **TC-R2-PARSE-003 (emphasis/strong)** | `<emphasis>`/`<strong>` inline | parse | inline emphasis/strong spans represented (not flattened to plain) | AC-R7 |
| **TC-R2-PARSE-004 (binaries / cover)** | `<binary id content-type>` base64 + `<coverpage><image href="#cover"/>` | parse | `binaries` map keyed by id; cover resolvable; **image-ref node** points to binary id (decode deferred to UI — lazy) | AC-R5/R7 / C7 |
| **TC-R2-PARSE-005 (TOC tree)** | multi-section nested doc | parse | `TocEntry` **tree** with correct parent/child + each entry's char offset/anchor | AC-R7 |
| **TC-R2-PARSE-006 (epigraph)** | `<epigraph>` block | parse | epigraph node present (degrade to styled block, not dropped) | AC-R7 / AC-CONTENT-LEGIBLE |
| **TC-R2-PARSE-007 (whole War&Peace fixture)** | `fb2WarAndPeace` (~5 MB, multi-section, cover) | parse | succeeds; node count > 0; TOC non-empty; cover binary present; `totalChars` computed | AC-R7 / AC-PERF (correctness half) |

#### 2.2.2 Parser — malformed / truncated / odd-encoding → typed failure, never leaks XML, never drops content

| TC ID | Given | When | Then | AC |
|---|---|---|---|---|
| **TC-R2-PARSE-010 (fatal malformed)** | `fb2Malformed` (unclosed tag / truncated mid-section) | parse | throws **`Fb2ParseException`** (typed); message is human-readable; **no raw XML** in the message/stack surfaced to UI | AC-PARSE-ROBUST |
| **TC-R2-PARSE-011 (non-UTF-8)** | `fb2NonUtf8` (windows-1251) | parse | decodes via declared `<?xml encoding=…?>`; Cyrillic text correct; **no crash**, no mojibake-as-exception | AC-PARSE-ROBUST |
| **TC-R2-PARSE-012 (empty body)** | valid `<FictionBook>` with empty `<body>` | parse | returns a document with **0 content nodes** + `totalChars == 0` (no throw); caller handles empty-book gracefully | AC-PARSE-ROBUST |
| **TC-R2-PARSE-013 (footnote degrade)** | `fb2WithFootnote` (`<body name="notes">` + marker) | parse | footnote **marker preserved** + note text **reachable** (node retained); never dropped, never raw XML | AC-CONTENT-LEGIBLE |
| **TC-R2-PARSE-014 (table/verse degrade)** | doc with `<table>` / `<poem>` | parse | content **retained legibly** (linearized/styled), not silently dropped, not raw XML | AC-CONTENT-LEGIBLE |
| **TC-R2-PARSE-015 (corpus, no crash)** | the **≥5-file corpus** in `test/fixtures/fb2/` | parse each | each either parses to a document **or** throws `Fb2ParseException` — **never** an uncaught/raw error; table-driven | AC-PARSE-ROBUST |
| **TC-R2-PARSE-016 (purity)** | static check | — | `fb2_parser.dart` imports **no** `package:flutter` / `package:drift` | AC-R19 |

#### 2.2.3 Synthetic-page mapping — determinism + boundary offsets — `synthetic_pages_test.dart`

`pageSize = 1500`; `totalPages = ceil(totalChars / pageSize)`; `pageForOffset = floor(offset / pageSize)`;
`offsetForPage`. **100 % coverage.**

| TC ID | Given (totalChars / offset / page) | When | Then | AC |
|---|---|---|---|---|
| **TC-R2-PAGE-001 (totalPages exact multiple)** | totalChars 3000, pageSize 1500 | `totalPages` | **2** | AC-R10 |
| **TC-R2-PAGE-002 (totalPages non-multiple)** | totalChars 3001 | `totalPages` | **3** (ceil) | AC-R10 |
| **TC-R2-PAGE-003 (offset 0)** | offset 0 | `pageForOffset` | **0** (first page) | AC-R10 |
| **TC-R2-PAGE-004 (offset = exact multiple)** | offset 1500 | `pageForOffset` | **1** (start of page index 1) | AC-R10 |
| **TC-R2-PAGE-005 (offset mid-page)** | offset 2999 | `pageForOffset` | **1** | AC-R10 |
| **TC-R2-PAGE-006 (last char)** | totalChars 3000, offset 2999 (last char) | `pageForOffset` | **1** (== last page index); equals `totalPages-1` | AC-R10 / C3 |
| **TC-R2-PAGE-007 (offsetForPage round-trip)** | page 2 | `offsetForPage` then `pageForOffset` | returns page **2** (round-trip stable) | AC-R10 |
| **TC-R2-PAGE-008 (empty / 0-char book)** | totalChars 0 | `totalPages` / `pageForOffset(0)` | `totalPages == 0` (or documented 1-for-empty); no divide-by-zero; deterministic | AC-R10 / AC-PARSE-ROBUST |
| **TC-R2-PAGE-009 (determinism across runs)** | same fixture parsed twice | compare offset→page maps | **byte-identical** mapping (device/run-independent) | AC-R10 |
| **TC-R2-PAGE-010 (finished-at-tail boundary)** | totalChars 3000, confirmedOffset == 3000 (== totalChars) | derive finished | maps to "**finished**" (furthest confirmed offset reaches totalChars) — tail off-by-one guard | AC-R11 / C3 |
| **TC-R2-PAGE-PROP-001** | random totalChars∈[1,1e6], offset∈[0,totalChars] (≥200 cases) | — | `0 ≤ pageForOffset ≤ totalPages-1`; monotonic non-decreasing in offset | AC-R10 |

#### 2.2.4 Metadata extraction + missing-field reporting — `fb2_metadata_test.dart`

| TC ID | Given `<description><title-info>` | When | Then | AC |
|---|---|---|---|---|
| **TC-R2-META-001 (all present)** | book-title, author (first/last), sequence name+number | extract | `{title, author, seriesName, seriesIndex}` all populated; `missingFields` **empty** | AC-R2 |
| **TC-R2-META-002 (missing title+author)** | `fb2NoMetadata` | extract | `missingFields == {title, author}`; present fields still returned | AC-R2 |
| **TC-R2-META-003 (no series)** | title+author present, no `<sequence>` | extract | seriesName/seriesIndex null; series **not** reported as "missing" (optional) | AC-R2 |
| **TC-R2-META-004 (author name assembly)** | first-name + middle + last | extract | author assembled in the locked display order; whitespace-collapsed | AC-R2 |
| **TC-R2-META-005 (malformed description)** | `<description>` present but `<title-info>` empty | extract | no crash; `missingFields == {title, author}`; never throws on metadata-only damage | AC-R2 / AC-PARSE-ROBUST |

---

### sp-r3 — Book file storage (import/copy, sha256 dedupe, delete, missing-file)

**Files under test:** `features/books/data/book_file_store.dart`, `BookRepositoryImpl.importBook` /
`deleteBook`. **Harness:** real temp dirs + in-memory Drift; deterministic `newId`.

#### 2.3.1 `BookFileStore` — copy + hash + resolve — `book_file_store_test.dart`

| TC ID | Given | When | Then | AC |
|---|---|---|---|---|
| **TC-R3-FILE-001 (copy to app-private)** | a picked `.fb2` in a temp source dir | `import(pickedPath)` | file copied to `<appDocs>/books/<uuid>.fb2`; returns **relative path + sha256 hash**; source untouched | AC-R1 |
| **TC-R3-FILE-002 (sha256 stable)** | same bytes twice | hash both | **identical** sha256 (content hash, not path-based) | AC-R3 |
| **TC-R3-FILE-003 (resolve abs)** | a stored rel path | `resolve(relPath)` | correct absolute path under app docs; `exists()` true | AC-R1 |
| **TC-R3-FILE-004 (delete)** | stored file | `delete(relPath)` | file removed; second `delete` is **idempotent** (no throw on already-gone) | — |
| **TC-R3-FILE-005 (missing file)** | rel path whose file was deleted out-of-band | `resolve` then read | surfaces a **typed failure** (e.g. `BookFileMissingFailure`), **not** a raw `FileSystemException`/crash | — |

#### 2.3.2 `importBook` — copy-then-insert, dedupe, orphan avoidance — `book_repository_import_test.dart`

| TC ID | Given | When | Then | AC |
|---|---|---|---|---|
| **TC-R3-IMPORT-001 (happy)** | valid `fb2Metamorphosis` | `importBook(pickedPath)` | metadata parsed → file copied → **one** book row inserted (uuid, format 'fb2', filePath, fileHash, totalChars, totalPages derived); returns `Result.success(id)` | AC-R1 |
| **TC-R3-IMPORT-002 (dedupe by hash)** | a book with hash H already imported | `importBook` of a file with **same** hash H | detected: **no second row**, no second file; returns a typed "already imported" result (not a silent duplicate) | AC-R3 |
| **TC-R3-IMPORT-003 (dedupe across different filenames)** | same bytes, different source filename | import twice | still deduped (hash, not name) | AC-R3 |
| **TC-R3-IMPORT-004 (missing metadata flows to prompt)** | `fb2NoMetadata` | `importBook` | returns metadata + `missingFields`; book is created only after the missing fields are supplied (prompt contract); no row with empty title silently persisted | AC-R2 |
| **TC-R3-IMPORT-005 (copy-then-insert order / orphan avoidance)** | inject a **row-insert failure** after the file copy | `importBook` | the **copied file is rolled back/deleted** (no orphan file); returns typed failure; library unchanged | sp-r3 AC (consistency) |
| **TC-R3-IMPORT-006 (delete order: row then file)** | imported book | `deleteBook(id)` | row deleted **then** file deleted; reminder cancelled (existing discipline); idempotent if file already gone | sp-r3 AC |
| **TC-R3-IMPORT-007 (delete failure leaves file)** | inject row-delete failure | `deleteBook` | file **not** deleted (file removal only after row gone); typed failure; no orphan/desync | sp-r3 AC |
| **TC-R3-IMPORT-008 (fatal parse on import)** | `fb2Malformed` | `importBook` | returns typed `Fb2ParseException`-mapped failure; **no** file copied, **no** row inserted | AC-PARSE-ROBUST |

---

### sp-r4 — Design spec (cover-cards + reader UI/controls)

Design-only deliverable (specs, not code). No runtime TCs of its own; its ACs (AC-R5 layout, AC-R9 overlay,
day/night palettes + serif/sans scales) are **verified through the widgets that implement them** in
sp-r5/sp-r6 (TC-R5-WID-*, TC-R6-OVL-*, TC-R6-NODE-*). One token-conformance guard is added here:

| TC ID | Then | AC |
|---|---|---|
| **TC-R4-TOK-001** | reader + cover-card widgets pull color/spacing/typography from `core/theme` tokens only — **no raw color/size literals** (grep guard over `features/reader/**` + `features/books/**/widgets/cover_card*`) | AC-R5/R9 / project convention |

---

### sp-r5 — Library shelves UI (3 shelves, cover cards, status, no manual entry, intent-filter)

**Files under test:** `BookshelfCubit` (single `watchAllBooks` split — C9/L11), `ImportCubit`/import flow,
`CoverCard`, missing-metadata prompt, removal of manual add/edit. **Bloc + widget.**

#### 2.5.1 `BookshelfCubit` — 3 shelves from one stream — `bookshelf_cubit_test.dart`

Shelf derivation: **Not started** = `confirmedOffset == 0 && finishedAt == null`; **Reading** =
`confirmedOffset > 0 && finishedAt == null`; **Finished** = `finishedAt != null`.

| TC ID | Given (mock repo `watchAllBooks` controller) | Act | Expect | AC |
|---|---|---|---|---|
| **TC-R5-SHELF-001 (single stream split)** | one `watchAllBooks` stream seeded [notStarted, reading, finished] | subscribe | Loaded with the three shelves derived **in the cubit from ONE stream** (assert repo's per-shelf watch methods are **not** used / not three DB queries) | AC-R4 / C9 |
| **TC-R5-SHELF-002 (Not started)** | book confirmedOffset 0, not finished | subscribe | appears **only** in Not-started shelf | AC-R4 |
| **TC-R5-SHELF-003 (Reading)** | book confirmedOffset 4200, not finished | subscribe | appears **only** in Reading shelf | AC-R4 |
| **TC-R5-SHELF-004 (Finished)** | book finishedAt set | subscribe | appears **only** in Finished shelf | AC-R4 |
| **TC-R5-SHELF-005 (live transition Not-started→Reading)** | seed [notStarted]; push same book with confirmedOffset 1500 | add | book **moves** Not-started→Reading reactively | AC-R4/R16 |
| **TC-R5-SHELF-006 (live transition Reading→Finished)** | push same book finishedAt set | add | moves Reading→Finished reactively | AC-R4 |
| **TC-R5-SHELF-007 (empty shelves)** | empty stream | subscribe | all three shelves empty; per-shelf empty-state flags true | AC-R4 |
| **TC-R5-SHELF-008 (stream error)** | stream errors | subscribe | Error/friendly state; no crash | AC-R19 (graceful) |

#### 2.5.2 Import flow + missing-metadata prompt — `import_cubit_test.dart`

| TC ID | Given | Act | Expect | AC |
|---|---|---|---|---|
| **TC-R5-IMP-001 (happy import)** | repo.importBook → success(id), no missing fields | `pickAndImport()` | [Importing, Imported(id)]; no prompt | AC-R1 |
| **TC-R5-IMP-002 (missing fields → prompt only those)** | importBook returns `missingFields {title}` | `pickAndImport()` | emits **PromptMissing({title})** — prompts **only** the absent field, not author (present); on submit → repo finalizes | AC-R2 |
| **TC-R5-IMP-003 (dedupe surfaced)** | importBook → "already imported" | `pickAndImport()` | non-error, friendly "already in your library" state; no duplicate | AC-R3 |
| **TC-R5-IMP-004 (parse failure)** | importBook → Fb2ParseException failure | `pickAndImport()` | friendly typed failure state; library unchanged; no crash/raw XML | AC-PARSE-ROBUST |
| **TC-R5-IMP-005 (cancel pick)** | user cancels file picker | `pickAndImport()` | no-op back to idle; no error | AC-R1 |

#### 2.5.3 Library widgets — `cover_card_test.dart` / `missing_metadata_prompt_test.dart`

| TC ID | Widget | Then | AC |
|---|---|---|---|
| **TC-R5-WID-001 (cover from binary)** | CoverCard (book w/ cover binary) | renders cover image + title + author + progress affordance; minimalist tokens | AC-R5 |
| **TC-R5-WID-002 (placeholder)** | CoverCard (no cover — `fb2Metamorphosis`) | renders **placeholder** (not broken image); title/author still shown | AC-R5 |
| **TC-R5-WID-003 (3-shelf scaffold)** | BookshelfPage | three shelves (TabBar/segmented) labeled Reading / Not started / Finished; switching shelves works | AC-R4/R5 |
| **TC-R5-WID-004 (a11y/scale)** | CoverCard at `textScaleFactor 2.0` | no `RenderFlex` overflow; title ellipsizes/wraps | AC-R5 |
| **TC-R5-WID-META-001 (prompt only missing)** | MissingMetadataPrompt({title} missing, author present) | only the **title** field is editable/required; author shown read-only/prefilled; submit fires callback with the filled value | AC-R2 |
| **TC-R5-WID-EMPTY-001 (import empty-state guidance)** | empty library | shows empty-state copy guiding **how to import an `.fb2`** (AC-IMPORT-INTENT helpful empty state) | AC-IMPORT-INTENT |

#### 2.5.4 No manual entry path + Android `.fb2` intent-filter

| TC ID | Then | AC |
|---|---|---|
| **TC-R5-NOMAN-001 (no manual create/edit route)** | router has **no** `/book/new` / `/book/:id/edit` manual form route; no `book_form_page` manual create reachable; FAB triggers **import**, not a manual form | AC-R6 |
| **TC-R5-NOMAN-002 (no manual page editor)** | book detail has **no** manual current-page editor (`progress_editor`/`ProgressUpdateCubit` removed or read-only) | AC-R6 |
| **TC-R5-INTENT-001 (Android intent-filter present)** | `android/app/src/main/AndroidManifest.xml` declares a **`VIEW`/`SEND` intent-filter for `.fb2`** (mime / path-pattern) so the OS "open with ReadLog" path routes into import | AC-IMPORT-INTENT |
| **TC-R5-INTENT-002 (intent → import flow)** | app launched with an incoming `.fb2` content URI | the receive-shared-file handler routes to the **same** `importBook` flow (dedupe + prompt apply) | AC-IMPORT-INTENT |

---

### sp-r6 — Reader UI (continuous-scroll renderer, lazy/isolate, settings, overlay)

**Files under test:** `features/reader/presentation/cubit/reader_cubit.dart`, node widgets, controls overlay,
the isolate parse seam. **Bloc + widget + a perf gate.**

#### 2.6.1 `ReaderCubit` — load via isolate, settings, scroll→page — `reader_cubit_test.dart`

| TC ID | Given (mock repo / parse seam) | Act | Expect | AC |
|---|---|---|---|---|
| **TC-R6-CUBIT-001 (lazy/isolate load)** | parse seam returns `Fb2Document` after a tick | `open(bookId)` | [Loading, Loaded(document)]; parse ran **off the UI thread** (compute/isolate seam invoked, not inline) | AC-R7 / C7 |
| **TC-R6-CUBIT-002 (scroll→synthetic page)** | loaded doc, totalChars 90000 | `onScrollOffset(charOffset 4500)` | state.currentPage == `pageForOffset(4500) == 3` | AC-R7/R10 |
| **TC-R6-CUBIT-003 (TOC jump = navigation, not reading)** | loaded doc + TOC | `jumpToToc(entry)` | scroll moves to entry offset; emits a **jump** event (feeds sp-r7 bookmark, NOT confirmed progress) | AC-R7 / AC-R13 |
| **TC-R6-CUBIT-004 (settings live)** | loaded; global serif/18 | `setFontSize(22)`/`setFamily(sans)`/`setTheme(night)` | state reflects new settings **immediately**; persisted via `ReaderSettings` store (per-book override write verified) | AC-R8 |
| **TC-R6-CUBIT-005 (settings persisted global vs per-book)** | change setting | reopen same book vs a different book | same book restores **per-book** override; other book uses **global** default | AC-R8 |
| **TC-R6-CUBIT-006 (overlay toggle)** | loaded | `toggleOverlay()` | overlay visibility flips; idempotent re-toggle | AC-R9 |
| **TC-R6-CUBIT-007 (isolate timeout → error state)** | parse seam exceeds timeout | `open(bookId)` | emits **typed error state** (not a hang, not a crash); UI can retry; no raw XML | AC-R7 / C7 / AC-PARSE-ROBUST |
| **TC-R6-CUBIT-008 (parse failure → error state)** | seam throws `Fb2ParseException` | `open(bookId)` | error state with friendly message; no crash | AC-PARSE-ROBUST |
| **TC-R6-CUBIT-009 (missing file → error state)** | file deleted out-of-band | `open(bookId)` | typed "file missing" error state | sp-r3 missing-file |
| **TC-R6-CUBIT-010 (depends on interfaces only)** | static | ReaderCubit constructor takes repository **interfaces** + the settings store interface only — no Drift/transport types | AC-R19 |

#### 2.6.2 Node widgets + lazy image decode (OOM guard) — `reader_node_widgets_test.dart`

| TC ID | Widget | Then | AC |
|---|---|---|---|
| **TC-R6-NODE-001 (paragraph)** | ParagraphNode | renders text; honors current font family/size from settings | AC-R7/R8 |
| **TC-R6-NODE-002 (heading)** | HeadingNode | renders section title with heading scale | AC-R7 |
| **TC-R6-NODE-003 (emphasis/strong)** | inline spans | italic/bold rendered (not flattened) | AC-R7 |
| **TC-R6-NODE-004 (image lazy-decode)** | ImageNode over a binary | image decodes **lazily** with `cacheWidth` cap (assert decode params bounded — the OOM guard) | AC-PERF / C7 |
| **TC-R6-NODE-005 (image-heavy no OOM)** | `fb2ImageHeavy` (≥10 images) rendered in a lazy list | only on-screen images decode; off-screen not eagerly decoded (bounded memory) | AC-PERF / C7 |
| **TC-R6-NODE-006 (footnote/table legible)** | footnote marker / table node | rendered legibly (marker tappable-or-styled; table linearized) — never raw XML, never blank | AC-CONTENT-LEGIBLE |
| **TC-R6-NODE-007 (day/night palette)** | reader canvas under day vs night | uses token palettes; both render without exception; contrast tokens applied | sp-r4 palettes |

#### 2.6.3 Controls overlay — `controls_overlay_test.dart`

| TC ID | Then | AC |
|---|---|---|
| **TC-R6-OVL-001 (tap toggles)** | single center tap toggles overlay (top: back/title/settings; bottom: progress + quick actions) | AC-R9 |
| **TC-R6-OVL-002 (quick actions wired)** | day/night, font ±, serif↔sans, TOC, orientation lock each fire their cubit action | AC-R9 |
| **TC-R6-OVL-003 (orientation lock)** | toggling orientation lock applies + persists the setting | AC-R8/R9 |
| **TC-R6-OVL-004 (progress readout)** | overlay shows synthetic "page X of N" derived from current offset | AC-R7/R9 |

#### 2.6.4 Performance gate (ship gate) — `integration_test` (see also sp-r9)

| TC ID | Then | AC |
|---|---|---|
| **TC-R6-PERF-001** | scrolling `fb2WarAndPeace` (≥2 MB, ≥10 images) → **p95 build/raster frame < 16 ms**; memory bounded (no eager full-book decode). Measured on device via `integration_test` timeline. **Ship gate.** | AC-PERF |

---

### sp-r7 — Progress tracking (PURE `ReadingTracker`, dwell-floor, bookmark, exit-commit + dialog, reset)

**Files under test:** `core/reader/reading_tracker.dart` (PURE, fake clock), the exit-commit flow in
`ReaderCubit`, `BookRepositoryImpl.resetReadingProgress`, `ProgressEngine.recomputeBook`. **100 % tracker
coverage.** Locked: dwell-floor + Save/Keep dialog are MVP (L1).

#### 2.7.1 PURE `ReadingTracker` with a fake clock — `reading_tracker_test.dart`

Event = `(page/charOffset, dwellMs, isJump)`. State = `confirmedProgress` (monotonic, advances only on
dwell ≥ `T`) + `bookmark` (latest position incl. peeks). `T` = tunable constant (seed ≈ 1500 ms).

| TC ID | Given (sequence of events) | When | Then | AC |
|---|---|---|---|---|
| **TC-R7-TRACK-001 (dwell ≥ T advances)** | on page 5 with dwell 1600 ms (≥ T 1500) | feed | `confirmedProgress` advances to page 5; monotonic | AC-R12 |
| **TC-R7-TRACK-002 (dwell < T does NOT advance)** | skim page 6 with dwell 300 ms (< T) | feed | `confirmedProgress` **stays** at 5; bookmark moves to 6 | AC-R12 |
| **TC-R7-TRACK-003 (jump moves bookmark only)** | TOC jump to page 40 (isJump true) | feed | bookmark → 40; **confirmedProgress unchanged** | AC-R13 |
| **TC-R7-TRACK-004 (monotonic / re-read adds 0)** | confirmed at 30; scroll back to 10 dwelling long | feed | confirmedProgress **stays 30** (never decrements); daily delta from re-read == **0** | AC-R11 |
| **TC-R7-TRACK-005 (forward after peek)** | confirmed 30; peek to 50 (short dwell); return; later dwell-read 31→35 each ≥ T | feed | confirmed advances 30→35 only; the peeked 50 never counted unless dwelled | AC-R11/R12 |
| **TC-R7-TRACK-006 (bookmark = latest incl. peek)** | various scrolls incl. peeks/jumps | feed | bookmark always equals the **latest** position (peeks included) | AC-R13 |
| **TC-R7-TRACK-007 (finished at tail)** | confirmed offset reaches `totalChars` exactly | feed | tracker reports **finished** (furthest confirmed offset == totalChars), off-by-one safe | AC-R11 / C3 |
| **TC-R7-TRACK-008 (boundary dwell == T)** | dwell exactly == T | feed | define inclusive rule: `>= T` advances (assert the locked boundary) | AC-R12 |
| **TC-R7-TRACK-009 (purity)** | static | `reading_tracker.dart` imports no Flutter/Drift; fully deterministic with injected clock/dwell | AC-R19 |
| **TC-R7-TRACK-PROP-001** | random event streams | — | `confirmedProgress` is **non-decreasing** for all inputs (invariant) | AC-R11 |

#### 2.7.2 Exit-commit flow + Save/Keep dialog — `reader_cubit_test.dart` (exit group) + `save_keep_dialog_test.dart`

On reader close/background: commit confirmed progress **once** via
`updateCurrentPage(book, offsetForPage(confirmedProgress), now)`. If exit position (bookmark) >
confirmedProgress → conditional **Save X / Keep Y** dialog (default **Keep**).

| TC ID | Given | Act | Expect | AC |
|---|---|---|---|---|
| **TC-R7-EXIT-001 (silent commit at confirmed)** | confirmed page 35, bookmark == confirmed | exit reader | `updateCurrentPage` called **once** with the page for confirmedProgress + injected `now`; **no dialog** | AC-R14 |
| **TC-R7-EXIT-002 (ahead → dialog shown)** | confirmed 35, bookmark 50 (skimmed ahead) | exit reader | **Save/Keep dialog shown** ("Save page 50, or keep page 35?"), default Keep | AC-R14 |
| **TC-R7-EXIT-003 (dialog: Keep branch)** | dialog from -002 | tap **Keep** | commits **confirmed (35)**; book currentPage reflects 35 | AC-R14 |
| **TC-R7-EXIT-004 (dialog: Save branch)** | dialog from -002 | tap **Save** | commits the **bookmark (50)** via updateCurrentPage; book currentPage reflects 50 | AC-R14 |
| **TC-R7-EXIT-005 (commit once, no double)** | exit then background race | — | `updateCurrentPage` invoked **exactly once** (no stacked/duplicate commit) | AC-R14 |
| **TC-R7-EXIT-006 (background commits too)** | app backgrounded while reading | `AppLifecycleState.paused` | confirmed progress committed (same path) | AC-R14 |
| **TC-R7-EXIT-007 (commit failure)** | repo.updateCurrentPage throws DatabaseFailure | exit | typed friendly failure surfaced; no crash; reader still exits | AC-R19 (graceful) |
| **TC-R7-DLG-001 (dialog widget Keep default)** | SaveKeepDialog rendered | — | **Keep** is the default/emphasized action; copy shows both page numbers | AC-R14 |
| **TC-R7-DLG-002 (dialog Save returns Save)** | tap Save | — | future completes "Save"; dismiss/back == Keep (safe default) | AC-R14 |

#### 2.7.3 Reset reading progress (transactional + `confirmDestructive`) — `book_repository_reset_test.dart` + `reset_progress_dialog_test.dart`

| TC ID | Given | When | Then | AC |
|---|---|---|---|---|
| **TC-R7-RESET-001 (clears entries + offsets)** | book with entries on 06-03/06-04 + confirmedOffset 4200 + finishedAt set | `resetReadingProgress(bookId)` | inside ONE transaction: entries deleted; `confirmedOffset`/`bookmarkOffset`/`currentPage` reset to baseline; `finishedAt` cleared | AC-R15 |
| **TC-R7-RESET-002 (transactional rollback)** | inject failure mid-reset | `resetReadingProgress` | **nothing changes** (entries + book row intact); typed failure | AC-R15 |
| **TC-R7-RESET-003 (stats reflect reset)** | reset a book that contributed to today's total/streak | after reset | today total / streak / habits grid recompute **without** that book's history | AC-R15/R16 |
| **TC-R7-DLG-RESET-001 (confirmDestructive used)** | reset action tapped | — | uses `confirmDestructive(...)` with the **blast-radius copy** ("clears all reading history and its past contribution to your stats/streak; can't be undone"); Cancel → no mutation; Confirm → reset called | AC-R15 / CEO ruling 5 |

#### 2.7.4 `ProgressEngine.recomputeBook` (DRY, pure) — `recompute_book_test.dart`

Extracted from `backup_service.dart:197` (C6/L9); the **single** per-book recompute, called by both v2
service and v3 import.

| TC ID | Given (raw endPage sequence) | When | Then | AC |
|---|---|---|---|---|
| **TC-R7-RECMP-001 (forward walk)** | startPage 0; entries end 40,90,90 | `recomputeBook` | per-day pagesRead [40,50,0]; currentPage 90; finished iff 90>=total | AC-R16 / AC-NF5 |
| **TC-R7-RECMP-002 (downward correction)** | end 90 then 55 same sequence | recompute | second delta `max(0,55-90)==0`; currentPage `max(start, lastEnd)` | AC-R16/R11 |
| **TC-R7-RECMP-003 (start not counted)** | startPage 20; first entry end 20 | recompute | first delta 0 | AC-R16 |
| **TC-R7-RECMP-004 (finished tail)** | last endPage == totalPages | recompute | finishedAt set; currentPage == total | AC-R16 / C3 |
| **TC-R7-RECMP-005 (purity / single home)** | static | `recomputeBook` lives in `ProgressEngine` only; no second copy of the walk in backup_service | AC-NF5 |

---

### sp-r8 — Backup v3 (schema-driven snapshot + zip-with-files; file+DB atomic; zip-slip; coverage guard)

**Files under test:** `core/backup/snapshot.dart` (generic per-table dump + denylist), `core/backup/archive.dart`
(zip read/write), `features/backup/data/backup_service.dart` v3 import flow. **Real DB + real temp dirs;
inject step-specific failures for the crash-window tests.**

#### 2.8.1 Generic schema-driven snapshot + denylist + coverage guard — `snapshot_test.dart`

| TC ID | Given | When | Then | AC |
|---|---|---|---|---|
| **TC-R8-SNAP-001 (all tables/columns dumped)** | seeded v3 DB (books w/ all v3 cols, entries, habits, reader_settings) | build snapshot | manifest contains **every table** + **every column** value; tagged with DB `schemaVersion == 3` | AC-R18 |
| **TC-R8-SNAP-002 (new column auto-included)** | add a hypothetical column to a table | build snapshot | the new column flows through with **no backup-code change** (generic dump) | AC-R18 |
| **TC-R8-SNAP-003 (reminders excluded / denylist)** | book with reminderEnabled true + reminderTime | build snapshot | `reminderEnabled`/`reminderTime` are **excluded** (denylist); all other Books cols present | AC-R18 |
| **TC-R8-SNAP-004 (schema-coverage guard)** | introspect the live schema | run the guard test | the test **fails** if any table/column is neither in the snapshot **nor** the explicit denylist — so a future field can't be silently dropped | AC-R18 / D-D |
| **TC-R8-SNAP-005 (version tag)** | snapshot manifest | inspect | carries `schemaVersion` matching the DB; manifest is `backup.json` | AC-R18 |

#### 2.8.2 Zip archive read/write + zip-slip sanitization — `backup_archive_test.dart`

| TC ID | Given | When | Then | AC |
|---|---|---|---|---|
| **TC-R8-ZIP-001 (write zip {manifest + files})** | snapshot + 2 imported `.fb2` files | write archive | zip contains `backup.json` + `books/<key>.fb2` (key = book uuid/hash); re-readable | AC-R18 |
| **TC-R8-ZIP-002 (round-trip read)** | the written zip | read archive | manifest + both files extracted byte-identical | AC-R18 |
| **TC-R8-ZIP-003 (zip-slip rejected)** | a **malicious** zip with an entry path `../../evil.fb2` (or absolute path) | extract | entry is **rejected/sanitized** — nothing written outside `books_import_tmp/`; typed failure | AC-BACKUP-CRASHSAFE / C1 |
| **TC-R8-ZIP-004 (unknown entry ignored safely)** | zip with an unexpected top-level entry | extract | ignored without crash; manifest + books still processed | AC-R18 |

#### 2.8.3 Import: validate → extract → DB-txn → atomic dir-swap → reconcile — `backup_service_v3_test.dart`

Import flow (C1/L3): **validate version (reject newer)** → extract to `books_import_tmp/` (sanitize entries)
→ **DB restore in ONE txn** (recompute derived progress via `ProgressEngine.recomputeBook`) → **last-step
atomic `books/` dir swap** → startup **reconcile** for the crash window.

| TC ID | Given | When | Then | AC |
|---|---|---|---|---|
| **TC-R8-SVC-001 (round-trip lossless)** | export a seeded v3 library to zip; wipe; import the zip | import | books + per-day pagesRead + currentPage + finishedAt + streak + reader_settings **identical** to pre-export; **reminders absent** (excluded) | AC-R18 |
| **TC-R8-SVC-002 (recompute on import)** | a zip whose stored derived values are deliberately **wrong** | import | derived `pagesRead`/`currentPage`/`finishedAt` are **recomputed** from raw endPage via `recomputeBook` — file's derived values **not trusted** | AC-R18 / AC-NF5 |
| **TC-R8-SVC-003 (newer version rejected before mutation)** | a zip tagged `schemaVersion 99` | import | **rejected with a clear message** (typed `BackupVersionException`) **before any DB/file mutation**; prior library fully intact | AC-R18 |
| **TC-R8-SVC-004 (files restored)** | zip with `books/*.fb2` | import | `.fb2` files restored under app-private `books/`; reader can open them post-import | AC-R18 |
| **TC-R8-SVC-005 (CRASHSAFE: fail during extract)** | inject failure while extracting to tmp | import | prior `books/` + DB **untouched**; no half-restore; typed failure | AC-BACKUP-CRASHSAFE / C1 |
| **TC-R8-SVC-006 (CRASHSAFE: fail mid DB-txn)** | inject failure mid restore txn | import | **DB rolls back** (transactional); tmp dir discarded; prior data intact | AC-BACKUP-CRASHSAFE / C1 |
| **TC-R8-SVC-007 (CRASHSAFE: fail between DB-commit and dir-swap)** | inject failure after DB commit, before atomic swap | import | **startup reconcile** detects the crash window and either completes the swap or rolls the DB to match the prior files — end state is **consistent** (no DB/files desync) | AC-BACKUP-CRASHSAFE / C1 |
| **TC-R8-SVC-008 (atomic dir-swap is last)** | successful import | inspect | the `books/` swap is the **final** step; no window where DB points at not-yet-present files | AC-BACKUP-CRASHSAFE / C1 |
| **TC-R8-SVC-009 (malformed manifest)** | zip with corrupt `backup.json` | import | typed failure before mutation; prior data intact | AC-R18 |
| **TC-R8-SVC-010 (single math home)** | import uses `ProgressEngine.recomputeBook` | static/grep | no duplicate recompute walk in backup_service (C6) | AC-NF5 |

---

### sp-r9 — Testing / QA / docs (headless golden flow, device integration, fixtures, grep guard, health gate)

#### 2.9.1 Headless E2E golden flow — `test/e2e/fb2_golden_flow_test.dart` (TC-R9-E2E-001)

One end-to-end script, real Drift, **injected fixed clock + injected `newId` + synthetic scroll/dwell
events** (via `reader_event_harness.dart`), real file store against a temp dir. Covers
AC-R1/R2/R4/R7/R10/R11/R12/R13/R14/R16/R18.

| Step | Action | Assert | AC |
|---|---|---|---|
| 1 | Launch app (empty DB); attempt import of `fb2NoMetadata` | empty-library guidance shown first; import prompts **only** missing fields; on submit, book created in **Not started** shelf | AC-R1/R2/R4/IMPORT-INTENT |
| 2 | Import `fb2Metamorphosis`; open reader | reader renders nodes in continuous scroll; "page 1 of N" shown | AC-R7 |
| 3 | Feed synthetic scroll/dwell: dwell-read pages 1→5 (each ≥ T) | confirmedProgress advances to 5; bookmark == 5 | AC-R11/R12 |
| 4 | **Skim** ahead pages 6→10 (dwell < T) | confirmedProgress **stays 5** (peek ignored); bookmark == 10 | AC-R12 |
| 5 | Exit reader | Save/Keep dialog appears (ahead); tap **Keep** → commit page-for-5 via `updateCurrentPage`; headline "pages read today" reflects the 5-page delta; shelf moves **Not started → Reading** | AC-R13/R14/R16 |
| 6 | Re-open; jump via TOC to page 40; exit (Keep) | re-read/jump adds **0** to the day; today total unchanged | AC-R11/R13 |
| 7 | Dwell-read to the end (confirmed offset → totalChars); exit | book **finished**; shelf moves **Reading → Finished**; finishedAt set | AC-R11/R16 / C3 |
| 8 | **Backup round-trip:** export zip → wipe (DB + `books/`) → import zip | post-import state **identical**: books, per-shelf placement, today total, finished, streak, reader_settings; recomputed; `.fb2` files restored; reminders absent | AC-R18 |
| 9 | Re-derive "today" at the same injected instant | persisted state matches (deterministic) | AC-R16 |

> Notes for implementers: expose stable `Key`s — `import_fab`, `missing_meta_title`,
> `shelf_reading`/`shelf_not_started`/`shelf_finished`, `reader_scroll`, `save_keep_keep`,
> `save_keep_save`, `export_zip`, `import_zip`. Synthetic events go through `reader_event_harness.dart`
> (no real timers); the fixed clock + `newId` come from the test entrypoint registered in `getIt`.

#### 2.9.2 Device integration — `integration_test/reader_test.dart` (TC-R9-INT-001)

| TC ID | Then | AC |
|---|---|---|
| **TC-R9-INT-001 (real isolate-parse + scroll)** | on emulator: import `fb2WarAndPeace` (multi-MB) → **real isolate parse** completes within timeout → real fling-scroll through the book → p95 frame < 16 ms (timeline) → exit commits | AC-PERF / AC-R7 |
| **TC-R9-INT-002 (real intent-filter import)** | launch via an incoming `.fb2` content URI → routes into import (dedupe/prompt) | AC-IMPORT-INTENT |

#### 2.9.3 Fixtures list (sp-r9) — `test/fixtures/fb2/` + `test/helpers/fb2_fixtures.dart`

Required corpus (≥5 real-ish + the named builders): **no-metadata**, **no-cover**, **multi-section/TOC**,
**large > 5 MB**, **malformed**, **non-UTF-8**, **image-heavy**, **with-footnote**. Loaded by
TC-R2-PARSE-015 (corpus no-crash), the perf gate, and the E2E/device flows.

#### 2.9.4 Grep / single-source guards (AC-NF5 extended) — `no_manual_surface_test.dart` + grep tests

| TC ID | Then | AC |
|---|---|---|
| **TC-R9-GREP-001 (single clamp)** | exactly ONE `max(0,` day-delta clamp in the codebase, in `ProgressEngine.pagesReadForDay` | AC-NF1/NF5 |
| **TC-R9-GREP-002 (single recompute)** | exactly ONE per-book recompute walk, in `ProgressEngine.recomputeBook`; backup v3 + v2 service both call it; no duplicate | AC-NF1/NF5 / C6 |
| **TC-R9-GREP-003 (no manual surface)** | no manual book/page write surface reachable (interface + router + UI) — `insertBookWithId` excluded as import-only | AC-R6 / C8 |
| **TC-R9-GREP-004 (domain Drift-free)** | no Drift/transport types in `domain/` or pure `core/` interfaces; cubits depend on interfaces only | AC-R19 |
| **TC-R9-GREP-005 (parser/tracker pure)** | `fb2_parser.dart`, `synthetic_pages.dart`, `reading_tracker.dart` import no Flutter/Drift | AC-R19 |

#### 2.9.5 Static / health gates

| TC ID | Then | AC |
|---|---|---|
| **TC-R9-STATIC-001** | `fvm flutter analyze` == **0 issues** | AC-NF1 |
| **TC-R9-STATIC-002** | `fvm dart format` is **idempotent** (no diff) | AC-NF1 |
| **TC-R9-STATIC-003** | full suite **green** (unit + bloc + widget + headless e2e); device integration green on emulator | AC-NF1 |
| **TC-R9-HEALTH-001** | QA pass (issue taxonomy + health-score rubric) lands **≥ 96/100** — **ship gate** | sp-r9 / CEO |
| **TC-R9-DOCS-001** | `CLAUDE.md` (FB2 reader/library, schema v3, backup v3, ADRs, scope), `TODOS.md` (footnote popup, tables, EPUB/PDF, reminder rethink, sync seam), `docs/` updated | sp-r9 |

---

## 3. Traceability Matrix — AC → TC(s)

> Every AC (R1–R19, NF1, and the CEO/Eng-added perf/robustness/import-intent/content-legible/migrate-compat/
> crash-safe ACs) is covered. Many at multiple layers.

| AC | Criterion (short) | Covering TCs |
|----|---|---|
| **AC-R1** | Import copies `.fb2` to app-private + creates book w/ auto metadata | TC-R3-FILE-001/003, TC-R3-IMPORT-001, TC-R5-IMP-001, TC-R1-COL-001, TC-R9-E2E-001(s1) |
| **AC-R2** | Prompt only **missing** metadata fields | TC-R2-META-002/005, TC-R3-IMPORT-004, TC-R5-IMP-002, TC-R5-WID-META-001, TC-R9-E2E-001(s1) |
| **AC-R3** | Same-hash re-import detected (no silent dup) | TC-R3-FILE-002, TC-R3-IMPORT-002/003, TC-R5-IMP-003 |
| **AC-R4** | 3 shelves derived correctly | TC-R5-SHELF-001..008, TC-R5-WID-003, TC-R9-E2E-001(s1/s5/s7) |
| **AC-R5** | Cover-image cards, minimalist | TC-R4-TOK-001, TC-R5-WID-001/002/003/004, TC-R2-PARSE-004 |
| **AC-R6** | No manual book/page write surface | TC-R1-NOMAN-001/002, TC-R5-NOMAN-001/002, TC-R9-GREP-003 |
| **AC-R7** | Reader MVP nodes in continuous scroll | TC-R2-PARSE-001..007, TC-R6-CUBIT-001/002/003, TC-R6-NODE-001/002/003, TC-R6-OVL-004, TC-R9-INT-001 |
| **AC-R8** | Reader settings global + per-book persist | TC-R1-RS-001..006, TC-R6-CUBIT-004/005, TC-R6-OVL-003 |
| **AC-R9** | Tap toggles controls overlay | TC-R6-CUBIT-006, TC-R6-OVL-001/002/003/004 |
| **AC-R10** | Synthetic mapping deterministic/device-independent | TC-R2-PAGE-001..010, TC-R2-PAGE-PROP-001, TC-R1-COL-004, TC-R6-CUBIT-002 |
| **AC-R11** | Monotonic up-only; re-read adds 0 | TC-R7-TRACK-004/005/007, TC-R7-TRACK-PROP-001, TC-R7-RECMP-002, TC-R9-E2E-001(s6/s7) |
| **AC-R12** | Sub-`T` skim doesn't advance confirmed | TC-R7-TRACK-001/002/005/008, TC-R9-E2E-001(s3/s4) |
| **AC-R13** | Bookmark independent; reopen returns | TC-R1-COL-003, TC-R6-CUBIT-003, TC-R7-TRACK-003/006, TC-R9-E2E-001(s3/s5/s6) |
| **AC-R14** | Exit commits via `updateCurrentPage`; ahead → Save/Keep dialog | TC-R7-EXIT-001..007, TC-R7-DLG-001/002, TC-R9-E2E-001(s5) |
| **AC-R15** | Reset reading progress (transactional) | TC-R7-RESET-001/002/003, TC-R7-DLG-RESET-001 |
| **AC-R16** | Headline/streaks/stats/habits from reader commits | TC-R7-RESET-003, TC-R7-RECMP-001, TC-R5-SHELF-005, TC-R1-MIG-008, TC-R9-E2E-001(s5/s7/s9) |
| **AC-R17** | v2→v3 additive, UUIDs backfilled, id-seam injected | TC-R1-MIG-001..010, TC-R1-ID-001/002/003 |
| **AC-R18** | Backup v3 zip; lossless; auto-include; reminders excluded; recompute; reject newer | TC-R8-SNAP-001..005, TC-R8-ZIP-001/002/004, TC-R8-SVC-001/002/003/004/009 |
| **AC-R19** | Cubits depend on interfaces; domain Drift-free | TC-R1-NOMAN-003/004, TC-R1-ID-003, TC-R2-PARSE-016, TC-R6-CUBIT-010, TC-R7-TRACK-009, TC-R9-GREP-004/005 |
| **AC-NF1** | analyze 0; tests green; format idempotent; single clamp | TC-R9-STATIC-001/002/003, TC-R9-GREP-001/002 |
| **AC-PERF** | p95 frame < 16 ms ≥2MB/≥10-image; bounded mem (ship gate) | TC-R6-NODE-004/005, TC-R6-PERF-001, TC-R2-PARSE-007, TC-R9-INT-001 |
| **AC-PARSE-ROBUST** | No crash/raw-XML on malformed/odd-encoding; ≥5-file corpus; no content dropped | TC-R2-PARSE-010/011/012/015, TC-R2-PAGE-008, TC-R2-META-005, TC-R6-CUBIT-007/008, TC-R5-IMP-004 |
| **AC-IMPORT-INTENT** | Android `.fb2` intent-filter + helpful empty state | TC-R5-WID-EMPTY-001, TC-R5-INTENT-001/002, TC-R9-INT-002, TC-R9-E2E-001(s1) |
| **AC-CONTENT-LEGIBLE** | Footnotes/tables/verse degrade, never dropped/raw | TC-R2-PARSE-006/013/014, TC-R6-NODE-006 |
| **AC-MIGRATE-COMPAT** | Legacy v2 books fully trackable | TC-R1-MIG-001/007/008 |
| **AC-BACKUP-CRASHSAFE** | Interrupted import leaves prior library intact | TC-R8-ZIP-003, TC-R8-SVC-005/006/007/008 |

**No AC orphaned.** Subplan-stub ACs map through the above (sp-r2 purity ↔ TC-R2-PARSE-016; sp-r3
consistency ↔ TC-R3-IMPORT-005/007; sp-r8 crash-safe ↔ TC-R8-SVC-005..008; sp-r9 golden/docs ↔
TC-R9-E2E-001 / TC-R9-DOCS-001). ✔

---

## 4. New test helpers to author (once)

| Helper | Purpose |
|---|---|
| `test/helpers/v2_schema.dart` | Frozen **v2** DDL fixture (mirror of `v1_schema.dart`): the exact CREATE statements Drift emitted at schemaVersion 2 (Books incl. categoryId/reminderEnabled/reminderTime, Habits, ReadingEntries), seeded via raw `sqlite3`, stamped `PRAGMA user_version = 2`, with `V2BookSeed`/`V2EntrySeed`/`V2HabitSeed` + `buildV2DatabaseFile(...)`. Drives the v2→v3 migration group. |
| `test/helpers/fake_id_generator.dart` | Deterministic `String Function() newId` yielding `uuid-0001, uuid-0002, …`; injected into `AppDatabase`'s constructor for assertable backfill. |
| `test/helpers/fb2_fixtures.dart` | The named FB2 builders + corpus loader (§1.6). |
| `test/helpers/reader_event_harness.dart` | Feeds synthetic `(offset, dwellMs, isJump)` events into `ReadingTracker`/`ReaderCubit` with an injected clock — no real timers. |
| `test/helpers/mocks.dart` (EXTEND once — C8/L12) | Add `MockBookFileStore`, `MockReaderSettingsStore`, `MockReaderRepository`, fallback values for `ReaderSettings`/`Fb2Document`/`ReadingEvent`; update `MockBookRepository` to the **frozen** v3 interface. |

---

## 5. Conflict analysis (test-first; existing suite impact)

- **Migration test file** — `app_database_migration_test.dart` is **extended** (new v2→v3 group), not
  rewritten; the existing v1→v2 group stays green (additive).
- **`mocks.dart` / `MockBookRepository`** — **expected** churn: the frozen v3 `BookRepository` interface
  replaces `addBook`/`updateBook` manual surface with `importBook`/`resetReadingProgress`. Any existing
  cubit/widget test referencing the removed manual surface **will break by design** (AC-R6) and must be
  removed/retargeted in r5 — this is **expected breakage**, scoped to the FB2-only pivot. No **unexpected**
  breakage of `ProgressEngine`/`updateCurrentPage`/statistics tests is anticipated (the engine is unchanged;
  the reader is a new *caller*).
- **`backup_service` v2 tests** — recompute is **moved** into `ProgressEngine.recomputeBook` (C6). The v2
  service tests stay green because the service still calls the (now-extracted) recompute; TC-R7-RECMP-* add
  direct coverage. Backup **format** tests (v2 JSON envelope) are **superseded** by backup v3 (zip) per
  ADR-8 — expected, documented breakage to retire in r8.

**Verdict: CLEAR.** All breakage is expected and scoped to the locked FB2-only + backup-v3 pivots; the
money-path engine and its 301-test net are preserved.
